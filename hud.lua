-- =============================================================================
-- Astra Plane 2 HD HUD: Smooth Orbital Lines, Far-LOD Beacons & Side Drawers
-- =============================================================================
local load_mod = _G._astra_load_mod or require
local cfg      = load_mod("config")
local math3d   = load_mod("math3d")

local M = {}

local floor, abs, min, max = math.floor, math.abs, math.min, math.max
local sqrt, cos, sin, atan2, asin = math.sqrt, math.cos, math.sin, math.atan2, math.asin

function M.fmt_dist(d)
    local m = d * 10.0
    if m >= 1000000.0 then
        return string.format("%.2fMm", m / 1000000.0)
    elseif m >= 1000.0 then
        return string.format("%.1fkm", m / 1000.0)
    else
        return string.format("%dm", floor(m))
    end
end

function M.fmt_spd(u)
    local mps = u * 10.0
    if mps >= 1000.0 then
        return string.format("%.1fkm/s", mps / 1000.0)
    else
        return string.format("%dm/s", floor(mps + 0.5))
    end
end

-- 2D Cohen-Sutherland clipping + Run-Length Span-Bresenham on Plane 2 (5x-15x fewer FFI calls)
local INSIDE, LEFT, RIGHT, BOTTOM, TOP = 0, 1, 2, 4, 8

local function outcode(x, y, x0, y0, x1, y1)
    local c = INSIDE
    if x < x0 then c = c + LEFT elseif x > x1 then c = c + RIGHT end
    if y < y0 then c = c + TOP  elseif y > y1 then c = c + BOTTOM end
    return c
end

function M.draw_line_p2(ax, ay, bx, by, col, min_x, min_y, max_x, max_y)
    local c0 = outcode(ax, ay, min_x, min_y, max_x, max_y)
    local c1 = outcode(bx, by, min_x, min_y, max_x, max_y)
    for _ = 1, 8 do
        if (c0 == 0 and c1 == 0) then break end
        -- Bitwise AND check without Lua 5.3+ bit32 dependency using arithmetic
        local both_l = (c0 % 2 == 1) and (c1 % 2 == 1)
        local both_r = (floor(c0 / 2) % 2 == 1) and (floor(c1 / 2) % 2 == 1)
        local both_t = (floor(c0 / 8) % 2 == 1) and (floor(c1 / 8) % 2 == 1)
        local both_b = (floor(c0 / 4) % 2 == 1) and (floor(c1 / 4) % 2 == 1)
        if both_l or both_r or both_t or both_b then return end

        local co = (c0 ~= 0) and c0 or c1
        local x, y = 0, 0
        local dx, dy = bx - ax, by - ay
        if floor(co / 8) % 2 == 1 then
            x = ax + dx * (min_y - ay) / (dy ~= 0 and dy or 1); y = min_y
        elseif floor(co / 4) % 2 == 1 then
            x = ax + dx * (max_y - ay) / (dy ~= 0 and dy or 1); y = max_y
        elseif floor(co / 2) % 2 == 1 then
            y = ay + dy * (max_x - ax) / (dx ~= 0 and dx or 1); x = max_x
        elseif co % 2 == 1 then
            y = ay + dy * (min_x - ax) / (dx ~= 0 and dx or 1); x = min_x
        end
        if co == c0 then
            ax, ay = x, y
            c0 = outcode(ax, ay, min_x, min_y, max_x, max_y)
        else
            bx, by = x, y
            c1 = outcode(bx, by, min_x, min_y, max_x, max_y)
        end
    end

    local ix0, iy0 = floor(ax + 0.5), floor(ay + 0.5)
    local ix1, iy1 = floor(bx + 0.5), floor(by + 0.5)
    local fill = _G.vdp.fill_rect

    if iy0 == iy1 then
        local sx = min(ix0, ix1)
        fill(sx, iy0, abs(ix1 - ix0) + 1, 1, col, 2)
        return
    elseif ix0 == ix1 then
        local sy = min(iy0, iy1)
        fill(ix0, sy, 1, abs(iy1 - iy0) + 1, col, 2)
        return
    end

    local dx = abs(ix1 - ix0)
    local dy = abs(iy1 - iy0)
    local sx = (ix0 < ix1) and 1 or -1
    local sy = (iy0 < iy1) and 1 or -1

    if dx >= dy then
        -- Shallow line: batch horizontal runs
        local err = dx - dy
        local run_x = ix0
        local run_len = 1
        local x, y = ix0, iy0
        for _ = 1, dx do
            local e2 = 2 * err
            if e2 > -dy then
                err = err - dy
                x = x + sx
            end
            if e2 < dx then
                fill(sx > 0 and run_x or (run_x - run_len + 1), y, run_len, 1, col, 2)
                err = err + dx
                y = y + sy
                run_x = x
                run_len = 1
            else
                run_len = run_len + 1
            end
        end
        fill(sx > 0 and run_x or (run_x - run_len + 1), y, run_len, 1, col, 2)
    else
        -- Steep line: batch vertical runs
        local err = dy - dx
        local run_y = iy0
        local run_len = 1
        local x, y = ix0, iy0
        for _ = 1, dy do
            local e2 = 2 * err
            if e2 > -dx then
                err = err - dx
                y = y + sy
                run_len = run_len + 1
            end
            if e2 < dy then
                fill(x, sy > 0 and run_y or (run_y - run_len + 1), 1, run_len, col, 2)
                err = err + dy
                x = x + sx
                run_y = y
                run_len = 1
            end
        end
        fill(x, sy > 0 and run_y or (run_y - run_len + 1), 1, run_len, col, 2)
    end
end

-- Smooth Connected 3D Orbital Lines on Plane 2 (near-clipped + span-Bresenham)
function M.draw_orbital_lines_p2(state, cx, cy, cw, view_h, focal, cx_p1, cy_p1)
    if not state.orbital_lines then return end
    local nav_tgt = state.nav_list and state.nav_list[state.nav_idx]
    local min_x, min_y = cx + 6, cy + 6
    local max_x, max_y = cx + cw - 7, cy + view_h - 3
    local nz = cfg.NEAR_Z
    local draw_seg = M.draw_line_p2

    -- Star screen-space disc for simple occlusion skip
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
        local r = pl.orbit_r
        if r and r > 0 then
            local is_locked = nav_tgt and (nav_tgt == pl or nav_tgt.host_planet == pl.name)
            local segs = is_locked and 84 or 48
            local col_near = is_locked and (pl.edge or cfg.COL_CYAN) or cfg.shadow_col(cfg.COL_SLATE_3)
            local col_far  = is_locked and cfg.shadow_col(pl.edge or cfg.COL_CYAN) or cfg.shadow_col(cfg.COL_SLATE_2)
            local y = pl.y
            local step = 6.2831853 / segs

            local prev_x, prev_y, prev_z
            for s = 0, segs do
                local a = (s == segs) and 0 or (s * step)
                local wx = cos(a) * r
                local wz = sin(a) * r
                local cx_c, cy_c, cz_c = math3d.world_to_cam(state, wx, y, wz)
                if s > 0 and (prev_z >= nz or cz_c >= nz) then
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
                    local mid_z = (z0 + z1) * 0.5
                    local occluded = false
                    if star_cz > 0 and mid_z > star_cz and star_r_px > 4 then
                        local mx = (sx0 + sx1) * 0.5 - star_sx
                        local my = (sy0 + sy1) * 0.5 - star_sy
                        if (mx * mx + my * my) < (star_r_px * star_r_px * 0.9) then
                            occluded = true
                        end
                    end
                    if not occluded then
                        local col = (star_cz > 0 and mid_z > star_cz) and col_far or col_near
                        draw_seg(sx0, sy0, sx1, sy1, col, min_x, min_y, max_x, max_y)
                    end
                end
                prev_x, prev_y, prev_z = cx_c, cy_c, cz_c
            end
        end
    end
end

-- Crisp 1:1 Plane 2 Far-LOD Beacons (replaces chunky 6x6 Plane 1 far dots)
function M.draw_far_beacons_p2(state, cx, cy, cw, view_h, focal, cx_p1, cy_p1)
    local beacons = state.far_beacons
    if not beacons or #beacons == 0 then return end
    local vdp = _G.vdp
    local fill = vdp.fill_rect
    local draw_rect = vdp.draw_rect
    local min_x, min_y = cx + 8, cy + 8
    local max_x, max_y = cx + cw - 10, cy + view_h - 6

    for i = 1, #beacons do
        local b = beacons[i]
        local sx = floor((cx_p1 + (b.cx_o / b.cz) * focal) * 3.0 + 0.5)
        local sy = floor((cy_p1 + (b.cy_o / b.cz) * focal) * 3.0 + 0.5)
        if sx >= min_x and sx <= max_x and sy >= min_y and sy <= max_y then
            if b.kind == "star" then
                fill(sx - 2, sy, 5, 1, cfg.COL_WHITE, 2)
                fill(sx, sy - 2, 1, 5, cfg.COL_WHITE, 2)
                fill(sx - 1, sy - 1, 3, 3, b.col or cfg.COL_GOLD, 2)
            elseif b.kind == "station" then
                draw_rect(sx - 2, sy - 2, 5, 5, cfg.COL_CYAN, 2)
                fill(sx, sy, 1, 1, cfg.COL_WHITE, 2)
            elseif b.kind == "ship" then
                fill(sx - 1, sy - 1, 2, 2, b.col or cfg.COL_CRIMSON_3, 2)
            else
                -- Distant planet
                fill(sx - 1, sy - 1, 3, 3, b.col or cfg.COL_CYAN, 2)
                fill(sx, sy, 1, 1, cfg.COL_WHITE, 2)
            end
        end
    end
end

-- Canopy Combiner HUD (Reticle, Heading/Pitch, Prograde/Retrograde, Nav Box)
function M.draw_canopy_hud(state, cx, cy, cw, view_h, focal, cx_p1, cy_p1, sway_x, sway_y)
    local vdp = _G.vdp
    local fill = vdp.fill_rect
    local draw_rect = vdp.draw_rect
    local draw_text = vdp.draw_text
    local mx = cx + floor(cw * 0.5)
    local my = cy + floor(view_h * 0.5)
    local ship = cfg.get_ship(state.ship_id)

    -- Center Gun-Sight Reticle (fixed to ship boresight)
    local ret_col = ship.trim or cfg.COL_VERDANT_3
    fill(mx - 10, my, 6, 1, ret_col, 2)
    fill(mx + 5, my, 6, 1, ret_col, 2)
    fill(mx, my - 10, 1, 6, ret_col, 2)
    fill(mx, my + 5, 1, 6, ret_col, 2)
    draw_rect(mx - 15, my - 15, 30, 30, cfg.shadow_col(ret_col), 2)

    if state.phase == "PLAY" then
        local hdg = floor((atan2(state.fx, state.fz) * 57.2958) % 360)
        local pit = floor(asin(max(-1, min(1, state.fy))) * 57.2958)
        draw_text(string.format("HDG %03d  PIT %+03d", hdg, pit), mx - 58 + floor(sway_x * 0.4), cy + 12 + floor(sway_y * 0.4), 1, cfg.COL_AZURE_2, 2)

        local h_off = floor(state.fy * 28)
        local r_tilt = floor(state.ry * 18)
        fill(mx - 34, my + h_off - r_tilt, 14, 1, cfg.COL_AZURE_2, 2)
        fill(mx + 20, my + h_off + r_tilt, 14, 1, cfg.COL_AZURE_2, 2)

        -- Prograde & Retrograde velocity pips
        if (state.cur_speed or 0) > 2.0 then
            local vx_c, vy_c, vz_c = math3d.dir_to_cam(state, state.vel_x or 0, state.vel_y or 0, state.vel_z or 1)
            if vz_c > 0.5 then
                local psx = floor((cx_p1 + (vx_c / vz_c) * focal) * 3)
                local psy = floor((cy_p1 + (vy_c / vz_c) * focal) * 3)
                if psx > cx + 14 and psx < cx + cw - 14 and psy > cy + 14 and psy < cy + view_h - 14 then
                    draw_rect(psx - 3, psy - 3, 6, 6, cfg.COL_VERDANT_3, 2)
                    fill(psx, psy, 1, 1, cfg.COL_WHITE, 2)
                end
            elseif vz_c < -0.5 then
                local rsx = floor((cx_p1 + ((-vx_c) / (-vz_c)) * focal) * 3)
                local rsy = floor((cy_p1 + ((-vy_c) / (-vz_c)) * focal) * 3)
                if rsx > cx + 14 and rsx < cx + cw - 14 and rsy > cy + 14 and rsy < cy + view_h - 14 then
                    draw_rect(rsx - 3, rsy - 3, 6, 6, cfg.COL_GOLD, 2)
                end
            end
        end
    end

    if state.mouse_flight and state.phase == "PLAY" and not state.map_open and not state.help_open then
        local sx = mx + floor((state.mouse_nx or 0) * cw * 0.45)
        local sy = my + floor((state.mouse_ny or 0) * view_h * 0.45)
        draw_rect(sx - 3, sy - 3, 6, 6, cfg.COL_CYAN, 2)
    end

    -- Nav Computer Target Marker + Top-Right Translucent Card
    local nav_tgt = state.nav_list and state.nav_list[state.nav_idx]
    if nav_tgt and state.phase == "PLAY" and not state.map_open then
        local dx = nav_tgt.x - state.px
        local dy_w = nav_tgt.y - state.py
        local dz = nav_tgt.z - state.pz
        local nd = sqrt(dx * dx + dy_w * dy_w + dz * dz)
        local spd = max(1.0, state.cur_speed or 1.0)
        local eta_s = min(999, floor(nd / spd))
        local tx, ty, tz = math3d.world_to_cam(state, nav_tgt.x, nav_tgt.y, nav_tgt.z)

        if tz > 1.0 then
            local nx = floor((cx_p1 + (tx / tz) * focal) * 3)
            local ny = floor((cy_p1 + (ty / tz) * focal) * 3)
            if nx > cx + 12 and nx < cx + cw - 12 and ny > cy + 12 and ny < cy + view_h - 12 then
                draw_rect(nx - 6, ny - 6, 12, 12, cfg.COL_CYAN, 2)
                draw_text(M.fmt_dist(nd), nx - 14, ny + 9, 1, cfg.COL_CYAN, 2)
            end
        else
            local ax = max(cx + 16, min(cx + cw - 20, mx + floor(tx * 4)))
            local ay = max(cy + 16, min(cy + view_h - 20, my + floor(ty * 4)))
            fill(ax - 3, ay - 3, 6, 6, cfg.COL_CYAN, 2)
        end

        local nw = 158
        local nx0 = cx + cw - nw - 10
        local ny0 = cy + 10
        if vdp.fill_rect_dither then
            vdp.fill_rect_dither(nx0, ny0, nw, 38, cfg.COL_BLACK, 11, 2)
        else
            fill(nx0, ny0, nw, 38, cfg.COL_BLACK, 2)
        end
        draw_rect(nx0, ny0, nw, 38, cfg.COL_AZURE_2, 2)
        draw_text("NAV:" .. nav_tgt.name:sub(1, 14):upper(), nx0 + 6, ny0 + 4, 1, cfg.COL_CYAN, 2)
        draw_text(string.format("DST:%-6s ETA:%2ds", M.fmt_dist(nd), eta_s), nx0 + 6, ny0 + 15, 1, cfg.COL_SILVER, 2)
        local line3, line3_col
        if state.supercruise and state.sc_overshoot then
            line3 = "SLOW! OVERSHOOT"
            line3_col = cfg.COL_CRIMSON_3
        elseif state.supercruise and nd < 220 then
            line3 = "DROP READY [TAB]"
            line3_col = cfg.COL_GOLD
        elseif state.supercruise then
            line3 = "BRK:" .. M.fmt_dist(state.stop_dist or 0)
            line3_col = cfg.COL_SILVER
        elseif nd < 120 then
            line3 = "DROP READY"
            line3_col = cfg.COL_GOLD
        else
            line3 = state.cruise_assist and "ASSIST:ON [U]" or "[V]NEXT [U]AST"
            line3_col = cfg.COL_SLATE_3
        end
        draw_text(line3, nx0 + 6, ny0 + 26, 1, line3_col, 2)
    end

    -- Planetary Approach / Docking / Status Banner
    if state.phase == "PLAY" and not state.map_open and not state.help_open then
        if state.near_planet then
            local pmsg = string.format("ORBIT: %s  ALT:%s", state.near_planet.name:upper(), M.fmt_dist(state.planet_alt or 0))
            draw_text(pmsg, mx - floor(#pmsg * 4), cy + 24, 1, (state.heat or 0) > 25 and cfg.COL_CRIMSON_3 or cfg.COL_CYAN, 2)
            if (state.heat or 0) > 25 then
                draw_text("THERMAL CORONA/ATMOSPHERE HEAT!", mx - 124, cy + 36, 1, cfg.COL_CRIMSON_3, 2)
            end
        elseif state.near_station and state.station_dist <= 85.0 then
            local smsg = "[C] DOCK: " .. state.near_station.name:upper()
            draw_text(smsg, mx - floor(#smsg * 4), cy + 24, 1, cfg.COL_GOLD, 2)
        elseif state.msg_t and state.msg_t > 0 and state.msg then
            draw_text(state.msg, mx - floor(#state.msg * 4), cy + 24, 1, cfg.COL_GOLD, 2)
        end
    end
end

-- Translucent Bayer-Dithered Side Drawers: [1] Nav & Contacts, [2] Ship & Systems
function M.draw_side_drawers(state, cx, cy, cw, view_h)
    if state.phase ~= "PLAY" or state.map_open or state.help_open then return end
    local vdp = _G.vdp
    local fill = vdp.fill_rect
    local draw_rect = vdp.draw_rect
    local draw_text = vdp.draw_text

    if state.drawer_left then
        local dw = min(192, floor(cw * 0.34))
        local dh = min(view_h - 46, 196)
        local dx0, dy0 = cx + 10, cy + 38
        if vdp.fill_rect_dither then
            vdp.fill_rect_dither(dx0, dy0, dw, dh, cfg.COL_BLACK, 12, 2)
        else
            fill(dx0, dy0, dw, dh, cfg.COL_BLACK, 2)
        end
        draw_rect(dx0, dy0, dw, dh, cfg.COL_CYAN, 2)
        draw_text("[1] NAV & CONTACTS", dx0 + 6, dy0 + 5, 1, cfg.COL_CYAN, 2)
        fill(dx0 + 4, dy0 + 15, dw - 8, 1, cfg.COL_SLATE_2, 2)

        local y = dy0 + 20
        for idx, b in ipairs(state.nav_list or {}) do
            if y + 14 > dy0 + dh - 14 then break end
            local dx = b.x - state.px
            local dy = b.y - state.py
            local dz = b.z - state.pz
            local dist = sqrt(dx * dx + dy * dy + dz * dz)
            local is_sel = (idx == state.nav_idx)
            if is_sel then
                fill(dx0 + 4, y - 1, dw - 8, 12, cfg.COL_AZURE_1, 2)
            end
            local col = is_sel and cfg.COL_GOLD or ((b.kind == "citadel" or b.kind == "outpost") and cfg.COL_CYAN or cfg.COL_SILVER)
            draw_text(string.format("%-12s %6s", b.name:sub(1, 12):upper(), M.fmt_dist(dist)), dx0 + 6, y + 1, 1, col, 2)
            y = y + 14
        end
        draw_text("CLICK ITEM OR [V] TO LOCK", dx0 + 6, dy0 + dh - 12, 1, cfg.COL_SLATE_3, 2)
    end

    if state.drawer_right then
        local dw = min(192, floor(cw * 0.34))
        local dh = min(view_h - 56, 178)
        local dx0, dy0 = cx + cw - dw - 10, cy + 52
        if vdp.fill_rect_dither then
            vdp.fill_rect_dither(dx0, dy0, dw, dh, cfg.COL_BLACK, 12, 2)
        else
            fill(dx0, dy0, dw, dh, cfg.COL_BLACK, 2)
        end
        draw_rect(dx0, dy0, dw, dh, cfg.COL_GOLD, 2)
        draw_text("[2] SHIP & SYSTEMS", dx0 + 6, dy0 + 5, 1, cfg.COL_GOLD, 2)
        fill(dx0 + 4, dy0 + 15, dw - 8, 1, cfg.COL_SLATE_2, 2)

        local ship = cfg.get_ship(state.ship_id)
        draw_text(ship.name .. " (" .. ship.role:sub(1, 10) .. ")", dx0 + 6, dy0 + 20, 1, cfg.COL_WHITE, 2)
        draw_text(string.format("HULL:%3d%%  SHLD:%3d%%", floor(state.hull or 100), floor(state.shield or 100)), dx0 + 6, dy0 + 34, 1, cfg.COL_CYAN, 2)
        draw_text(string.format("CARGO: 0 / %d TONS", ship.cargo_cap), dx0 + 6, dy0 + 48, 1, cfg.COL_SILVER, 2)
        draw_text(string.format("CR: %d   FUEL: %.1fLY", state.credits or 0, state.fuel or 0), dx0 + 6, dy0 + 62, 1, cfg.COL_GOLD, 2)

        fill(dx0 + 4, dy0 + 76, dw - 8, 1, cfg.COL_SLATE_2, 2)
        draw_text("[Z] FA      : " .. ((state.flight_assist ~= false) and "ON" or "OFF"), dx0 + 6, dy0 + 82, 1, cfg.COL_VERDANT_3, 2)
        draw_text("[O] ORBITS  : " .. (state.orbital_lines and "ON" or "OFF"), dx0 + 6, dy0 + 96, 1, cfg.COL_CYAN, 2)
        draw_text("[U] C.ASSIST: " .. (state.cruise_assist and "ON" or "OFF"), dx0 + 6, dy0 + 110, 1, cfg.COL_CYAN, 2)
        draw_text("[M] M.FLIGHT: " .. (state.mouse_flight and "ON" or "OFF"), dx0 + 6, dy0 + 124, 1, cfg.COL_CYAN, 2)
        draw_text("SOI: " .. (state.soi_name or "DEEP SPACE"):sub(1, 16), dx0 + 6, dy0 + 144, 1, cfg.COL_SLATE_3, 2)
    end
end

return M
