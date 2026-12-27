-- =============================================================================
-- Astra Plane 2 Modal Overlay Router (Menu, Map, Starport, Ship Destroyed)
-- =============================================================================
local load_mod = _G._astra_load_mod or require
local pal      = load_mod("data/palette.dat")
local starport = load_mod("ui/starport")
local menu     = load_mod("ui/menu")
local map_ui   = load_mod("ui/map")

local M = {}

local floor, min, max = math.floor, math.min, math.max

function M.draw_overlays(state, cx, cy, cw, ch)
    local vdp = _G.vdp
    local fill, draw_rect, draw_text = vdp.fill_rect, vdp.draw_rect, vdp.draw_text
    local dash_h = max(64, min(84, floor(ch * 0.25)))
    local view_h = ch - dash_h

    if (state.hurt_flash or 0) > 0 then
        draw_rect(cx + 8, cy + 8, cw - 16, view_h - 10, pal.COL_CRIMSON_3, 2)
    end

    if state.help_open and state.phase == "PLAY" then
        menu.draw(state, cx, cy, cw, ch)
    end

    map_ui.draw(state, cx, cy, cw, view_h)

    if state.phase == "DOCKED" then
        starport.draw(state, cx, cy, cw, ch)
    elseif state.phase == "TITLE" then
        menu.draw(state, cx, cy, cw, ch)
    elseif state.phase ~= "PLAY" then
        local bw, bh = min(cw - 24, 332), 166
        local ox, oy = cx + floor((cw - bw) * 0.5), cy + floor((view_h - bh) * 0.5)
        fill(ox, oy, bw, bh, pal.COL_BLACK, 2)
        draw_rect(ox, oy, bw, bh, pal.COL_CYAN, 2)
        draw_text("SHIP DESTROYED", ox + 74, oy + 28, 1, pal.COL_CRIMSON_3, 2)
        draw_text(string.format("WAVE %d  SCORE %d", state.wave, state.score), ox + 62, oy + 58, 1, pal.COL_GOLD, 2)
        fill(ox + 60, oy + 108, bw - 120, 26, pal.COL_CRIMSON_2, 2)
        draw_rect(ox + 60, oy + 108, bw - 120, 26, pal.COL_CRIMSON_3, 2)
        draw_text("SPACE: RELAUNCH", ox + floor(bw * 0.5) - 60, oy + 117, 1, pal.COL_WHITE, 2)
    end
end

return M
