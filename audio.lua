-- =============================================================================
-- Astra Audio (Lanthorn PSG SFX)
-- Native signature: audio.play_sfx(name, freq, vol [0..1], pan [-1..1], priority [0..255])
-- Native signature: audio.play_note(channel, patch, note, duration, vol [0..1], pan [-1..1])
-- =============================================================================
local M = {}

function M.play_sfx(state, kind)
    local audio = _G.audio
    if (state and state.muted) or not audio or not audio.play_sfx then return end

    if kind == "laser" then
        pcall(audio.play_sfx, "lead", 760.0, 0.35, 0.0, 120)
        pcall(audio.play_sfx, "spark", 520.0, 0.25, 0.0, 100)
    elseif kind == "hit" then
        pcall(audio.play_sfx, "noise", 280.0, 0.45, 0.0, 140)
    elseif kind == "boom" then
        pcall(audio.play_sfx, "noise", 95.0, 0.75, 0.0, 200)
        pcall(audio.play_sfx, "bass", 65.0, 0.70, 0.0, 180)
    elseif kind == "hurt" then
        pcall(audio.play_sfx, "noise", 140.0, 0.60, 0.0, 210)
    elseif kind == "wave" then
        pcall(audio.play_sfx, "spark", 880.0, 0.45, 0.0, 120)
    elseif kind == "dock" then
        if audio.play_note then
            pcall(audio.play_note, 0, "spark", "C5", 0.14, 0.45, 0.0)
            pcall(audio.play_note, 1, "lead", "E5", 0.22, 0.40, 0.0)
        else
            pcall(audio.play_sfx, "spark", 523.25, 0.45, 0.0, 150)
            pcall(audio.play_sfx, "lead", 659.25, 0.40, 0.0, 150)
        end
    elseif kind == "warp" then
        pcall(audio.play_sfx, "bass", 110.0, 0.65, 0.0, 220)
        pcall(audio.play_sfx, "lead", 440.0, 0.50, 0.0, 200)
    elseif kind == "supercruise" then
        pcall(audio.play_sfx, "spark", 330.0, 0.38, 0.0, 140)
        pcall(audio.play_sfx, "bass", 146.8, 0.35, 0.0, 130)
    elseif kind == "nav_lock" then
        if audio.play_note then
            pcall(audio.play_note, 2, "spark", "A5", 0.07, 0.30, 0.0)
        else
            pcall(audio.play_sfx, "blip", 880.0, 0.30, 0.0, 90)
        end
    elseif kind == "ui_click" then
        pcall(audio.play_sfx, "blip", 660.0, 0.24, 0.0, 80)
    end
end

return M
