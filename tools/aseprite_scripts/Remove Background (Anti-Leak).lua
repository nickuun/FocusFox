-- Aseprite Script: Remove Background (Anti-Leak)
-- Author: Focus Fox AI Assistant
-- High-performance, memory-optimized background removal across animation frames.
-- Features:
--   - Color Pickers & Eyedroppers for Background and Outline colors
--   - Multi-layer selection (Active Layer / All Visible Layers / Specific Layers)
--   - Real-time animated Progress / Loading Bar with live status & cancellation
--   - Automatic conversion of locked "Background" layers to normal layers
--   - Morphological Anti-Leak gap protection
--   - Flat 1D state array & integer BFS queue (ultra-low memory footprint)
--   - Dedicated error and execution logger: remove_background.log

local LOG_FILE_PATH = "/Users/kayleighpratt/Library/Application Support/Aseprite/scripts/remove_background.log"

local function log_message(msg)
    local f = io.open(LOG_FILE_PATH, "a")
    if f then
        f:write(string.format("[%s] %s\n", os.date("%Y-%m-%d %H:%M:%S"), msg))
        f:close()
    end
end

-- Initialize log file
local f_init = io.open(LOG_FILE_PATH, "w")
if f_init then
    f_init:write(string.format("=== Remove Background (Anti-Leak) Log Started at %s ===\n", os.date("%Y-%m-%d %H:%M:%S")))
    f_init:close()
end

local spr = app.activeSprite
if not spr then
    app.alert("Please open an animation sprite first!")
    return
end

local function color_dist_rgb(r1, g1, b1, r2, g2, b2)
    return math.sqrt((r1 - r2)^2 + (g1 - g2)^2 + (b1 - b2)^2)
end

local function get_pixel_rgba(sprite, val)
    if sprite.colorMode == ColorMode.RGB then
        return app.pixelColor.rgbaR(val),
               app.pixelColor.rgbaG(val),
               app.pixelColor.rgbaB(val),
               app.pixelColor.rgbaA(val)
    elseif sprite.colorMode == ColorMode.INDEXED then
        if val == sprite.transparentColor then
            return 0, 0, 0, 0
        end
        local pal = sprite.palettes[1]
        if pal and val >= 0 and val < #pal then
            local c = pal:getColor(val)
            return c.red, c.green, c.blue, c.alpha
        else
            return 0, 0, 0, 0
        end
    elseif sprite.colorMode == ColorMode.GRAY then
        local v = app.pixelColor.grayaV(val)
        local a = app.pixelColor.grayaA(val)
        return v, v, v, a
    end
    return 0, 0, 0, 0
end

local function get_transparent_val(sprite)
    if sprite.colorMode == ColorMode.RGB then
        return app.pixelColor.rgba(0, 0, 0, 0)
    elseif sprite.colorMode == ColorMode.INDEXED then
        return sprite.transparentColor
    elseif sprite.colorMode == ColorMode.GRAY then
        return app.pixelColor.graya(0, 0)
    end
    return 0
end

-- Ultra-fast frame cleaner with flat array & color caching
local function clean_background_frame(sprite, img, target_bg_rgb, bg_tol, outline_rgb, out_tol, any_non_bg, gap_prot)
    local w = img.width
    local h = img.height
    local total_pixels = w * h
    local c_trans = get_transparent_val(sprite)

    local state = {}
    local color_cache = {}

    -- Precompute palette colors if Indexed mode
    if sprite.colorMode == ColorMode.INDEXED then
        local pal = sprite.palettes[1]
        for i = 0, #pal - 1 do
            if i == sprite.transparentColor then
                color_cache[i] = 0
            else
                local c = pal:getColor(i)
                if c.alpha == 0 then
                    color_cache[i] = 0
                else
                    local dist_bg = color_dist_rgb(c.red, c.green, c.blue, target_bg_rgb.r, target_bg_rgb.g, target_bg_rgb.b)
                    if dist_bg <= bg_tol then
                        color_cache[i] = 1
                    else
                        color_cache[i] = 2
                    end
                end
            end
        end
    end

    -- Step 1: Fast classify
    for y = 0, h - 1 do
        local row = y * w
        for x = 0, w - 1 do
            local val = img:getPixel(x, y)
            local st = color_cache[val]
            if st == nil then
                local r, g, b, a = get_pixel_rgba(sprite, val)
                if a == 0 then
                    st = 0
                else
                    local dist_bg = color_dist_rgb(r, g, b, target_bg_rgb.r, target_bg_rgb.g, target_bg_rgb.b)
                    if dist_bg <= bg_tol then
                        st = 1
                    else
                        if any_non_bg then
                            st = 2
                        else
                            local dist_out = color_dist_rgb(r, g, b, outline_rgb.r, outline_rgb.g, outline_rgb.b)
                            if dist_out <= out_tol then
                                st = 2
                            else
                                st = 2
                            end
                        end
                    end
                end
                color_cache[val] = st
            end
            state[row + x] = st
        end
    end

    -- Step 2: Gap protection (Morphological Bridge Closure on barriers)
    if gap_prot >= 1 then
        for y = 0, h - 1 do
            local row = y * w
            for x = 0, w - 1 do
                local idx = row + x
                if state[idx] ~= 2 then
                    local left_b  = (x > 0 and state[idx - 1] == 2) or (gap_prot >= 2 and x > 1 and state[idx - 2] == 2)
                    local right_b = (x < w - 1 and state[idx + 1] == 2) or (gap_prot >= 2 and x < w - 2 and state[idx + 2] == 2)
                    local up_b    = (y > 0 and state[idx - w] == 2) or (gap_prot >= 2 and y > 1 and state[idx - 2 * w] == 2)
                    local down_b  = (y < h - 1 and state[idx + w] == 2) or (gap_prot >= 2 and y < h - 2 and state[idx + 2 * w] == 2)

                    if (left_b and right_b) or (up_b and down_b) then
                        state[idx] = 2
                    else
                        local d1_a = (x > 0 and y > 0 and state[idx - w - 1] == 2)
                        local d1_b = (x < w - 1 and y < h - 1 and state[idx + w + 1] == 2)
                        local d2_a = (x < w - 1 and y > 0 and state[idx - w + 1] == 2)
                        local d2_b = (x > 0 and y < h - 1 and state[idx + w - 1] == 2)
                        if (d1_a and d1_b) or (d2_a and d2_b) then
                            state[idx] = 2
                        end
                    end
                end
            end
        end
    end

    -- Step 3: Flood fill from borders using flat integer queue
    local visited = {}
    local queue = {}
    local q_head = 1
    local q_tail = 0

    local function add_seed(x, y)
        local idx = y * w + x
        if not visited[idx] and state[idx] ~= 2 then
            visited[idx] = true
            q_tail = q_tail + 1
            queue[q_tail] = idx
        end
    end

    for x = 0, w - 1 do
        add_seed(x, 0)
        add_seed(x, h - 1)
    end
    for y = 0, h - 1 do
        add_seed(0, y)
        add_seed(w - 1, y)
    end

    while q_head <= q_tail do
        local curr_idx = queue[q_head]
        q_head = q_head + 1
        local cx = curr_idx % w
        local cy = math.floor(curr_idx / w)

        if cx > 0 then
            local n_idx = curr_idx - 1
            if not visited[n_idx] and state[n_idx] ~= 2 then
                visited[n_idx] = true
                q_tail = q_tail + 1
                queue[q_tail] = n_idx
            end
        end
        if cx < w - 1 then
            local n_idx = curr_idx + 1
            if not visited[n_idx] and state[n_idx] ~= 2 then
                visited[n_idx] = true
                q_tail = q_tail + 1
                queue[q_tail] = n_idx
            end
        end
        if cy > 0 then
            local n_idx = curr_idx - w
            if not visited[n_idx] and state[n_idx] ~= 2 then
                visited[n_idx] = true
                q_tail = q_tail + 1
                queue[q_tail] = n_idx
            end
        end
        if cy < h - 1 then
            local n_idx = curr_idx + w
            if not visited[n_idx] and state[n_idx] ~= 2 then
                visited[n_idx] = true
                q_tail = q_tail + 1
                queue[q_tail] = n_idx
            end
        end
    end

    -- Step 4: Erase reached background pixels
    local erased = 0
    for idx = 0, total_pixels - 1 do
        if visited[idx] and state[idx] == 1 then
            img:drawPixel(idx % w, math.floor(idx / w), c_trans)
            erased = erased + 1
        end
    end
    return erased
end

local function process_layers_and_frames(sprite, target_layers, start_frame, end_frame, target_bg_rgb, bg_tol, outline_rgb, out_tol, any_non_bg, gap_prot, on_progress)
    local total_erased = 0
    local frames_processed = 0

    log_message(string.format("Processing %d target layer(s), frames %d to %d", #target_layers, start_frame, end_frame))

    -- Convert any background layer so it allows transparent pixels
    for _, layer in ipairs(target_layers) do
        if layer.isBackground then
            log_message(string.format("Converting layer '%s' from Background to normal transparent layer", layer.name))
            app.activeLayer = layer
            app.command.ConvertLayer{ to="layer" }
        end
    end

    local frames_per_layer = (end_frame - start_frame + 1)
    local total_steps = #target_layers * frames_per_layer
    local step_count = 0
    local was_cancelled = false

    for l_idx, layer in ipairs(target_layers) do
        if was_cancelled then break end
        log_message(string.format("Starting layer '%s'", layer.name))
        for f = start_frame, end_frame do
            step_count = step_count + 1
            local cel = layer:cel(f)
            local erased = 0
            if cel and cel.image then
                local t0 = os.clock()
                erased = clean_background_frame(sprite, cel.image, target_bg_rgb, bg_tol, outline_rgb, out_tol, any_non_bg, gap_prot)
                total_erased = total_erased + erased
                local dt = os.clock() - t0
                if (f - start_frame + 1) % 5 == 0 or f == end_frame then
                    log_message(string.format("Layer '%s' Frame %d/%d done (%.2fs, erased %d px)", layer.name, f, end_frame, dt, erased))
                    collectgarbage("step", 200)
                end
            end
            frames_processed = frames_processed + 1

            if on_progress then
                local pct = math.floor((step_count / total_steps) * 100)
                local should_stop = on_progress(layer.name, f, end_frame, pct, total_erased)
                if should_stop then
                    log_message("User cancelled processing.")
                    was_cancelled = true
                    break
                end
            end
        end
    end

    log_message(string.format("Finished processing. Total erased: %d pixels (Cancelled: %s)", total_erased, tostring(was_cancelled)))
    return frames_processed, total_erased, was_cancelled
end

-- Determine default background color from corner of active or first cel
local default_bg_color = Color(255, 255, 255, 255)
local sample_layer = app.activeLayer or spr.layers[1]
local first_cel = sample_layer and sample_layer:cel(1) or (spr.layers[1] and spr.layers[1]:cel(1))
if first_cel and first_cel.image then
    local p0 = first_cel.image:getPixel(0, 0)
    local r, g, b, a = get_pixel_rgba(spr, p0)
    if a > 0 then
        default_bg_color = Color(r, g, b, 255)
    end
end

-- Layer options
local layer_options = {}
local active_layer_name = app.activeLayer and app.activeLayer.name or (spr.layers[1] and spr.layers[1].name or "Layer 1")
local active_opt = string.format("Active Layer: '%s'", active_layer_name)
table.insert(layer_options, active_opt)
if #spr.layers > 1 then
    table.insert(layer_options, "All Visible Layers")
    for _, l in ipairs(spr.layers) do
        if not l.isGroup then
            table.insert(layer_options, "Layer: " .. l.name)
        end
    end
end

if app.isUIAvailable then
    local dlg = Dialog("Remove Background (Anti-Leak)")
    dlg:label{ id="info", label="Sprite:", text=string.format("%s (%dx%d, %d frames)", spr.filename ~= "" and spr.filename:match("[^/\\]+$") or "Untitled", spr.width, spr.height, #spr.frames) }
    dlg:separator()

    -- Layer Selection
    dlg:combobox{
        id="layer_select",
        label="Target Layer:",
        options=layer_options,
        option=active_opt
    }

    dlg:separator()

    -- 1. Background Color with Color Picker & Eyedropper
    dlg:color{
        id="bg_color",
        label="Background Color:",
        color=default_bg_color
    }
    dlg:slider{
        id="bg_tol",
        label="Background Tolerance:",
        min=0,
        max=100,
        value=20
    }

    dlg:separator()

    -- 2. Outline Detection Mode
    dlg:combobox{
        id="outline_mode",
        label="Boundary Mode:",
        options={"Any non-background color (Stops at character edges)", "Specific Outline Color (Select below)"},
        option="Any non-background color (Stops at character edges)"
    }

    -- 3. Specific Outline Color with Color Picker & Eyedropper
    dlg:color{
        id="outline_color",
        label="Specific Outline Color:",
        color=Color(0, 0, 0, 255)
    }
    dlg:slider{
        id="out_tol",
        label="Outline Tolerance:",
        min=0,
        max=100,
        value=40
    }

    dlg:separator()

    -- 4. Anti-Leak Gap Protection
    dlg:combobox{
        id="gap_prot",
        label="Anti-Leak Protection:",
        options={"High (Closes 1-2px breaks & diagonal leaks - Safest)", "Standard (Closes 1px breaks & diagonal leaks)", "Off (Stops strictly at exact outline - Fastest)"},
        option="High (Closes 1-2px breaks & diagonal leaks - Safest)"
    }

    dlg:separator()

    -- 5. Frame Range
    dlg:number{ id="start_frame", label="Start Frame:", text="1", decimals=0 }
    dlg:number{ id="end_frame", label="End Frame:", text=tostring(#spr.frames), decimals=0 }

    dlg:separator()
    dlg:button{ id="ok", text="Remove Background", focus=true }
    dlg:button{ id="cancel", text="Cancel" }
    dlg:show()

    local data = dlg.data
    if data.ok then
        local bg_rgb = { r = data.bg_color.red, g = data.bg_color.green, b = data.bg_color.blue }
        local out_rgb = { r = data.outline_color.red, g = data.outline_color.green, b = data.outline_color.blue }
        local bg_t = math.max(0, math.min(255, math.floor(data.bg_tol)))
        local out_t = math.max(0, math.min(255, math.floor(data.out_tol)))
        local any_nb = data.outline_mode:find("Any") ~= nil

        local gap_level = 2
        if data.gap_prot:find("Off") then gap_level = 0
        elseif data.gap_prot:find("Standard") then gap_level = 1
        else gap_level = 2 end

        local s_frame = math.max(1, math.min(#spr.frames, math.floor(data.start_frame)))
        local e_frame = math.max(s_frame, math.min(#spr.frames, math.floor(data.end_frame)))

        -- Resolve target layers
        local targets = {}
        if data.layer_select == active_opt then
            table.insert(targets, app.activeLayer or spr.layers[1])
        elseif data.layer_select == "All Visible Layers" then
            for _, l in ipairs(spr.layers) do
                if l.isVisible and not l.isGroup then
                    table.insert(targets, l)
                end
            end
        else
            local target_name = data.layer_select:gsub("^Layer: ", "")
            for _, l in ipairs(spr.layers) do
                if l.name == target_name then
                    table.insert(targets, l)
                    break
                end
            end
            if #targets == 0 then table.insert(targets, app.activeLayer or spr.layers[1]) end
        end

        local layer_desc = (#targets == 1) and string.format("'%s'", targets[1].name) or string.format("%d layers", #targets)

        log_message(string.format("User initiated Remove Background on %s (Frames %d to %d)", layer_desc, s_frame, e_frame))

        -- Show real-time Progress / Loading Bar
        local is_cancelled = false
        local prog_dlg = Dialog("Removing Background...")
        prog_dlg:label{ id="lbl_status", text="Initializing removal..." }
        prog_dlg:slider{ id="slider_prog", label="Progress:", min=0, max=100, value=0 }
        prog_dlg:label{ id="lbl_bar", text="[░░░░░░░░░░░░░░░░░░░░] 0%" }
        prog_dlg:button{ text="Cancel", onclick=function() is_cancelled = true end }
        prog_dlg:show{ wait=false }

        local on_progress_callback = function(layer_name, current_frame, max_frame, pct, current_erased)
            if is_cancelled then return true end
            local bar_blocks = math.max(0, math.min(20, math.floor(pct / 5)))
            local bar_str = string.format("[%s%s] %d%%", string.rep("█", bar_blocks), string.rep("░", 20 - bar_blocks), pct)
            prog_dlg:modify{ id="slider_prog", value=pct }
            prog_dlg:modify{ id="lbl_bar", text=bar_str }
            prog_dlg:modify{ id="lbl_status", text=string.format("Layer '%s' — Frame %d of %d (Erased: %d px)", layer_name, current_frame, max_frame, current_erased) }
            app.refresh()
            return is_cancelled
        end

        -- Safe execution with xpcall
        local success, result = xpcall(function()
            local f_count = 0
            local p_count = 0
            local cancelled = false
            app.transaction("Remove Background", function()
                f_count, p_count, cancelled = process_layers_and_frames(spr, targets, s_frame, e_frame, bg_rgb, bg_t, out_rgb, out_t, any_nb, gap_level, on_progress_callback)
            end)
            app.refresh()
            return { f_count = f_count, p_count = p_count, cancelled = cancelled }
        end, function(err)
            local tb = debug.traceback(err)
            log_message("ERROR OCCURRED: " .. tostring(tb))
            return tb
        end)

        prog_dlg:close()

        if success then
            local p_count = result.p_count
            local cancelled = result.cancelled
            if cancelled then
                app.alert(string.format("Operation Stopped by User.\n\nFrames processed before cancel: %d\nPixels erased: %d",
                    result.f_count, p_count))
            elseif p_count > 0 then
                app.alert(string.format("Background Removed Successfully!\n\nTarget Layer: %s\nFrames: %d to %d\nTotal background pixels erased: %d\n\n(Activity log saved to remove_background.log)",
                    layer_desc, s_frame, e_frame, p_count))
            else
                app.alert(string.format("Notice: 0 background pixels were erased.\n\nTarget Layer: %s (Frames %d to %d)\n\nPossible reasons:\n1. The picked background color (R%d G%d B%d) did not match the pixels on this layer (try using the Eyedropper or increasing Background Tolerance).\n2. The background on this layer is already transparent.\n3. Make sure the layer containing the background was selected.\n\n(Activity log saved to remove_background.log)",
                    layer_desc, s_frame, e_frame, bg_rgb.r, bg_rgb.g, bg_rgb.b))
            end
        else
            app.alert(string.format("An error occurred while executing the tool:\n\n%s\n\nA detailed crash log has been saved to:\n%s",
                tostring(result), LOG_FILE_PATH))
        end
    end
else
    -- Non-GUI / CLI fallback
    local target_layer = app.activeLayer or spr.layers[1]
    local bg_rgb = { r = default_bg_color.red, g = default_bg_color.green, b = default_bg_color.blue }
    local f_count, p_count = process_layers_and_frames(spr, {target_layer}, 1, #spr.frames, bg_rgb, 20, {r=0,g=0,b=0}, 40, true, 2, nil)
    print(string.format("CLI: Processed %d frames on layer '%s'. Erased %d background pixels.", f_count, target_layer.name, p_count))
end
