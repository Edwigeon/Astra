-- =============================================================================
-- Astra 2.5D Per-Ship Cockpits, Parallax Sway & Sun-Reactive Canopy Struts
-- =============================================================================
local load_mod = _G._astra_load_mod or require
local pal      = load_mod("data/palette.dat")
local ships    = load_mod("data/ships.dat")
local math3d   = load_mod("core/math3d")
local gauges   = load_mod("render/cockpit_gauges")

local M = {}

local floor, min, max = math.floor, math.min, math.max

function M.update_sway(state)
    local tgt_x = -((state.mouse_yaw or 0) + (state.k_yr > 0 and 0.6 or 0) - (state.k_yl > 0 and 0.6 or 0)) * 4.5
    local tgt_y = -((state.mouse_pitch or 0) + (state.k_pd > 0 and 0.5 or 0) - (state.k_pu > 0 and 0.5 or 0)) * 3.5
    local accel = max(-30, min(30, state.accel_rate or 0))
    tgt_y = tgt_y + accel * 0.08
    if (state.hurt_flash or 0) > 0 then
        tgt_x = tgt_x + (math.random() - 0.5) * 6.0
        tgt_y = tgt_y + (math.random() - 0.5) * 6.0
    end
    tgt_x, tgt_y = max(-7.0, min(7.0, tgt_x)), max(-5.0, min(5.0, tgt_y))
    state.cockpit_sx = (state.cockpit_sx or 0) * 0.80 + tgt_x * 0.20
    state.cockpit_sy = (state.cockpit_sy or 0) * 0.80 + tgt_y * 0.20
    return state.cockpit_sx, state.cockpit_sy
end

local function draw_canopy_frame(state, cx, cy, cw, view_h, sx, sy, ship, col_l, col_r, col_top)
    local vdp = _G.vdp
    local fill = vdp.fill_rect
    local arch = ship.cockpit or "talon"
    local ox, oy = floor(sx), floor(sy)

    fill(cx, cy, cw, 6, pal.COL_SLATE_1, 2)
    fill(cx, cy, 6, view_h, pal.COL_SLATE_1, 2)
    fill(cx + cw - 6, cy, 6, view_h, pal.COL_SLATE_1, 2)
    vdp.draw_rect(cx + 6, cy + 6, cw - 12, view_h - 6, pal.COL_SLATE_3, 2)

    if arch == "talon" then
        for s = 0, 32, 2 do
            local lx, rx = cx + 6 + s + ox, cx + cw - 9 - s + ox
            local ty, by = cy + 6 + floor(s * 0.72) + oy, cy + view_h - 6 - floor(s * 0.58) + oy
            fill(lx, ty, 3, 2, col_l, 2); fill(rx, ty, 3, 2, col_r, 2)
            fill(lx, by, 4, 2, col_l, 2); fill(rx - 1, by, 4, 2, col_r, 2)
        end
        fill(cx + floor(cw * 0.5) - 48 + ox, cy + 6 + oy, 96, 3, col_top, 2)
    elseif arch == "aegis" then
        fill(cx + 22 + ox, cy + 6 + oy, cw - 44, 3, col_top, 2)
        for s = 0, 26, 2 do
            fill(cx + 12 + floor(s * 0.55) + ox, cy + 6 + s + oy, 3, 2, col_l, 2)
            fill(cx + cw - 15 - floor(s * 0.55) + ox, cy + 6 + s + oy, 3, 2, col_r, 2)
            fill(cx + 6 + s + ox, cy + view_h - 6 - floor(s * 0.48) + oy, 3, 2, col_l, 2)
            fill(cx + cw - 9 - s + ox, cy + view_h - 6 - floor(s * 0.48) + oy, 3, 2, col_r, 2)
        end
    elseif arch == "atlas" then
        fill(cx + 6, cy + 6, cw - 12, 5, col_top, 2)
        for s = 0, 28, 2 do
            fill(cx + 10 + floor(s * 0.4) + ox, cy + 10 + s * 2 + oy, 5, 3, col_l, 2)
            fill(cx + cw - 15 - floor(s * 0.4) + ox, cy + 10 + s * 2 + oy, 5, 3, col_r, 2)
        end
        fill(cx + floor(cw * 0.5) - 70 + ox, cy + 10 + oy, 140, 4, pal.COL_SLATE_2, 2)
    else
        for s = 0, 22, 2 do
            fill(cx + 6 + s + ox, cy + view_h - 6 - floor(s * 0.65) + oy, 3, 2, col_l, 2)
            fill(cx + cw - 9 - s + ox, cy + view_h - 6 - floor(s * 0.65) + oy, 3, 2, col_r, 2)
        end
        fill(cx + 14 + ox, cy + 28 + oy, 3, view_h - 54, col_l, 2)
        fill(cx + cw - 17 + ox, cy + 28 + oy, 3, view_h - 54, col_r, 2)
    end

    if (state.laser_flash or 0) > 0 then
        fill(cx + 22, cy + view_h - 14, 14, 10, ship.trim or pal.COL_CYAN, 2)
        fill(cx + cw - 36, cy + view_h - 14, 14, 10, ship.trim or pal.COL_CYAN, 2)
    end
end

function M.draw_cockpit(state, cx, cy, cw, ch, sx, sy)
    local vdp = _G.vdp
    local fill = vdp.fill_rect
    local dash_h = max(64, min(84, floor(ch * 0.25)))
    local view_h = ch - dash_h
    local ship = ships.get_ship(state.ship_id)
    local trim = ship.trim or pal.COL_CYAN

    local sdx, sdy, sdz = math3d.v_norm(-state.px, -state.py, -state.pz)
    local dot_r = sdx * state.rx + sdy * state.ry + sdz * state.rz
    local dot_u = sdx * state.ux + sdy * state.uy + sdz * state.uz
    local col_l = (dot_r < -0.25) and pal.highlight_col(pal.COL_SLATE_2) or ((dot_r > 0.25) and pal.shadow_col(pal.COL_SLATE_2) or pal.COL_SLATE_2)
    local col_r = (dot_r > 0.25)  and pal.highlight_col(pal.COL_SLATE_2) or ((dot_r < -0.25) and pal.shadow_col(pal.COL_SLATE_2) or pal.COL_SLATE_2)
    local col_top = (dot_u > 0.25) and pal.highlight_col(pal.COL_SLATE_2) or pal.COL_SLATE_2

    draw_canopy_frame(state, cx, cy, cw, view_h, sx, sy, ship, col_l, col_r, col_top)

    local cx_off, cy_off = floor(sx * 0.5), floor(sy * 0.5)
    local dy = cy + view_h
    fill(cx, dy - 3, cw, 3, pal.shadow_col(trim), 2)
    fill(cx + 12 + cx_off, dy - 5 + cy_off, cw - 24, 3, col_top, 2)
    fill(cx, dy, cw, dash_h, pal.COL_SLATE_1, 2)
    vdp.draw_rect(cx, dy, cw, dash_h, pal.COL_SLATE_3, 2)

    gauges.draw_gauges(state, cx, cy, cw, ch, dy, dash_h, cx_off, cy_off)
end

return M
