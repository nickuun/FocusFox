-- Aseprite Script: Fix Color Spill
-- Author: Focus Fox AI Assistant
-- Cleans orange color spills into light fur and removes stray specks outside outlines.

local spr = app.activeSprite
if not spr then
    app.alert("Please open an animation sprite first!")
    return
end

local C_ORANGE  = app.pixelColor.rgba(0xd6, 0x79, 0x41, 0xff)
local C_SHADOW  = app.pixelColor.rgba(0x9d, 0x50, 0x21, 0xff)
local C_LIGHT   = app.pixelColor.rgba(0xb8, 0xb8, 0xb8, 0xff)
local C_WHITE   = app.pixelColor.rgba(0xff, 0xff, 0xff, 0xff)
local C_OUTLINE = app.pixelColor.rgba(0x3b, 0x3b, 0x39, 0xff)
local C_DARK    = app.pixelColor.rgba(0x4f, 0x4f, 0x4e, 0xff)
local C_TRANS   = app.pixelColor.rgba(0, 0, 0, 0)

local function is_trans(c)
    return app.pixelColor.rgbaA(c) == 0
end

local function clean_sprite(sprite, start_frame, end_frame, do_fur, do_outer)
    local layer = sprite.layers[1]
    local total_fur_spills = 0
    local total_outer_specks = 0
    local frame_stats = {}

    for f = start_frame, end_frame do
        local cel = layer:cel(f)
        local f_fur = 0
        local f_outer = 0

        if cel then
            local img = cel.image
            local ox = cel.position.x
            local oy = cel.position.y

            local function sample(gx, gy)
                if gx < 0 or gx >= sprite.width or gy < 0 or gy >= sprite.height then
                    return C_TRANS
                end
                local lx = gx - ox
                local ly = gy - oy
                if lx < 0 or lx >= img.width or ly < 0 or ly >= img.height then
                    return C_TRANS
                end
                local c = img:getPixel(lx, ly)
                if is_trans(c) then return C_TRANS end
                return c
            end

            -- 2 passes of spill cleanup
            for pass = 1, 2 do
                local changes = {}

                for ly = 0, img.height - 1 do
                    local gy = oy + ly
                    for lx = 0, img.width - 1 do
                        local gx = ox + lx
                        local c = img:getPixel(lx, ly)

                        if c == C_ORANGE then
                            local n_orange = 0
                            local n_shadow = 0
                            local n_light = 0
                            local n_outline = 0
                            local n_trans = 0

                            for dy = -1, 1 do
                                for dx = -1, 1 do
                                    if not (dx == 0 and dy == 0) then
                                        local nc = sample(gx + dx, gy + dy)
                                        if is_trans(nc) then
                                            n_trans = n_trans + 1
                                        elseif nc == C_ORANGE then
                                            n_orange = n_orange + 1
                                        elseif nc == C_SHADOW then
                                            n_shadow = n_shadow + 1
                                        elseif nc == C_LIGHT or nc == C_WHITE then
                                            n_light = n_light + 1
                                        elseif nc == C_OUTLINE then
                                            n_outline = n_outline + 1
                                        end
                                    end
                                end
                            end

                            local total_orange = n_orange + n_shadow

                            -- 1. Outer stray speck
                            if do_outer and n_trans >= 3 and total_orange <= 1 then
                                table.insert(changes, {lx = lx, ly = ly, new_color = C_TRANS, kind = "outer"})
                            -- 2. Inner fur spill into light grey / white
                            elseif do_fur and n_light >= 1 and (total_orange <= 1 or (total_orange <= 2 and (n_light + n_outline) >= 5)) then
                                -- Preserve white tail tip boundary
                                local is_tail_tip = (gx >= 165 and gy >= 115 and n_light <= 2)
                                if not is_tail_tip then
                                    table.insert(changes, {lx = lx, ly = ly, new_color = C_LIGHT, kind = "fur"})
                                end
                            end
                        end
                    end
                end

                if #changes == 0 then
                    break
                end

                for _, ch in ipairs(changes) do
                    img:drawPixel(ch.lx, ch.ly, ch.new_color)
                    if ch.kind == "fur" then
                        f_fur = f_fur + 1
                    else
                        f_outer = f_outer + 1
                    end
                end
            end
        end

        total_fur_spills = total_fur_spills + f_fur
        total_outer_specks = total_outer_specks + f_outer
        table.insert(frame_stats, {frame = f, fur = f_fur, outer = f_outer})
    end

    return {
        total_fur = total_fur_spills,
        total_outer = total_outer_specks,
        stats = frame_stats
    }
end

if app.isUIAvailable then
    local dlg = Dialog("Fix Color Spill")
    dlg:label{ id="info", label="Animation:", text=string.format("%s (%d frames)", spr.filename, #spr.frames) }
    dlg:separator()
    dlg:number{ id="start_frame", label="Start Frame:", text="21", decimals=0 }
    dlg:number{ id="end_frame", label="End Frame:", text=tostring(#spr.frames), decimals=0 }
    dlg:separator()
    dlg:check{ id="do_fur", label="Actions:", text="Clean Fur Spills (#d67941 -> #b8b8b8)", selected=true }
    dlg:check{ id="do_outer", text="Remove Outer Outline Specks", selected=true }
    dlg:separator()
    dlg:button{ id="ok", text="Run Cleanup", focus=true }
    dlg:button{ id="cancel", text="Cancel" }
    dlg:show()

    local data = dlg.data
    if data.ok then
        local s_frame = math.max(1, math.min(#spr.frames, math.floor(data.start_frame)))
        local e_frame = math.max(s_frame, math.min(#spr.frames, math.floor(data.end_frame)))

        app.transaction("Fix Color Spill", function()
            local res = clean_sprite(spr, s_frame, e_frame, data.do_fur, data.do_outer)
            app.refresh()
            app.alert(string.format("Color Spill Cleanup Complete!\n\nFrames: %d to %d\nFur spills fixed: %d\nOuter specks removed: %d\nTotal adjustments: %d",
                s_frame, e_frame, res.total_fur, res.total_outer, res.total_fur + res.total_outer))
        end)
    end
else
    local res = clean_sprite(spr, 21, #spr.frames, true, true)
    print(string.format("CLI Clean complete: %d fur spills, %d outer specks across frames 21-%d",
        res.total_fur, res.total_outer, #spr.frames))
    spr:saveCopyAs(spr.filename)
end
