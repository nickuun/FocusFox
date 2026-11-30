-- Aseprite Script: Remove/Replace Colour - Multi-Frames
-- Author: Focus Fox AI Assistant
-- Automatically replaces or removes (erases to transparent) a target colour across every frame of an animation.
-- Features:
--   - Active Selection support: Use Marquee (M) or Lasso (Q) to target a specific region, or process the entire frame
--   - Action modes: "Make Target Colour Transparent (Remove)" or "Replace Target Colour with New Colour"
--   - Color Pickers & Eyedroppers for Target Colour and Replacement Colour
--   - Target Colour Tolerance slider (0 for exact match, up to 100)
--   - Multi-layer selection (Active Layer / All Visible Layers / Specific Layers)
--   - Real-time Progress / Loading Bar with live status & cancellation
--   - Full support for RGB, Indexed, and Grayscale modes with fast color caching
--   - Automatic conversion of locked "Background" layers to normal layers when removing color
--   - Single-transaction undo (Ctrl+Z / Cmd+Z reverts the entire animation change)
--   - Dedicated activity and crash logger: remove_replace_colour.log

local LOG_FILE_PATH = "/Users/kayleighpratt/Library/Application Support/Aseprite/scripts/remove_replace_colour.log"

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
    f_init:write(string.format("=== Remove/Replace Colour - Multi-Frames Log Started at %s ===\n", os.date("%Y-%m-%d %H:%M:%S")))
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

local function find_best_palette_index(palette, r, g, b, a, trans_color)
    if a == 0 and trans_color ~= nil then
        return trans_color
    end
    local best_idx = 0
    local min_dist = 999999
    for i = 0, #palette - 1 do
        local c = palette:getColor(i)
        if c.alpha > 0 then
            local dist = color_dist_rgb(c.red, c.green, c.blue, r, g, b)
            if dist < min_dist then
                min_dist = dist
                best_idx = i
            end
        end
    end
    return best_idx
end

-- Process one frame with optional selection bounding box
local function process_frame_color(sprite, cel, sel, is_make_trans, target_rgb, target_tol, replace_pixel_val, color_cache)
    local img = cel.image
    local replaced_count = 0

    local min_cx, max_cx, min_cy, max_cy
    local has_selection = sel and not sel.isEmpty

    if has_selection then
        min_cx = math.max(cel.bounds.x, sel.bounds.x)
        max_cx = math.min(cel.bounds.x + img.width - 1, sel.bounds.x + sel.bounds.width - 1)
        min_cy = math.max(cel.bounds.y, sel.bounds.y)
        max_cy = math.min(cel.bounds.y + img.height - 1, sel.bounds.y + sel.bounds.height - 1)

        -- If cel does not intersect selection, skip frame
        if min_cx > max_cx or min_cy > max_cy then
            return 0
        end
    else
        min_cx = cel.bounds.x
        max_cx = cel.bounds.x + img.width - 1
        min_cy = cel.bounds.y
        max_cy = cel.bounds.y + img.height - 1
    end

    local tr, tg, tb = target_rgb.r, target_rgb.g, target_rgb.b

    for cy = min_cy, max_cy do
        for cx = min_cx, max_cx do
            if not has_selection or sel:contains(cx, cy) then
                local lx = cx - cel.bounds.x
                local ly = cy - cel.bounds.y
                local val = img:getPixel(lx, ly)

                local is_match = color_cache[val]
                if is_match == nil then
                    local r, g, b, a = get_pixel_rgba(sprite, val)
                    if a == 0 then
                        is_match = false
                    else
                        local dist = color_dist_rgb(r, g, b, tr, tg, tb)
                        is_match = (dist <= target_tol)
                    end
                    color_cache[val] = is_match
                end

                if is_match then
                    img:drawPixel(lx, ly, replace_pixel_val)
                    replaced_count = replaced_count + 1
                end
            end
        end
    end

    return replaced_count
end

local function run_multi_frame_operation(sprite, target_layers, start_frame, end_frame, sel, is_make_trans, target_rgb, target_tol, replace_rgb, on_progress)
    local total_affected = 0
    local frames_processed = 0

    log_message(string.format("Running operation: make_trans=%s, layers=%d, frames=%d to %d, has_selection=%s",
        tostring(is_make_trans), #target_layers, start_frame, end_frame, tostring(sel and not sel.isEmpty)))

    -- If removing color to transparent, convert any Background layer so transparency is supported
    if is_make_trans then
        for _, layer in ipairs(target_layers) do
            if layer.isBackground then
                log_message(string.format("Converting layer '%s' from Background to normal transparent layer", layer.name))
                app.activeLayer = layer
                app.command.ConvertLayer{ to="layer" }
            end
        end
    end

    -- Determine replacement pixel value
    local replace_pixel_val = 0
    if is_make_trans then
        replace_pixel_val = get_transparent_val(sprite)
    else
        if sprite.colorMode == ColorMode.RGB then
            replace_pixel_val = app.pixelColor.rgba(replace_rgb.r, replace_rgb.g, replace_rgb.b, 255)
        elseif sprite.colorMode == ColorMode.INDEXED then
            replace_pixel_val = find_best_palette_index(sprite.palettes[1], replace_rgb.r, replace_rgb.g, replace_rgb.b, 255, sprite.transparentColor)
        elseif sprite.colorMode == ColorMode.GRAY then
            local g_val = math.floor(0.299 * replace_rgb.r + 0.587 * replace_rgb.g + 0.114 * replace_rgb.b)
            replace_pixel_val = app.pixelColor.graya(g_val, 255)
        end
    end

    -- Color cache for fast lookup
    local color_cache = {}
    if sprite.colorMode == ColorMode.INDEXED then
        local pal = sprite.palettes[1]
        for i = 0, #pal - 1 do
            if i == sprite.transparentColor then
                color_cache[i] = false
            else
                local c = pal:getColor(i)
                if c.alpha == 0 then
                    color_cache[i] = false
                else
                    local dist = color_dist_rgb(c.red, c.green, c.blue, target_rgb.r, target_rgb.g, target_rgb.b)
                    color_cache[i] = (dist <= target_tol)
                end
            end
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
            local count = 0
            if cel and cel.image then
                local t0 = os.clock()
                count = process_frame_color(sprite, cel, sel, is_make_trans, target_rgb, target_tol, replace_pixel_val, color_cache)
                total_affected = total_affected + count
                local dt = os.clock() - t0
                if (f - start_frame + 1) % 10 == 0 or f == end_frame then
                    log_message(string.format("Layer '%s' Frame %d/%d done (%.2fs, changed %d px)", layer.name, f, end_frame, dt, count))
                    collectgarbage("step", 200)
                end
            end
            frames_processed = frames_processed + 1

            if on_progress then
                local pct = math.floor((step_count / total_steps) * 100)
                local should_stop = on_progress(layer.name, f, end_frame, pct, total_affected)
                if should_stop then
                    log_message("User cancelled operation.")
                    was_cancelled = true
                    break
                end
            end
        end
    end

    log_message(string.format("Operation complete. Total changed: %d pixels (Cancelled: %s)", total_affected, tostring(was_cancelled)))
    return frames_processed, total_affected, was_cancelled
end

-- Default target color sampled from active cel or corner
local default_target_color = Color(255, 255, 255, 255)
local sample_layer = app.activeLayer or spr.layers[1]
local first_cel = sample_layer and sample_layer:cel(1) or (spr.layers[1] and spr.layers[1]:cel(1))
if first_cel and first_cel.image then
    local p0 = first_cel.image:getPixel(0, 0)
    local r, g, b, a = get_pixel_rgba(spr, p0)
    if a > 0 then
        default_target_color = Color(r, g, b, 255)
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

-- Selection info
local active_sel = spr.selection
local sel_description = "None (Entire frame will be processed)"
if active_sel and not active_sel.isEmpty then
    sel_description = string.format("Active: %dx%d at (%d, %d)", active_sel.bounds.width, active_sel.bounds.height, active_sel.bounds.x, active_sel.bounds.y)
end

if app.isUIAvailable then
    local dlg = Dialog("Remove/Replace Colour - Multi-Frames")
    dlg:label{ id="info", label="Sprite:", text=string.format("%s (%dx%d, %d frames)", spr.filename ~= "" and spr.filename:match("[^/\\]+$") or "Untitled", spr.width, spr.height, #spr.frames) }
    dlg:label{ id="sel_info", label="Selection (M/Lasso):", text=sel_description }
    dlg:separator()

    -- 1. Action Mode
    dlg:combobox{
        id="action_mode",
        label="Action:",
        options={"Make Target Colour Transparent (Remove)", "Replace Target Colour with New Colour"},
        option="Make Target Colour Transparent (Remove)"
    }

    -- 2. Target Layer
    dlg:combobox{
        id="layer_select",
        label="Target Layer:",
        options=layer_options,
        option=active_opt
    }

    dlg:separator()

    -- 3. Target Colour & Tolerance
    dlg:color{
        id="target_color",
        label="Target Colour:",
        color=default_target_color
    }
    dlg:slider{
        id="target_tol",
        label="Target Tolerance:",
        min=0,
        max=100,
        value=0
    }

    dlg:separator()

    -- 4. Replacement Colour (used when replacing)
    dlg:color{
        id="replace_color",
        label="Replacement Colour:",
        color=Color(255, 0, 0, 255)
    }

    dlg:separator()

    -- 5. Frame Range
    dlg:number{ id="start_frame", label="Start Frame:", text="1", decimals=0 }
    dlg:number{ id="end_frame", label="End Frame:", text=tostring(#spr.frames), decimals=0 }

    dlg:separator()
    dlg:button{ id="ok", text="Execute", focus=true }
    dlg:button{ id="cancel", text="Cancel" }
    dlg:show()

    local data = dlg.data
    if data.ok then
        local is_make_trans = (data.action_mode == "Make Target Colour Transparent (Remove)")
        local target_rgb = { r = data.target_color.red, g = data.target_color.green, b = data.target_color.blue }
        local replace_rgb = { r = data.replace_color.red, g = data.replace_color.green, b = data.replace_color.blue }
        local target_tol = math.max(0, math.min(255, math.floor(data.target_tol)))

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
        local action_desc = is_make_trans and "Removing colour to transparent" or "Replacing colour"

        log_message(string.format("User started '%s' on %s (Frames %d to %d)", action_desc, layer_desc, s_frame, e_frame))

        -- Show real-time Progress / Loading Bar
        local is_cancelled = false
        local prog_dlg = Dialog("Processing Colours...")
        prog_dlg:label{ id="lbl_status", text="Initializing color replacement..." }
        prog_dlg:slider{ id="slider_prog", label="Progress:", min=0, max=100, value=0 }
        prog_dlg:label{ id="lbl_bar", text="[░░░░░░░░░░░░░░░░░░░░] 0%" }
        prog_dlg:button{ text="Cancel", onclick=function() is_cancelled = true end }
        prog_dlg:show{ wait=false }

        local on_progress_callback = function(layer_name, current_frame, max_frame, pct, current_affected)
            if is_cancelled then return true end
            local bar_blocks = math.max(0, math.min(20, math.floor(pct / 5)))
            local bar_str = string.format("[%s%s] %d%%", string.rep("█", bar_blocks), string.rep("░", 20 - bar_blocks), pct)
            prog_dlg:modify{ id="slider_prog", value=pct }
            prog_dlg:modify{ id="lbl_bar", text=bar_str }
            prog_dlg:modify{ id="lbl_status", text=string.format("Layer '%s' — Frame %d of %d (Changed: %d px)", layer_name, current_frame, max_frame, current_affected) }
            app.refresh()
            return is_cancelled
        end

        local success, result = xpcall(function()
            local f_count = 0
            local p_count = 0
            local cancelled = false
            app.transaction("Remove/Replace Colour", function()
                f_count, p_count, cancelled = run_multi_frame_operation(spr, targets, s_frame, e_frame, active_sel, is_make_trans, target_rgb, target_tol, replace_rgb, on_progress_callback)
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
            local verb = is_make_trans and "erased to transparent" or "replaced"
            if cancelled then
                app.alert(string.format("Operation Stopped by User.\n\nFrames processed before cancel: %d\nPixels %s: %d",
                    result.f_count, verb, p_count))
            elseif p_count > 0 then
                app.alert(string.format("Operation Completed Successfully!\n\nTarget Layer: %s\nFrames: %d to %d\nScope: %s\nTotal pixels %s: %d\n\n(Activity log saved to remove_replace_colour.log)",
                    layer_desc, s_frame, e_frame, (active_sel and not active_sel.isEmpty) and "Active Selection" or "Entire Frame", verb, p_count))
            else
                app.alert(string.format("Notice: 0 pixels were %s.\n\nTarget Layer: %s (Frames %d to %d)\nScope: %s\n\nPossible reasons:\n1. The chosen target colour (R%d G%d B%d) did not match pixels inside the target area (try using the Eyedropper or increasing Target Tolerance).\n2. If a Marquee/Lasso selection was active, the target colour was not present inside that specific selection area.",
                    verb, layer_desc, s_frame, e_frame, (active_sel and not active_sel.isEmpty) and "Active Selection" or "Entire Frame", target_rgb.r, target_rgb.g, target_rgb.b))
            end
        else
            app.alert(string.format("An error occurred while executing the tool:\n\n%s\n\nA detailed log has been saved to:\n%s",
                tostring(result), LOG_FILE_PATH))
        end
    end
else
    -- Non-GUI / CLI fallback
    local target_layer = app.activeLayer or spr.layers[1]
    local target_rgb = { r = default_target_color.red, g = default_target_color.green, b = default_target_color.blue }
    local f_count, p_count = run_multi_frame_operation(spr, {target_layer}, 1, #spr.frames, spr.selection, true, target_rgb, 0, {r=0,g=0,b=0}, nil)
    print(string.format("CLI: Processed %d frames on layer '%s'. Changed %d pixels.", f_count, target_layer.name, p_count))
end
