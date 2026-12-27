-- =============================================================================
-- Astra 2.5D Cockpit Gauges, 3D Scanner, Navball & Target Wireframe Hologram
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
local sqrt, cos, sin = math.sqrt, math.cos, math.sin

local holo_vx, holo_vy, holo_vz = {}, {}, {}

local function draw_target_holo(state, cx0, cy0, w, h, trim_col)
    local nav_tgt = state.nav_list and state.nav_list[state.nav_idx]
    local vdp = _G.vdp
    vdp.fill_rect(cx0, cy0, w, h, pal.COL_BLACK, 2)
    vdp.draw_rect(cx0, cy0, w, h, pal.shadow_col(trim_col), 2)
    if not nav_tgt then
        vdp.draw_text("NO TARGET", cx0 + 8, cy0 + floor(h * 0.5) - 4, 1, pal.COL_SLATE_3, 2)
        return
    end

    local mesh, col = meshes.STATION_LOW, pal.COL_CYAN
    if nav_tgt.kind == "outpost" then mesh, col = meshes.OUTPOST, pal.COL_GOLD
    elseif nav_tgt.kind == "planet" then mesh, col = meshes.STATION_LOW, nav_tgt.edge or pal.COL_AZURE_2
    elseif nav_tgt.kind == "star" then mesh, col = meshes.ROCK, nav_tgt.col or pal.COL_GOLD
    elseif nav_tgt.kind == "belt" then mesh, col = meshes.ROCK, pal.COL_AMBER_2 end

    local verts, faces = mesh.v, mesh.f
    local sc = (nav_tgt.kind == "belt" or nav_tgt.kind == "star") and 3.8 or 1.35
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

    -- Navball + Throttle Tape
    local nav_x, nav_w = mfd_x + mfd_w + 6, 50
    if mx - 82 > nav_x + nav_w then
        local ncx, ncy = nav_x + 25, mfd_y + 24
        draw_rect(nav_x + 3, mfd_y + 2, 44, 44, pal.COL_SLATE_2, 2)
        fill(nav_x + 5, ncy, 40, 1, pal.COL_SLATE_2, 2)
        fill(ncx, mfd_y + 4, 1, 40, pal.COL_SLATE_2, 2)
        local nav_tgt = state.nav_list and state.nav_list[state.nav_idx]
        if nav_tgt then
            local tx, ty, tz = math3d.world_to_cam(state, nav_tgt.x, nav_tgt.y, nav_tgt.z)
            local td = sqrt(tx * tx + ty * ty + tz * tz)
            if td > 0.1 then
                local px, py = ncx + floor((tx / td) * 17 + 0.5), ncy + floor((ty / td) * 17 + 0.5)
                if tz >= 0 then fill(px - 2, py - 2, 5, 5, pal.COL_CYAN, 2)
                else draw_rect(px - 2, py - 2, 5, 5, pal.COL_GOLD, 2) end
            end
        end
        draw_text("NAVBAL", nav_x + 5, mfd_y + 49, 1, pal.COL_SLATE_3, 2)

        local tx0, tape_h = nav_x + nav_w + 4, mfd_h - 14
        fill(tx0, mfd_y + 2, 10, tape_h, pal.COL_BLACK, 2)
        draw_rect(tx0, mfd_y + 2, 10, tape_h, pal.COL_SLATE_3, 2)
        fill(tx0 + 1, mfd_y + 2 + floor(tape_h * 0.25), 2, floor(tape_h * 0.35), pal.COL_AZURE_2, 2)
        local spd_frac = state.supercruise and min(1.0, (state.cur_speed or 0) / 12000.0) or min(1.0, (state.cur_speed or 0) / (ship.max_speed or 60.0))
        local fill_h = floor((tape_h - 2) * spd_frac)
        fill(tx0 + 3, mfd_y + tape_h + 1 - fill_h, 5, fill_h, state.supercruise and pal.COL_CYAN or pal.COL_VERDANT_3, 2)
        local thr_val = state.supercruise and (state.sc_throttle or 0.85) or max(0, state.throttle or 0)
        fill(tx0 - 1, mfd_y + tape_h - floor((tape_h - 3) * thr_val), 12, 2, pal.COL_WHITE, 2)
        draw_text(string.format("%+.1fG", (state.accel_rate or 0) / 9.8), tx0 - 2, mfd_y + mfd_h - 10, 1, accent, 2)
    end

    -- Center 3D Scanner
    local rw, rh = min(148, floor(cw * 0.26)), mfd_h
    local rx0, ry0 = mx - floor(rw * 0.5), mfd_y
    local rcx, rcy = mx, ry0 + floor(rh * 0.5)
    fill(rx0, ry0, rw, rh, pal.COL_BLACK, 2)
    draw_rect(rx0, ry0, rw, rh, pal.COL_AZURE_2, 2)
    fill(rx0 + 2, rcy, rw - 4, 1, pal.COL_SLATE_2, 2)
    fill(rcx, ry0 + 2, 1, rh - 4, pal.COL_SLATE_2, 2)
    draw2d.draw_line_p2(rcx, rcy, rcx - floor(rw * 0.32), ry0 + 3, pal.shadow_col(pal.COL_AZURE_2), rx0 + 1, ry0 + 1, rx0 + rw - 2, ry0 + rh - 2)
    draw2d.draw_line_p2(rcx, rcy, rcx + floor(rw * 0.32), ry0 + 3, pal.shadow_col(pal.COL_AZURE_2), rx0 + 1, ry0 + 1, rx0 + rw - 2, ry0 + rh - 2)

    local scale_r = (rw * 0.45) / 260.0
    for _, st in ipairs(state.stations or {}) do
        local sx_c, _, sz_c = math3d.world_to_cam(state, st.x, st.y, st.z)
        local bx = max(rx0 + 3, min(rx0 + rw - 4, rcx + floor(sx_c * scale_r)))
        local bz = max(ry0 + 3, min(ry0 + rh - 4, rcy - floor(sz_c * scale_r * 0.45)))
        fill(bx - 2, bz - 2, 4, 4, pal.COL_CYAN, 2)
    end
    for _, a in ipairs(state.asteroids or {}) do
        local ax, _, az = math3d.world_to_cam(state, a.x, a.y, a.z)
        if abs(ax) < 260 and abs(az) < 260 then
            fill(max(rx0 + 2, min(rx0 + rw - 3, rcx + floor(ax * scale_r))), max(ry0 + 2, min(ry0 + rh - 3, rcy - floor(az * scale_r * 0.45))), 2, 2, pal.COL_AMBER_2, 2)
        end
    end
    for _, e in ipairs(state.enemies or {}) do
        local ex, ey, ez = math3d.world_to_cam(state, e.x, e.y, e.z)
        local px = max(rx0 + 3, min(rx0 + rw - 4, rcx + floor(ex * scale_r)))
        local pz = max(ry0 + 3, min(ry0 + rh - 4, rcy - floor(ez * scale_r * 0.45)))
        local py = max(ry0 + 2, min(ry0 + rh - 3, pz - max(-8, min(8, floor(-ey * 0.25)))))
        if py < pz then fill(px, py, 1, pz - py, pal.COL_CRIMSON_2, 2)
        elseif py > pz then fill(px, pz, 1, py - pz, pal.COL_CRIMSON_2, 2) end
        fill(px - 1, py - 1, 3, 3, pal.COL_CRIMSON_3, 2)
    end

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
