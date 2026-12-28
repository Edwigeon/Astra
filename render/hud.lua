-- =============================================================================
-- Astra Plane 2 HUD: Orbital Lines, Canopy Combiner, Corridor & Side Drawers
-- =============================================================================
local load_mod = _G._astra_load_mod or require
local pal      = load_mod("data/palette.dat")
local ships    = load_mod("data/ships.dat")
local ctrl     = load_mod("data/controls.dat")
local math3d   = load_mod("core/math3d")
local draw2d   = load_mod("render/draw2d")

local M = {}

local floor, min, max = math.floor, math.min, math.max
local sqrt, cos, sin, atan2, asin = math.sqrt, math.cos, math.sin, math.atan2, math.asin

local function make_orb_lut(segs)
    local c, s = {}, {}
    local step = 6.2831853 / segs
    for i = 0, segs do
        local a = (i == segs) and 0 or (i * step)
        c[i + 1], s[i + 1] = cos(a), sin(a)
    end
    return c, s
end

local ORB_C24, ORB_S24 = make_orb_lut(24)
local ORB_C40, ORB_S40 = make_orb_lut(40)

function M.draw_orbital_lines_p2(state, cx, cy, cw, view_h, focal, cx_p1, cy_p1)
    if not state.orbital_lines then return end
    local sys = _G.sys
    if sys and sys.cycles_remaining and sys.cycles_remaining() < 140000 then return end
    local nav_tgt = state.nav_list and state.nav_list[state.nav_idx]
    local min_x, min_y = cx + 6, cy + 6
    local max_x, max_y = cx + cw - 7, cy + view_h - 3
    local nz = ctrl.NEAR_Z
    local draw_seg = draw2d.draw_line_p2

    local star_sx, star_sy, star_cz, star_r_px = 0, 0, -1, 0
    if state.star then
        local scx, scy, scz = math3d.world_to_cam(state, 0, 0, 0)
        if scz > 2.0 then
            star_cz = scz
            star_sx = (cx_p1 + (scx / scz) * focal) * 3.0
            star_sy = (cy_p1 + (scy / scz) * focal) * 3.0
            star_r_px = ((state.star.radius / scz) * focal) * 3.0
        end
    end

    for _, pl in ipairs(state.planets or {}) do
        if sys and sys.cycles_remaining and sys.cycles_remaining() < 110000 then break end
        local r = pl.orbit_r
        if r and r > 0 then
            local is_locked = nav_tgt and (nav_tgt == pl or nav_tgt.host_planet == pl.name)
            local segs = is_locked and 40 or 24
            local c_lut = is_locked and ORB_C40 or ORB_C24
            local s_lut = is_locked and ORB_S40 or ORB_S24
            local col_near = is_locked and (pl.edge or pal.COL_CYAN) or pal.shadow_col(pal.COL_SLATE_3)
            local col_far  = is_locked and pal.shadow_col(pl.edge or pal.COL_CYAN) or pal.shadow_col(pal.COL_SLATE_2)
            local y = pl.y

            local prev_x, prev_y, prev_z
            for s = 1, segs + 1 do
                local wx, wz = c_lut[s] * r, s_lut[s] * r
                local cx_c, cy_c, cz_c = math3d.world_to_cam(state, wx, y, wz)
                if s > 1 and (prev_z >= nz or cz_c >= nz) then
                    local x0, y0, z0 = prev_x, prev_y, prev_z
                    local x1, y1, z1 = cx_c, cy_c, cz_c
                    if z0 < nz then
                        local t = (nz - z0) / (z1 - z0)
                        x0 = x0 + (x1 - x0) * t; y0 = y0 + (y1 - y0) * t; z0 = nz
                    elseif z1 < nz then
                        local t = (nz - z1) / (z0 - z1)
                        x1 = x1 + (x0 - x1) * t; y1 = y1 + (y0 - y1) * t; z1 = nz
                    end
                    local sx0 = (cx_p1 + (x0 / z0) * focal) * 3.0
                    local sy0 = (cy_p1 + (y0 / z0) * focal) * 3.0
                    local sx1 = (cx_p1 + (x1 / z1) * focal) * 3.0
                    local sy1 = (cy_p1 + (y1 / z1) * focal) * 3.0
                    if not ((sx0 < min_x and sx1 < min_x) or (sx0 > max_x and sx1 > max_x) or (sy0 < min_y and sy1 < min_y) or (sy0 > max_y and sy1 > max_y)) then
                        local mid_z = (z0 + z1) * 0.5
                        local occluded = false
                        if star_cz > 0 and mid_z > star_cz and star_r_px > 4 then
                            local mx, my = (sx0 + sx1) * 0.5 - star_sx, (sy0 + sy1) * 0.5 - star_sy
                            if (mx * mx + my * my) < (star_r_px * star_r_px * 0.9) then occluded = true end
                        end
                        if not occluded and mid_z >= 140.0 then
                            draw_seg(sx0, sy0, sx1, sy1, (star_cz > 0 and mid_z > star_cz) and col_far or col_near, min_x, min_y, max_x, max_y)
                        end
                    end
                end
                prev_x, prev_y, prev_z = cx_c, cy_c, cz_c
            end
        end
    end
end

function M.draw_canopy_hud(state, cx, cy, cw, view_h, focal, cx_p1, cy_p1, sway_x, sway_y)
    local vdp = _G.vdp
    local fill, draw_rect, draw_text = vdp.fill_rect, vdp.draw_rect, vdp.draw_text
    local mx = cx + floor(cw * 0.5)
    local my = cy + floor(view_h * 0.5)
    local ship = ships.get_ship(state.ship_id)

    local ret_col = ship.trim or pal.COL_VERDANT_3
    fill(mx - 10, my, 6, 1, ret_col, 2)
    fill(mx + 5, my, 6, 1, ret_col, 2)
    fill(mx, my - 10, 1, 6, ret_col, 2)
    fill(mx, my + 5, 1, 6, ret_col, 2)
    draw_rect(mx - 15, my - 15, 30, 30, pal.shadow_col(ret_col), 2)

    if state.phase == "PLAY" then
        local hdg = floor((atan2(state.fx, state.fz) * 57.2958) % 360)
        local pit = floor(asin(max(-1, min(1, state.fy))) * 57.2958)
        draw_text(string.format("HDG %03d  PIT %+03d", hdg, pit), mx - 58 + floor(sway_x * 0.4), cy + 12 + floor(sway_y * 0.4), 1, pal.COL_AZURE_2, 2)

        local h_off, r_tilt = floor(state.fy * 28), floor(state.ry * 18)
        fill(mx - 34, my + h_off - r_tilt, 14, 1, pal.COL_AZURE_2, 2)
        fill(mx + 20, my + h_off + r_tilt, 14, 1, pal.COL_AZURE_2, 2)

        if (state.cur_speed or 0) > 2.0 then
            local vx_c, vy_c, vz_c = math3d.dir_to_cam(state, state.vel_x or 0, state.vel_y or 0, state.vel_z or 1)
            if vz_c > 0.5 then
                local psx = floor((cx_p1 + (vx_c / vz_c) * focal) * 3)
                local psy = floor((cy_p1 + (vy_c / vz_c) * focal) * 3)
                if psx > cx + 14 and psx < cx + cw - 14 and psy > cy + 14 and psy < cy + view_h - 14 then
                    draw_rect(psx - 3, psy - 3, 6, 6, pal.COL_VERDANT_3, 2)
                    fill(psx, psy, 1, 1, pal.COL_WHITE, 2)
                end
            elseif vz_c < -0.5 then
                local rsx = floor((cx_p1 + ((-vx_c) / (-vz_c)) * focal) * 3)
                local rsy = floor((cy_p1 + ((-vy_c) / (-vz_c)) * focal) * 3)
                if rsx > cx + 14 and rsx < cx + cw - 14 and rsy > cy + 14 and rsy < cy + view_h - 14 then
                    draw_rect(rsx - 3, rsy - 3, 6, 6, pal.COL_GOLD, 2)
                end
            end
        end
    end

    if state.mouse_flight and state.phase == "PLAY" and not state.map_open and not state.help_open then
        local sx = mx + floor((state.mouse_nx or 0) * cw * 0.45)
        local sy = my + floor((state.mouse_ny or 0) * view_h * 0.45)
        draw_rect(sx - 3, sy - 3, 6, 6, pal.COL_CYAN, 2)
    end

    local nav_tgt = state.nav_list and state.nav_list[state.nav_idx]
    if nav_tgt and state.phase == "PLAY" and not state.map_open then
        local dx, dy_w, dz = nav_tgt.x - state.px, nav_tgt.y - state.py, nav_tgt.z - state.pz
        local nd = sqrt(dx * dx + dy_w * dy_w + dz * dz)
        local eta_s = min(999, floor(nd / max(1.0, state.cur_speed or 1.0)))
        local tx, ty, tz = math3d.world_to_cam(state, nav_tgt.x, nav_tgt.y, nav_tgt.z)

        local hide_box = (nav_tgt.kind == "planet" and state.near_planet == nav_tgt and (state.planet_alt or 9999) < (nav_tgt.radius or 200) * 0.4)
        if not hide_box then
            if tz > 1.0 then
                local nx = floor((cx_p1 + (tx / tz) * focal) * 3)
                local ny = floor((cy_p1 + (ty / tz) * focal) * 3)
                if nx > cx + 12 and nx < cx + cw - 12 and ny > cy + 12 and ny < cy + view_h - 12 then
                    draw_rect(nx - 6, ny - 6, 12, 12, pal.COL_CYAN, 2)
                    draw_text(draw2d.fmt_dist(nd), nx - 14, ny + 9, 1, pal.COL_CYAN, 2)
                end
            else
                local ax = max(cx + 16, min(cx + cw - 20, mx + floor(tx * 4)))
                local ay = max(cy + 16, min(cy + view_h - 20, my + floor(ty * 4)))
                fill(ax - 3, ay - 3, 6, 6, pal.COL_CYAN, 2)
            end
        end

        local nw = 170
        local nx0, ny0 = cx + cw - nw - 10, cy + 10
        if vdp.fill_rect_dither then vdp.fill_rect_dither(nx0, ny0, nw, 38, pal.COL_BLACK, 11, 2)
        else fill(nx0, ny0, nw, 38, pal.COL_BLACK, 2) end
        draw_rect(nx0, ny0, nw, 38, pal.COL_AZURE_2, 2)
        draw_text("NAV:" .. nav_tgt.name:sub(1, 14):upper(), nx0 + 6, ny0 + 4, 1, pal.COL_CYAN, 2)
        draw_text(string.format("DST:%-6s ETA:%2ds", draw2d.fmt_dist(nd), eta_s), nx0 + 6, ny0 + 15, 1, pal.COL_SILVER, 2)
        local line3, line3_col
        if state.orbit_assist and state.orbit_assist.body then
            line3, line3_col = "ORBITING [K]", pal.COL_CYAN
        elseif state.supercruise and state.sc_overshoot and not state.cruise_assist then
            line3, line3_col = "SLOW! OVERSHOOT", pal.COL_CRIMSON_3
        elseif state.cruise_assist and state.cruise_braking then
            line3, line3_col = "CRUISE: BRAKING", pal.COL_GOLD
        elseif state.cruise_assist then
            line3, line3_col = "CRUISE: ACTIVE", pal.COL_VERDANT_3
        elseif state.supercruise and nd < 2500 then
            line3, line3_col = "DROP READY [B]", pal.COL_GOLD
        elseif state.supercruise then
            line3, line3_col = "BRK:" .. draw2d.fmt_dist(state.stop_dist or 0), pal.COL_SILVER
        elseif nd < 120 then
            line3, line3_col = "IN RANGE", pal.COL_GOLD
        else
            line3, line3_col = "[Y]LOCK [U]CRUISE", pal.COL_SLATE_3
        end
        draw_text(line3, nx0 + 6, ny0 + 26, 1, line3_col, 2)
    end

    if state.phase == "PLAY" and not state.map_open and not state.help_open then
        local st_cor = (state.autodock and state.autodock.station) or (state.near_station and (state.station_dist or 9999) <= 260.0 and state.near_station)
        if st_cor then
            local gate_col = state.autodock and pal.COL_VERDANT_3 or pal.COL_CYAN
            local min_x, min_y, max_x, max_y = cx + 2, cy + 2, cx + cw - 3, cy + view_h - 3
            local f3, cx3, cy3 = focal * 3.0, cx_p1 * 3.0, cy_p1 * 3.0
            for gi = 1, 4 do
                local gz, hw = st_cor.z - (gi * 32), 7 + gi * 2.5
                local c0x, c0y, c0z = math3d.world_to_cam(state, st_cor.x - hw, st_cor.y - hw, gz)
                local c1x, c1y, c1z = math3d.world_to_cam(state, st_cor.x + hw, st_cor.y - hw, gz)
                local c2x, c2y, c2z = math3d.world_to_cam(state, st_cor.x + hw, st_cor.y + hw, gz)
                local c3x, c3y, c3z = math3d.world_to_cam(state, st_cor.x - hw, st_cor.y + hw, gz)
                if c0z > 1.2 and c1z > 1.2 and c2z > 1.2 and c3z > 1.2 then
                    local x0 = floor(cx3 + (c0x / c0z) * f3 + 0.5)
                    local y0 = floor(cy3 + (c0y / c0z) * f3 + 0.5)
                    local x1 = floor(cx3 + (c1x / c1z) * f3 + 0.5)
                    local y1 = floor(cy3 + (c1y / c1z) * f3 + 0.5)
                    local x2 = floor(cx3 + (c2x / c2z) * f3 + 0.5)
                    local y2 = floor(cy3 + (c2y / c2z) * f3 + 0.5)
                    local x3 = floor(cx3 + (c3x / c3z) * f3 + 0.5)
                    local y3 = floor(cy3 + (c3y / c3z) * f3 + 0.5)
                    draw2d.draw_line_p2(x0, y0, x1, y1, gate_col, min_x, min_y, max_x, max_y)
                    draw2d.draw_line_p2(x1, y1, x2, y2, gate_col, min_x, min_y, max_x, max_y)
                    draw2d.draw_line_p2(x2, y2, x3, y3, gate_col, min_x, min_y, max_x, max_y)
                    draw2d.draw_line_p2(x3, y3, x0, y0, gate_col, min_x, min_y, max_x, max_y)
                end
            end
        end

        if state.autodock then
            local amsg = string.format("AUTODOCK [%s] - MANUAL INPUT OVERRIDES", state.autodock.stage or "APPROACH")
            draw_text(amsg, mx - floor(#amsg * 4), cy + 24, 1, pal.COL_VERDANT_3, 2)
        elseif state.near_planet then
            local pmsg = string.format("ORBIT: %s  ALT:%s", state.near_planet.name:upper(), draw2d.fmt_dist(state.planet_alt or 0))
            draw_text(pmsg, mx - floor(#pmsg * 4), cy + 24, 1, (state.heat or 0) > 25 and pal.COL_CRIMSON_3 or pal.COL_CYAN, 2)
            if (state.heat or 0) > 25 then
                draw_text("THERMAL CORONA/ATMOSPHERE HEAT!", mx - 124, cy + 36, 1, pal.COL_CRIMSON_3, 2)
            elseif state.near_planet.ports and state.near_planet.ports[1] and (state.planet_alt or 9999) <= 260.0 then
                local lmsg = "[C] AUTOLAND: " .. state.near_planet.ports[1].name:upper()
                draw_text(lmsg, mx - floor(#lmsg * 4), cy + 36, 1, pal.COL_GOLD, 2)
            end
        elseif state.near_station and state.station_dist <= 260.0 then
            local smsg = "[C] " .. (state.station_dist <= 65.0 and "DOCK: " or "AUTODOCK: ") .. state.near_station.name:upper()
            draw_text(smsg, mx - floor(#smsg * 4), cy + 24, 1, pal.COL_GOLD, 2)
        elseif state.msg_t and state.msg_t > 0 and state.msg then
            draw_text(state.msg, mx - floor(#state.msg * 4), cy + 24, 1, pal.COL_GOLD, 2)
        end
    end
end

function M.draw_side_drawers(state, cx, cy, cw, view_h)
    if state.phase ~= "PLAY" or state.map_open or state.help_open then return end
    local vdp = _G.vdp
    local fill, draw_rect, draw_text = vdp.fill_rect, vdp.draw_rect, vdp.draw_text

    if state.drawer_left then
        local dw, dh = min(192, floor(cw * 0.34)), min(view_h - 46, 196)
        local dx0, dy0 = cx + 10, cy + 38
        if vdp.fill_rect_dither then vdp.fill_rect_dither(dx0, dy0, dw, dh, pal.COL_BLACK, 12, 2)
        else fill(dx0, dy0, dw, dh, pal.COL_BLACK, 2) end
        draw_rect(dx0, dy0, dw, dh, pal.COL_CYAN, 2)
        draw_text("[1] NAV & CONTACTS", dx0 + 6, dy0 + 5, 1, pal.COL_CYAN, 2)
        fill(dx0 + 4, dy0 + 15, dw - 8, 1, pal.COL_SLATE_2, 2)

        local y = dy0 + 20
        for idx, b in ipairs(state.nav_list or {}) do
            if y + 14 > dy0 + dh - 14 then break end
            local dx, dy, dz = b.x - state.px, b.y - state.py, b.z - state.pz
            local dist = sqrt(dx * dx + dy * dy + dz * dz)
            local is_sel = (idx == state.nav_idx)
            if is_sel then fill(dx0 + 4, y - 1, dw - 8, 12, pal.COL_AZURE_1, 2) end
            local col = is_sel and pal.COL_GOLD or ((b.kind == "citadel" or b.kind == "outpost") and pal.COL_CYAN or pal.COL_SILVER)
            draw_text(string.format("%-12s %6s", b.name:sub(1, 12):upper(), draw2d.fmt_dist(dist)), dx0 + 6, y + 1, 1, col, 2)
            y = y + 14
        end
        draw_text("CLICK ITEM OR [V] TO LOCK", dx0 + 6, dy0 + dh - 12, 1, pal.COL_SLATE_3, 2)
    end

    if state.drawer_right then
        local dw, dh = min(192, floor(cw * 0.34)), min(view_h - 56, 178)
        local dx0, dy0 = cx + cw - dw - 10, cy + 52
        if vdp.fill_rect_dither then vdp.fill_rect_dither(dx0, dy0, dw, dh, pal.COL_BLACK, 12, 2)
        else fill(dx0, dy0, dw, dh, pal.COL_BLACK, 2) end
        draw_rect(dx0, dy0, dw, dh, pal.COL_GOLD, 2)
        draw_text("[2] SHIP & SYSTEMS", dx0 + 6, dy0 + 5, 1, pal.COL_GOLD, 2)
        fill(dx0 + 4, dy0 + 15, dw - 8, 1, pal.COL_SLATE_2, 2)

        local ship = ships.get_ship(state.ship_id)
        draw_text(ship.name .. " (" .. ship.role:sub(1, 10) .. ")", dx0 + 6, dy0 + 20, 1, pal.COL_WHITE, 2)
        draw_text(string.format("HULL:%3d%%  SHLD:%3d%%", floor(state.hull or 100), floor(state.shield or 100)), dx0 + 6, dy0 + 34, 1, pal.COL_CYAN, 2)
        draw_text(string.format("CARGO: 0 / %d TONS", ship.cargo_cap), dx0 + 6, dy0 + 48, 1, pal.COL_SILVER, 2)
        draw_text(string.format("CR: %d   FUEL: %.1fLY", state.credits or 0, state.fuel or 0), dx0 + 6, dy0 + 62, 1, pal.COL_GOLD, 2)

        fill(dx0 + 4, dy0 + 76, dw - 8, 1, pal.COL_SLATE_2, 2)
        draw_text("[Z] FA      : " .. ((state.flight_assist ~= false) and "ON" or "OFF"), dx0 + 6, dy0 + 82, 1, pal.COL_VERDANT_3, 2)
        draw_text("[O] ORBITS  : " .. (state.orbital_lines and "ON" or "OFF"), dx0 + 6, dy0 + 96, 1, pal.COL_CYAN, 2)
        draw_text("[U] C.ASSIST: " .. (state.cruise_assist and "ON" or "OFF"), dx0 + 6, dy0 + 110, 1, pal.COL_CYAN, 2)
        local cmode = (state.settings and state.settings.control_mode) or ((state.settings and state.settings.gamepad) and "GAMEPAD" or "MOUSE")
        draw_text("[M] MODE    : " .. cmode, dx0 + 6, dy0 + 124, 1, pal.COL_CYAN, 2)
        draw_text("SOI: " .. (state.soi_name or "DEEP SPACE"):sub(1, 16), dx0 + 6, dy0 + 144, 1, pal.COL_SLATE_3, 2)
    end
end

return M
