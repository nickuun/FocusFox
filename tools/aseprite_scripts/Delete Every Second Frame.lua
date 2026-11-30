-- Aseprite Script: Delete Every Second Frame
-- Author: Focus Fox AI Assistant
-- Deletes every second frame (even or odd) across an animation or selected range,
-- with an option to preserve animation playback speed by merging frame durations.

local spr = app.activeSprite
if not spr then
    app.alert("Please open an animation sprite first!")
    return
end

if #spr.frames < 2 then
    app.alert("The active sprite only has 1 frame. Nothing to delete!")
    return
end

local function delete_every_second_frame(sprite, start_frame, end_frame, delete_which, merge_duration)
    local total_frames = #sprite.frames
    start_frame = math.max(1, math.min(total_frames, start_frame))
    end_frame   = math.max(start_frame, math.min(total_frames, end_frame))

    -- Identify which frames to delete (1-based relative to the start of the sprite)
    local to_delete = {}
    local is_even = (delete_which == "even")

    for f = start_frame, end_frame do
        local offset = (f - start_frame)
        if (is_even and offset % 2 == 1) or (not is_even and offset % 2 == 0) then
            table.insert(to_delete, f)
        end
    end

    if #to_delete == 0 then
        app.alert("No frames matched the criteria in the selected range!")
        return 0
    end

    -- Process in reverse order so frame indices stay valid
    for i = #to_delete, 1, -1 do
        local f_idx = to_delete[i]
        local frame_obj = sprite.frames[f_idx]

        if merge_duration then
            -- Find the partner frame to receive the duration
            local partner_idx = nil
            if is_even then
                -- Deleted frame is f_idx; partner is preceding frame f_idx - 1
                if f_idx > 1 then partner_idx = f_idx - 1 end
            else
                -- Deleted frame is f_idx; partner is following frame f_idx + 1 (or preceding if at end)
                if f_idx < #sprite.frames then
                    partner_idx = f_idx + 1
                elseif f_idx > 1 then
                    partner_idx = f_idx - 1
                end
            end

            if partner_idx and sprite.frames[partner_idx] then
                sprite.frames[partner_idx].duration = sprite.frames[partner_idx].duration + frame_obj.duration
            end
        end

        sprite:deleteFrame(frame_obj)
    end

    return #to_delete
end

if app.isUIAvailable then
    local dlg = Dialog("Delete Every Second Frame")
    dlg:label{ id="info", label="Sprite:", text=string.format("%s (%d frames)", spr.filename ~= "" and spr.filename or "Untitled", #spr.frames) }
    dlg:separator()
    dlg:combobox{
        id="pattern",
        label="Delete:",
        options={"Even frames (2, 4, 6... keep 1, 3, 5...)", "Odd frames (1, 3, 5... keep 2, 4, 6...)"},
        option="Even frames (2, 4, 6... keep 1, 3, 5...)"
    }
    dlg:check{
        id="merge_dur",
        label="Timing:",
        text="Preserve animation playback speed (merge durations)",
        selected=true
    }
    dlg:separator()
    dlg:number{ id="start_frame", label="Start Frame:", text="1", decimals=0 }
    dlg:number{ id="end_frame", label="End Frame:", text=tostring(#spr.frames), decimals=0 }
    dlg:separator()
    dlg:button{ id="ok", text="Delete Frames", focus=true }
    dlg:button{ id="cancel", text="Cancel" }
    dlg:show()

    local data = dlg.data
    if data.ok then
        local which = data.pattern:find("Even") and "even" or "odd"
        local s_frame = math.floor(data.start_frame)
        local e_frame = math.floor(data.end_frame)

        app.transaction("Delete Every Second Frame", function()
            local deleted_count = delete_every_second_frame(spr, s_frame, e_frame, which, data.merge_dur)
            app.refresh()
            app.alert(string.format("Done! Deleted %d frames.\nSprite now has %d frames.", deleted_count, #spr.frames))
        end)
    end
else
    -- Non-GUI / CLI test fallback
    local deleted_count = delete_every_second_frame(spr, 1, #spr.frames, "even", true)
    print(string.format("CLI: Deleted %d frames. Remaining: %d", deleted_count, #spr.frames))
end
