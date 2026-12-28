-- =============================================================================
-- Astra 2.5D Cockpit Gauges: 3D Navball, 3D Holo-Scanner & Target Wireframe
-- =============================================================================
local load_mod = _G._astra_load_mod or require
local pal      = load_mod("data/palette.dat")
local ships    = load_mod("data/ships.dat")
local math3d   = load_mod("core/math3d")
local galaxy   = load_mod("core/galaxy")
local meshes   = load_mod("assets/meshes")
local draw2d   = load_mod("render/draw2d")

local M = {}

local floor, abs, min, max = math.floor, math.abs, math.min, math.max
local sqrt, cos, sin, log = math.sqrt, math.cos, math.sin, math.log

local holo_vx, holo_vy, holo_vz = {}, {}, {}

local function draw_target_holo(state, cx0, cy0, w, h, trim_col)
    local nav_tgt = state.nav_list and state.nav_list[state.nav_idx]
    local vdp = _G.vdp
    vdp.fill_rect(cx0, cy0, w, h, pal.COL_BLACK, 2)
    vdp.draw_rect(cx0, cy0, w, h, pal.shadow_col(trim_col), 2)
    if not nav_tgt then
        vdp.draw_text("NO TGT", cx0 + 4, cy0 + floor(h * 0.5) - 4, 1, pal.COL_SLATE_3, 2)
        return
    end

    local mesh, col = meshes.STATION_LOW, pal.COL_CYAN
    if nav_tgt.kind == "outpost" or nav_tgt.kind == "surface_port" then mesh, col = meshes.OUTPOST, pal.COL_GOLD
    elseif nav_tgt.kind == "planet" or nav_tgt.kind == "moon" then mesh, col = meshes.STATION_LOW, nav_tgt.edge or pal.COL_AZURE_2
    elseif nav_tgt.kind == "star" then mesh, col = meshes.ROCK, nav_tgt.col or pal.COL_GOLD
    elseif nav_tgt.kind == "belt" or nav_tgt.kind == "ring" then mesh, col = meshes.ROCK, pal.COL_AMBER_2 end

    local verts, faces = mesh.v, mesh.f
    local sc = (nav_tgt.kind == "belt" or nav_tgt.kind == "star" or nav_tgt.kind == "ring") and 3.8 or 1.35
    local a = (state.time or 0) * 0.75
    local ca, sa, ct, st = cos(a), sin(a), cos(0.42), sin(0.42)

    for i = 1, #verts do
        local p = verts[i]
        local x, y, z = p[1] * sc, p[2] * sc, p[3] * sc
        local x1, z1 = x * ca + z * sa, -x * sa + z * ca
        holo_vx[i], holo_vy[i], holo_vz[i] = x1, y * ct - z1 * st, y * st + z1 * ct + 32.0
    end

    local hcx, hcy = cx0 + floor(w * 0.5), cy0 + floor(h * 0.5)
    local hfoc = min(w, h) * 1.15
    local min_x, min_y, max_x, max_y = cx0 + 1, cy0 + 1, cx0 + w - 2, cy0 + h - 2
    local draw_seg = draw2d.draw_line_p2
    local step = (#faces > 30) and 2 or 1

    for i = 1, #faces, step do
        local fc = faces[i]
        local i1, i2, i3 = fc[1], fc[2], fc[3]
        local sx1, sy1 = hcx + (holo_vx[i1] / holo_vz[i1]) * hfoc, hcy - (holo_vy[i1] / holo_vz[i1]) * hfoc
        local sx2, sy2 = hcx + (holo_vx[i2] / holo_vz[i2]) * hfoc, hcy - (holo_vy[i2] / holo_vz[i2]) * hfoc
        local sx3, sy3 = hcx + (holo_vx[i3] / holo_vz[i3]) * hfoc, hcy - (holo_vy[i3] / holo_vz[i3]) * hfoc
        draw_seg(sx1, sy1, sx2, sy2, col, min_x, min_y, max_x, max_y)
        draw_seg(sx2, sy2, sx3, sy3, col, min_x, min_y, max_x, max_y)
    end
end

local function make_trig_lut(segs)
    local c, s = {}, {}
    local step = 6.2831853 / segs
    for i = 0, segs do
        local a = (i == segs) and 0 or (i * step)
        c[i + 1], s[i + 1] = cos(a), sin(a)
    end
    return c, s
end

local COS_16, SIN_16 = make_trig_lut(16)
local COS_20, SIN_20 = make_trig_lut(20)
local COS_24, SIN_24 = make_trig_lut(24)

local function draw_circle_ring(cx, cy, r, col, c_lut, s_lut, segs, x0, y0, x1, y1)
    local px, py
    local draw_seg = draw2d.draw_line_p2
    for s = 1, segs + 1 do
        local nx, ny = cx + c_lut[s] * r, cy + s_lut[s] * r
        if s > 1 then
            draw_seg(px, py, nx, ny, col, x0, y0, x1, y1)
        end
        px, py = nx, ny
    end
end

local function draw_great_circle(state, ncx, ncy, r1, axis_mode, col, c_lut, s_lut, segs, x0, y0, x1, y1)
    local px, py, pz
    local draw_seg = draw2d.draw_line_p2
    local d2c = math3d.dir_to_cam
    for s = 1, segs + 1 do
        local ca, sa = c_lut[s], s_lut[s]
        local wx, wy, wz
        if axis_mode == 1 then wx, wy, wz = ca, 0, sa
        elseif axis_mode == 2 then wx, wy, wz = 0, sa, ca
        else wx, wy, wz = ca, sa, 0 end
        local cx_s, cy_s, cz_s = d2c(state, wx, wy, wz)
        local sx, sy = ncx + cx_s * r1, ncy + cy_s * r1
        if s > 1 and (pz >= -0.05 or cz_s >= -0.05) then
            draw_seg(px, py, sx, sy, col, x0, y0, x1, y1)
        end
        px, py, pz = sx, sy, cz_s
    end
end

local function draw_navball_3d(state, nav_x, mfd_y, mfd_h)
    local vdp = _G.vdp
    local fill, draw_rect, draw_text = vdp.fill_rect, vdp.draw_rect, vdp.draw_text
    local r = min(21, floor((mfd_h - 14) * 0.5))
    local ncx, ncy = nav_x + 25, mfd_y + 2 + r
    local x0, y0, x1, y1 = ncx - r - 2, ncy - r - 2, ncx + r + 2, ncy + r + 2

    -- Sphere disc backdrop (inscribed square + top/bottom/side caps: ~18 fills instead of 43)
    local box_h = floor(r * 0.7071)
    fill(ncx - box_h, ncy - box_h, box_h * 2 + 1, box_h * 2 + 1, pal.COL_BLACK, 2)
    local r2 = r * r
    for dy = box_h + 1, r do
        local hw = floor(sqrt(max(0, r2 - dy * dy)) + 0.5)
        fill(ncx - hw, ncy - dy, hw * 2 + 1, 1, pal.COL_BLACK, 2)
        fill(ncx - hw, ncy + dy, hw * 2 + 1, 1, pal.COL_BLACK, 2)
    end
    for dx = box_h + 1, r do
        local hh = floor(sqrt(max(0, r2 - dx * dx)) + 0.5)
        fill(ncx - dx, ncy - hh, 1, hh * 2 + 1, pal.COL_BLACK, 2)
        fill(ncx + dx, ncy - hh, 1, hh * 2 + 1, pal.COL_BLACK, 2)
    end
    draw_circle_ring(ncx, ncy, r, pal.COL_SLATE_3, COS_20, SIN_20, 20, x0, y0, x1, y1)

    -- 3D Great-Circle Rings rotated into ship camera frame
    local r1 = r - 1
    draw_great_circle(state, ncx, ncy, r1, 3, pal.COL_AZURE_1, COS_16, SIN_16, 16, x0, y0, x1, y1)
    draw_great_circle(state, ncx, ncy, r1, 2, pal.COL_SLATE_2, COS_16, SIN_16, 16, x0, y0, x1, y1)
    draw_great_circle(state, ncx, ncy, r1, 1, pal.COL_AMBER_2, COS_20, SIN_20, 20, x0, y0, x1, y1)

    -- Prograde velocity vector on 3D sphere
    if (state.cur_speed or 0) > 1.0 then
        local vnx, vny, vnz = math3d.v_norm(state.vel_x or 0, state.vel_y or 0, state.vel_z or 1)
        local vcx, vcy, vcz = math3d.dir_to_cam(state, vnx, vny, vnz)
        local vpx, vpy = floor(ncx + vcx * (r - 3) + 0.5), floor(ncy + vcy * (r - 3) + 0.5)
        if vcz >= 0 then
            fill(vpx - 2, vpy, 5, 1, pal.COL_VERDANT_3, 2)
            fill(vpx, vpy - 2, 1, 5, pal.COL_VERDANT_3, 2)
        end
    end

    -- Locked Nav Target on 3D sphere
    local nav_tgt = state.nav_list and state.nav_list[state.nav_idx]
    if nav_tgt then
        local tx, ty, tz = math3d.world_to_cam(state, nav_tgt.x, nav_tgt.y, nav_tgt.z)
        local td = sqrt(tx * tx + ty * ty + tz * tz)
        if td > 0.1 then
            local nx, ny, nz = tx / td, ty / td, tz / td
            local px, py = floor(ncx + nx * (r - 3) + 0.5), floor(ncy + ny * (r - 3) + 0.5)
            if nz >= 0 then
                fill(px - 2, py - 2, 5, 5, pal.COL_CYAN, 2)
                fill(px, py, 1, 1, pal.COL_WHITE, 2)
            else
                draw_rect(px - 2, py - 2, 5, 5, pal.COL_GOLD, 2)
            end
        end
    end

    -- Fixed Ship Boresight Chevron
    fill(ncx - 4, ncy, 3, 1, pal.COL_WHITE, 2)
    fill(ncx + 2, ncy, 3, 1, pal.COL_WHITE, 2)
    fill(ncx, ncy + 1, 1, 2, pal.COL_WHITE, 2)
    draw_text("NAVBAL", nav_x + 2, mfd_y + mfd_h - 10, 1, pal.COL_SLATE_3, 2)
end

local LOG_DENOM = log(1.0 + 3500000.0 / 240.0)

local function draw_ellipse_lut(rcx, rcy, rad_x, rad_y, col, c_lut, s_lut, segs, min_x, min_y, max_x, max_y)
    local px, py
    local draw_seg = draw2d.draw_line_p2
    for s = 1, segs + 1 do
        local nx, ny = rcx + c_lut[s] * rad_x, rcy + s_lut[s] * rad_y
        if s > 1 then draw_seg(px, py, nx, ny, col, min_x, min_y, max_x, max_y) end
        px, py = nx, ny
    end
end

local function plot_scanner_3d(state, wx, wy, wz, col, sz, is_sys, is_tgt, rcx, rcy, erx, ery, min_x, min_y, max_x, max_y, fill, draw_rect)
    local cx_o, cy_o, cz_o = math3d.world_to_cam(state, wx, wy, wz)
    local rh_d = sqrt(cx_o * cx_o + cz_o * cz_o)
    local frac = is_sys and min(0.96, log(1.0 + rh_d / 240.0) / LOG_DENOM) or min(0.92, rh_d / 450.0)
    local nx = (rh_d > 1e-4) and (cx_o / rh_d) or 0
    local nz = (rh_d > 1e-4) and (cz_o / rh_d) or 0
    local bx = max(min_x + 2, min(max_x - 2, floor(rcx + nx * frac * erx + 0.5)))
    local bz = floor(rcy - nz * frac * ery + 0.5)
    local elev = max(-10, min(10, floor((-cy_o / max(80.0, rh_d * 0.35)) * 10.0 + 0.5)))
    local by = max(min_y + 2, min(max_y - 2, bz + elev))

    if by < bz then
        fill(bx, by, 1, bz - by, pal.shadow_col(col), 2)
    elseif by > bz then
        fill(bx, bz, 1, by - bz, pal.shadow_col(col), 2)
    end
    local hs = floor(sz * 0.5)
    fill(bx - hs, by - hs, sz, sz, col, 2)
    if is_tgt then
        draw_rect(bx - hs - 2, by - hs - 2, sz + 4, sz + 4, pal.COL_GOLD, 2)
    end
end

local function draw_scanner_3d(state, rx0, ry0, rw, rh)
    local vdp = _G.vdp
    local fill, draw_rect, draw_text = vdp.fill_rect, vdp.draw_rect, vdp.draw_text
    local rcx, rcy = rx0 + floor(rw * 0.5), ry0 + floor(rh * 0.5) + 2
    local min_x, min_y, max_x, max_y = rx0 + 2, ry0 + 2, rx0 + rw - 3, ry0 + rh - 3

    fill(rx0, ry0, rw, rh, pal.COL_BLACK, 2)
    draw_rect(rx0, ry0, rw, rh, pal.COL_AZURE_2, 2)

    -- Tilted 3D Perspective Radar Disc (Outer + Inner Ellipses)
    local erx, ery = floor(rw * 0.44), floor(rh * 0.34)
    draw_ellipse_lut(rcx, rcy, erx, ery, pal.shadow_col(pal.COL_AZURE_2), COS_24, SIN_24, 24, min_x, min_y, max_x, max_y)
    draw_ellipse_lut(rcx, rcy, floor(erx * 0.48), floor(ery * 0.48), pal.COL_SLATE_1, COS_16, SIN_16, 16, min_x, min_y, max_x, max_y)
    fill(rcx - erx, rcy, erx * 2, 1, pal.COL_SLATE_1, 2)
    fill(rcx, rcy - ery, 1, ery * 2, pal.COL_SLATE_1, 2)

    -- Forward FOV Cone on 3D Disc
    draw2d.draw_line_p2(rcx, rcy, rcx - floor(erx * 0.58), rcy - floor(ery * 0.82), pal.COL_AZURE_1, min_x, min_y, max_x, max_y)
    draw2d.draw_line_p2(rcx, rcy, rcx + floor(erx * 0.58), rcy - floor(ery * 0.82), pal.COL_AZURE_1, min_x, min_y, max_x, max_y)

    -- Center Ship Marker
    fill(rcx - 1, rcy - 1, 3, 3, pal.COL_WHITE, 2)

    local nav_tgt = state.nav_list and state.nav_list[state.nav_idx]
    if state.star then
        plot_scanner_3d(state, state.star.x, state.star.y, state.star.z, state.star.col or pal.COL_GOLD, 4, true, nav_tgt == state.star, rcx, rcy, erx, ery, min_x, min_y, max_x, max_y, fill, draw_rect)
    end
    for _, pl in ipairs(state.planets or {}) do
        plot_scanner_3d(state, pl.x, pl.y, pl.z, pl.edge or pl.col or pal.COL_AZURE_2, 3, true, nav_tgt == pl, rcx, rcy, erx, ery, min_x, min_y, max_x, max_y, fill, draw_rect)
    end
    for _, st in ipairs(state.stations or {}) do
        plot_scanner_3d(state, st.x, st.y, st.z, pal.COL_CYAN, 3, true, nav_tgt == st, rcx, rcy, erx, ery, min_x, min_y, max_x, max_y, fill, draw_rect)
    end
    for _, a in ipairs(state.belt_rocks or {}) do
        local ax, _, az = math3d.world_to_cam(state, a.x, a.y, a.z)
        if abs(ax) < 420 and abs(az) < 420 then
            plot_scanner_3d(state, a.x, a.y, a.z, pal.COL_AMBER_2, 2, false, false, rcx, rcy, erx, ery, min_x, min_y, max_x, max_y, fill, draw_rect)
        end
    end
    for _, e in ipairs(state.enemies or {}) do
        plot_scanner_3d(state, e.x, e.y, e.z, pal.COL_CRIMSON_3, 3, false, false, rcx, rcy, erx, ery, min_x, min_y, max_x, max_y, fill, draw_rect)
    end

    draw_text("3D SCAN", rx0 + 4, ry0 + 3, 1, pal.COL_AZURE_2, 2)
    if nav_tgt then
        draw_text(nav_tgt.name:sub(1, 10):upper(), rx0 + rw - 64, ry0 + 3, 1, pal.COL_GOLD, 2)
    end
end

function M.draw_gauges(state, cx, cy, cw, ch, dy, dash_h, cx_off, cy_off)
    local vdp = _G.vdp
    local fill, draw_rect, draw_text = vdp.fill_rect, vdp.draw_rect, vdp.draw_text
    local ship = ships.get_ship(state.ship_id)
    local trim = ship.trim or pal.COL_CYAN
    local accent = ship.accent or pal.COL_GOLD
    local mx = cx + floor(cw * 0.5)

    -- Left MFD
    local mfd_w = min(132, floor(cw * 0.24))
    local mfd_x = cx + 8 + floor(cx_off * 0.4)
    local mfd_y = dy + 5 + floor(cy_off * 0.4)
    local mfd_h = dash_h - 10
    fill(mfd_x, mfd_y, mfd_w, mfd_h, pal.COL_BLACK, 2)
    draw_rect(mfd_x, mfd_y, mfd_w, mfd_h, trim, 2)

    local sh = max(0, min(100, floor(state.shield or 100)))
    local hu = max(0, min(100, floor(state.hull or 100)))
    local ht = max(0, min(120, floor(state.heat or 0)))
    local en = max(0, min(100, floor(state.energy or 100)))
    local bw = max(12, mfd_w - 58)

    local sh_col = (sh > 30) and pal.COL_CYAN or pal.COL_CRIMSON_3
    draw_text(string.format("SH %3d", sh), mfd_x + 4, mfd_y + 4, 1, sh_col, 2)
    fill(mfd_x + 54, mfd_y + 5, bw, 5, pal.COL_SLATE_0, 2)
    fill(mfd_x + 54, mfd_y + 5, floor(bw * (sh / 100)), 5, sh_col, 2)

    local hu_col = (hu > 35) and pal.COL_VERDANT_3 or pal.COL_CRIMSON_3
    draw_text(string.format("HU %3d", hu), mfd_x + 4, mfd_y + 15, 1, hu_col, 2)
    fill(mfd_x + 54, mfd_y + 16, bw, 5, pal.COL_SLATE_0, 2)
    fill(mfd_x + 54, mfd_y + 16, floor(bw * (hu / 100)), 5, hu_col, 2)

    local ht_col = (ht >= 85) and pal.COL_CRIMSON_3 or ((ht >= 60) and pal.COL_GOLD or pal.COL_AZURE_2)
    draw_text(string.format("HT %3d", ht), mfd_x + 4, mfd_y + 26, 1, ht_col, 2)
    fill(mfd_x + 54, mfd_y + 27, bw, 5, pal.COL_SLATE_0, 2)
    fill(mfd_x + 54, mfd_y + 27, floor(bw * min(1.0, ht / 100)), 5, ht_col, 2)

    draw_text(string.format("WP %3d", en), mfd_x + 4, mfd_y + 37, 1, pal.COL_GOLD, 2)
    fill(mfd_x + 54, mfd_y + 38, bw, 5, pal.COL_SLATE_0, 2)
    fill(mfd_x + 54, mfd_y + 38, floor(bw * (en / 100)), 5, pal.COL_GOLD, 2)

    local lx, ly = mfd_x + 4, mfd_y + mfd_h - 12
    local fa_on = (state.flight_assist ~= false)
    fill(lx,      ly, 18, 9, fa_on and pal.COL_VERDANT_2 or pal.COL_GOLD, 2)
    draw_text("FA", lx + 3, ly + 1, 1, pal.COL_BLACK, 2)
    fill(lx + 21, ly, 18, 9, state.supercruise and pal.COL_CYAN or pal.COL_SLATE_0, 2)
    draw_text("SC", lx + 24, ly + 1, 1, state.supercruise and pal.COL_BLACK or pal.COL_SLATE_3, 2)
    fill(lx + 42, ly, 22, 9, state.cruise_assist and pal.COL_CYAN or pal.COL_SLATE_0, 2)
    draw_text("AST", lx + 44, ly + 1, 1, state.cruise_assist and pal.COL_BLACK or pal.COL_SLATE_3, 2)
    fill(lx + 67, ly, 22, 9, (ht >= 75) and pal.COL_CRIMSON_3 or pal.COL_SLATE_0, 2)
    draw_text("HOT", lx + 69, ly + 1, 1, (ht >= 75) and pal.COL_WHITE or pal.COL_SLATE_3, 2)

    -- 3D Navball + Throttle Tape (no G-force)
    local nav_x, nav_w = mfd_x + mfd_w + 6, 50
    if mx - 82 > nav_x + nav_w then
        draw_navball_3d(state, nav_x, mfd_y, mfd_h)

        local tx0, tape_h = nav_x + nav_w + 6, mfd_h - 14
        fill(tx0, mfd_y + 2, 10, tape_h, pal.COL_BLACK, 2)
        draw_rect(tx0, mfd_y + 2, 10, tape_h, pal.COL_SLATE_3, 2)
        fill(tx0 + 1, mfd_y + 2 + floor(tape_h * 0.25), 2, floor(tape_h * 0.35), pal.COL_AZURE_2, 2)
        local spd_frac = state.supercruise and min(1.0, (state.cur_speed or 0) / 12000.0) or min(1.0, (state.cur_speed or 0) / (ship.max_speed or 60.0))
        local fill_h = floor((tape_h - 2) * spd_frac)
        fill(tx0 + 3, mfd_y + tape_h + 1 - fill_h, 5, fill_h, state.supercruise and pal.COL_CYAN or pal.COL_VERDANT_3, 2)
        local thr_val = state.supercruise and (state.sc_throttle or 0.85) or max(0, state.throttle or 0)
        fill(tx0 - 1, mfd_y + tape_h - floor((tape_h - 3) * thr_val), 12, 2, pal.COL_WHITE, 2)
        draw_text(string.format("%3d%%", floor(thr_val * 100 + 0.5)), tx0 - 4, mfd_y + mfd_h - 10, 1, accent, 2)
    end

    -- Center 3D Representative Holo-Scanner
    local rw, rh = min(148, floor(cw * 0.26)), mfd_h
    local rx0, ry0 = mx - floor(rw * 0.5), mfd_y
    draw_scanner_3d(state, rx0, ry0, rw, rh)

    -- Right MFD
    local rmfd_x = cx + cw - mfd_w - 8 + floor(cx_off * 0.4)
    fill(rmfd_x, mfd_y, mfd_w, mfd_h, pal.COL_BLACK, 2)
    draw_rect(rmfd_x, mfd_y, mfd_w, mfd_h, accent, 2)

    local holo_w = 46
    draw_target_holo(state, rmfd_x + 4, mfd_y + 4, holo_w, mfd_h - 16, trim)

    local info_x = rmfd_x + holo_w + 8
    local spd_txt = (state.supercruise and "SC " or "") .. draw2d.fmt_spd(state.cur_speed or 0)
    draw_text(spd_txt, info_x, mfd_y + 5, 1, state.supercruise and pal.COL_CYAN or pal.COL_VERDANT_3, 2)
    draw_text(string.format("CR:%d", state.credits or 0), info_x, mfd_y + 16, 1, pal.COL_GOLD, 2)
    local sys_name = (state.galaxy and state.galaxy[state.sys_id] and state.galaxy[state.sys_id].name or "SOL"):sub(1, 9)
    draw_text("SYS:" .. sys_name, info_x, mfd_y + 27, 1, pal.COL_WHITE, 2)

    local fuel, max_f = state.fuel or 0, max(1.0, state.max_fuel or 14.0)
    local f_bar_w = mfd_w - holo_w - 14
    local f_fill = floor(f_bar_w * min(1.0, fuel / max_f))
    draw_text(string.format("FL:%.1fLY", fuel), info_x, mfd_y + 39, 1, pal.COL_GOLD, 2)
    fill(info_x, mfd_y + 49, f_bar_w, 5, pal.COL_SLATE_0, 2)
    fill(info_x, mfd_y + 49, f_fill, 5, pal.COL_GOLD, 2)
    if state.galaxy and state.sys_id and state.target_sys_id and state.target_sys_id ~= state.sys_id then
        local csys, dsys = state.galaxy[state.sys_id], state.galaxy[state.target_sys_id]
        if csys and dsys then
            local cost = galaxy.dist_ly(csys, dsys)
            if cost <= fuel then
                local cost_w = min(f_fill, floor(f_bar_w * (cost / max_f)))
                fill(info_x + f_fill - cost_w, mfd_y + 49, cost_w, 5, pal.COL_CYAN, 2)
            else
                fill(info_x, mfd_y + 49, f_fill, 5, pal.COL_CRIMSON_3, 2)
            end
        end
    end
    draw_text("[1]NAV [2]SHIP", rmfd_x + 4, mfd_y + mfd_h - 10, 1, pal.COL_SLATE_3, 2)
end

return M
