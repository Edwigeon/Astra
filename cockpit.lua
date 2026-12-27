-- =============================================================================
-- Astra 2.5D Per-Ship Cockpits, Parallax Sway, Sun Shading & Accurate Gauges
-- =============================================================================
local load_mod = _G._astra_load_mod or require
local cfg      = load_mod("config")
local math3d   = load_mod("math3d")
local meshes   = load_mod("meshes")
local galaxy   = load_mod("galaxy")
local hud      = load_mod("hud")

local M = {}

local floor, abs, min, max = math.floor, math.abs, math.min, math.max
local sqrt, cos, sin = math.sqrt, math.cos, math.sin

local holo_vx, holo_vy, holo_vz = {}, {}, {}

-- Smoothly update 2.5D pilot head-lag parallax from angular & linear motion
function M.update_sway(state)
    local tgt_x = -((state.mouse_yaw or 0) + (state.k_yr > 0 and 0.6 or 0) - (state.k_yl > 0 and 0.6 or 0)) * 4.5
    local tgt_y = -((state.mouse_pitch or 0) + (state.k_pd > 0 and 0.5 or 0) - (state.k_pu > 0 and 0.5 or 0)) * 3.5
    local accel = max(-30, min(30, state.accel_rate or 0))
    tgt_y = tgt_y + accel * 0.08
    if (state.hurt_flash or 0) > 0 then
        tgt_x = tgt_x + (math.random() - 0.5) * 6.0
        tgt_y = tgt_y + (math.random() - 0.5) * 6.0
    end
    tgt_x = max(-7.0, min(7.0, tgt_x))
    tgt_y = max(-5.0, min(5.0, tgt_y))
    state.cockpit_sx = (state.cockpit_sx or 0) * 0.80 + tgt_x * 0.20
    state.cockpit_sy = (state.cockpit_sy or 0) * 0.80 + tgt_y * 0.20
    return state.cockpit_sx, state.cockpit_sy
end

-- Draw 1px Plane 2 rotating wireframe hologram of locked target
local function draw_target_holo(state, cx0, cy0, w, h, trim_col)
    local nav_tgt = state.nav_list and state.nav_list[state.nav_idx]
    local vdp = _G.vdp
    vdp.fill_rect(cx0, cy0, w, h, cfg.COL_BLACK, 2)
    vdp.draw_rect(cx0, cy0, w, h, cfg.shadow_col(trim_col), 2)
    if not nav_tgt then
        vdp.draw_text("NO TARGET", cx0 + 8, cy0 + floor(h * 0.5) - 4, 1, cfg.COL_SLATE_3, 2)
        return
    end

    local mesh = meshes.STATION_LOW
    local col = cfg.COL_CYAN
    if nav_tgt.kind == "outpost" then
        mesh = meshes.OUTPOST; col = cfg.COL_GOLD
    elseif nav_tgt.kind == "planet" then
        mesh = meshes.STATION_LOW; col = nav_tgt.edge or cfg.COL_AZURE_2
    elseif nav_tgt.kind == "star" then
        mesh = meshes.ROCK; col = nav_tgt.col or cfg.COL_GOLD
    elseif nav_tgt.kind == "belt" then
        mesh = meshes.ROCK; col = cfg.COL_AMBER_2
    end

    local verts = mesh.v
    local faces = mesh.f
    local sc = (nav_tgt.kind == "belt" or nav_tgt.kind == "star") and 3.8 or 1.35
    local a = (state.time or 0) * 0.75
    local ca, sa = cos(a), sin(a)
    local tilt = 0.42
    local ct, st = cos(tilt), sin(tilt)

    for i = 1, #verts do
        local p = verts[i]
        local x, y, z = p[1] * sc, p[2] * sc, p[3] * sc
        local x1 = x * ca + z * sa
        local z1 = -x * sa + z * ca
        local y2 = y * ct - z1 * st
        local z2 = y * st + z1 * ct
        holo_vx[i] = x1
        holo_vy[i] = y2
        holo_vz[i] = z2 + 32.0
    end

    local hcx = cx0 + floor(w * 0.5)
    local hcy = cy0 + floor(h * 0.5)
    local hfoc = min(w, h) * 1.15
    local min_x, min_y, max_x, max_y = cx0 + 1, cy0 + 1, cx0 + w - 2, cy0 + h - 2
    local draw_seg = hud.draw_line_p2
    local step = (#faces > 30) and 2 or 1

    for i = 1, #faces, step do
        local fc = faces[i]
        local i1, i2, i3 = fc[1], fc[2], fc[3]
        local sx1 = hcx + (holo_vx[i1] / holo_vz[i1]) * hfoc
        local sy1 = hcy - (holo_vy[i1] / holo_vz[i1]) * hfoc
        local sx2 = hcx + (holo_vx[i2] / holo_vz[i2]) * hfoc
        local sy2 = hcy - (holo_vy[i2] / holo_vz[i2]) * hfoc
        local sx3 = hcx + (holo_vx[i3] / holo_vz[i3]) * hfoc
        local sy3 = hcy - (holo_vy[i3] / holo_vz[i3]) * hfoc
        draw_seg(sx1, sy1, sx2, sy2, col, min_x, min_y, max_x, max_y)
        draw_seg(sx2, sy2, sx3, sy3, col, min_x, min_y, max_x, max_y)
    end
end

-- Draw 2.5D Per-Ship Canopy Frame (Foreground 1.0x parallax + Sun-Reactive S144 Shading)
local function draw_canopy_frame(state, cx, cy, cw, view_h, sx, sy, ship, col_l, col_r, col_top)
    local vdp = _G.vdp
    local fill = vdp.fill_rect
    local arch = ship.cockpit or "talon"
    local ox = floor(sx)
    local oy = floor(sy)

    -- Outer seal frame
    fill(cx, cy, cw, 6, cfg.COL_SLATE_1, 2)
    fill(cx, cy, 6, view_h, cfg.COL_SLATE_1, 2)
    fill(cx + cw - 6, cy, 6, view_h, cfg.COL_SLATE_1, 2)
    vdp.draw_rect(cx + 6, cy + 6, cw - 12, view_h - 6, cfg.COL_SLATE_3, 2)

    if arch == "talon" then
        -- Tight Fighter Canopy: sharply swept A-pillars + upper nose combiner
        for s = 0, 32, 2 do
            local lx = cx + 6 + s + ox
            local rx = cx + cw - 9 - s + ox
            local ty = cy + 6 + floor(s * 0.72) + oy
            local by = cy + view_h - 6 - floor(s * 0.58) + oy
            fill(lx, ty, 3, 2, col_l, 2)
            fill(rx, ty, 3, 2, col_r, 2)
            fill(lx, by, 4, 2, col_l, 2)
            fill(rx - 1, by, 4, 2, col_r, 2)
        end
        fill(cx + floor(cw * 0.5) - 48 + ox, cy + 6 + oy, 96, 3, col_top, 2)
    elseif arch == "aegis" then
        -- Wide Panoramic Bridge: twin vertical-angled A-pillars + wide overhead cross-spar
        fill(cx + 22 + ox, cy + 6 + oy, cw - 44, 3, col_top, 2)
        for s = 0, 26, 2 do
            fill(cx + 12 + floor(s * 0.55) + ox, cy + 6 + s + oy, 3, 2, col_l, 2)
            fill(cx + cw - 15 - floor(s * 0.55) + ox, cy + 6 + s + oy, 3, 2, col_r, 2)
            fill(cx + 6 + s + ox, cy + view_h - 6 - floor(s * 0.48) + oy, 3, 2, col_l, 2)
            fill(cx + cw - 9 - s + ox, cy + view_h - 6 - floor(s * 0.48) + oy, 3, 2, col_r, 2)
        end
    elseif arch == "atlas" then
        -- Heavy Armored Freighter: thick structural mullions + overhead annunciator rail
        fill(cx + 6, cy + 6, cw - 12, 5, col_top, 2)
        for s = 0, 28, 2 do
            fill(cx + 10 + floor(s * 0.4) + ox, cy + 10 + s * 2 + oy, 5, 3, col_l, 2)
            fill(cx + cw - 15 - floor(s * 0.4) + ox, cy + 10 + s * 2 + oy, 5, 3, col_r, 2)
        end
        fill(cx + floor(cw * 0.5) - 70 + ox, cy + 10 + oy, 140, 4, cfg.COL_SLATE_2, 2)
    else
        -- Valkyrie Viper: bubble canopy low-profile rails + twin vertical risers
        for s = 0, 22, 2 do
            fill(cx + 6 + s + ox, cy + view_h - 6 - floor(s * 0.65) + oy, 3, 2, col_l, 2)
            fill(cx + cw - 9 - s + ox, cy + view_h - 6 - floor(s * 0.65) + oy, 3, 2, col_r, 2)
        end
        fill(cx + 14 + ox, cy + 28 + oy, 3, view_h - 54, col_l, 2)
        fill(cx + cw - 17 + ox, cy + 28 + oy, 3, view_h - 54, col_r, 2)
    end

    if (state.laser_flash or 0) > 0 then
        fill(cx + 22, cy + view_h - 14, 14, 10, ship.trim or cfg.COL_CYAN, 2)
        fill(cx + cw - 36, cy + view_h - 14, 14, 10, ship.trim or cfg.COL_CYAN, 2)
    end
end

function M.draw_cockpit(state, cx, cy, cw, ch, sx, sy)
    local vdp = _G.vdp
    local fill = vdp.fill_rect
    local draw_rect = vdp.draw_rect
    local draw_text = vdp.draw_text
    local dash_h = max(64, min(84, floor(ch * 0.25)))
    local view_h = ch - dash_h
    local ship = cfg.get_ship(state.ship_id)
    local trim = ship.trim or cfg.COL_CYAN
    local accent = ship.accent or cfg.COL_GOLD

    -- Real-time star-vector S144 3-tier cockpit lighting
    local sdx, sdy, sdz = math3d.v_norm(-state.px, -state.py, -state.pz)
    local dot_r = sdx * state.rx + sdy * state.ry + sdz * state.rz
    local dot_u = sdx * state.ux + sdy * state.uy + sdz * state.uz
    local col_l = (dot_r < -0.25) and cfg.highlight_col(cfg.COL_SLATE_2) or ((dot_r > 0.25) and cfg.shadow_col(cfg.COL_SLATE_2) or cfg.COL_SLATE_2)
    local col_r = (dot_r > 0.25)  and cfg.highlight_col(cfg.COL_SLATE_2) or ((dot_r < -0.25) and cfg.shadow_col(cfg.COL_SLATE_2) or cfg.COL_SLATE_2)
    local col_top = (dot_u > 0.25) and cfg.highlight_col(cfg.COL_SLATE_2) or cfg.COL_SLATE_2

    -- Layer 1: Foreground 2.5D Canopy Struts (1.0x parallax)
    draw_canopy_frame(state, cx, cy, cw, view_h, sx, sy, ship, col_l, col_r, col_top)

    -- Layer 2: Midground Beveled Console Cowl (0.5x parallax)
    local cx_off = floor(sx * 0.5)
    local cy_off = floor(sy * 0.5)
    local dy = cy + view_h
    local mx = cx + floor(cw * 0.5)

    -- Glare-shield bevel
    fill(cx, dy - 3, cw, 3, cfg.shadow_col(trim), 2)
    fill(cx + 12 + cx_off, dy - 5 + cy_off, cw - 24, 3, col_top, 2)
    fill(cx, dy, cw, dash_h, cfg.COL_SLATE_1, 2)
    draw_rect(cx, dy, cw, dash_h, cfg.COL_SLATE_3, 2)

    -- =========================================================================
    -- LEFT MFD: Shield, Hull, Thermal (0-120%) & Weapon Capacitor
    -- =========================================================================
    local mfd_w = min(132, floor(cw * 0.24))
    local mfd_x = cx + 8 + floor(cx_off * 0.4)
    local mfd_y = dy + 5 + floor(cy_off * 0.4)
    local mfd_h = dash_h - 10
    fill(mfd_x, mfd_y, mfd_w, mfd_h, cfg.COL_BLACK, 2)
    draw_rect(mfd_x, mfd_y, mfd_w, mfd_h, trim, 2)

    local sh = max(0, min(100, floor(state.shield or 100)))
    local hu = max(0, min(100, floor(state.hull or 100)))
    local ht = max(0, min(120, floor(state.heat or 0)))
    local en = max(0, min(100, floor(state.energy or 100)))
    local bw = mfd_w - 46

    local sh_col = (sh > 30) and cfg.COL_CYAN or cfg.COL_CRIMSON_3
    draw_text(string.format("SH %3d", sh), mfd_x + 4, mfd_y + 4, 1, sh_col, 2)
    fill(mfd_x + 40, mfd_y + 5, bw, 5, cfg.COL_SLATE_0, 2)
    fill(mfd_x + 40, mfd_y + 5, floor(bw * (sh / 100)), 5, sh_col, 2)

    local hu_col = (hu > 35) and cfg.COL_VERDANT_3 or cfg.COL_CRIMSON_3
    draw_text(string.format("HU %3d", hu), mfd_x + 4, mfd_y + 15, 1, hu_col, 2)
    fill(mfd_x + 40, mfd_y + 16, bw, 5, cfg.COL_SLATE_0, 2)
    fill(mfd_x + 40, mfd_y + 16, floor(bw * (hu / 100)), 5, hu_col, 2)

    local ht_col = (ht >= 85) and cfg.COL_CRIMSON_3 or ((ht >= 60) and cfg.COL_GOLD or cfg.COL_AZURE_2)
    draw_text(string.format("HT %3d", ht), mfd_x + 4, mfd_y + 26, 1, ht_col, 2)
    fill(mfd_x + 40, mfd_y + 27, bw, 5, cfg.COL_SLATE_0, 2)
    fill(mfd_x + 40, mfd_y + 27, floor(bw * min(1.0, ht / 100)), 5, ht_col, 2)

    draw_text(string.format("WP %3d", en), mfd_x + 4, mfd_y + 37, 1, cfg.COL_GOLD, 2)
    fill(mfd_x + 40, mfd_y + 38, bw, 5, cfg.COL_SLATE_0, 2)
    fill(mfd_x + 40, mfd_y + 38, floor(bw * (en / 100)), 5, cfg.COL_GOLD, 2)

    -- Annunciator Lamp Strip at bottom of Left MFD
    local lx = mfd_x + 4
    local ly = mfd_y + mfd_h - 12
    local fa_on = (state.flight_assist ~= false)
    fill(lx,      ly, 18, 9, fa_on and cfg.COL_VERDANT_2 or cfg.COL_GOLD, 2)
    draw_text("FA", lx + 3, ly + 1, 1, cfg.COL_BLACK, 2)
    fill(lx + 21, ly, 18, 9, state.supercruise and cfg.COL_CYAN or cfg.COL_SLATE_0, 2)
    draw_text("SC", lx + 24, ly + 1, 1, state.supercruise and cfg.COL_BLACK or cfg.COL_SLATE_3, 2)
    fill(lx + 42, ly, 22, 9, state.cruise_assist and cfg.COL_CYAN or cfg.COL_SLATE_0, 2)
    draw_text("AST", lx + 44, ly + 1, 1, state.cruise_assist and cfg.COL_BLACK or cfg.COL_SLATE_3, 2)
    fill(lx + 67, ly, 22, 9, (ht >= 75) and cfg.COL_CRIMSON_3 or cfg.COL_SLATE_0, 2)
    draw_text("HOT", lx + 69, ly + 1, 1, (ht >= 75) and cfg.COL_WHITE or cfg.COL_SLATE_3, 2)

    -- =========================================================================
    -- THROTTLE / SPEED / G-METER TAPE + 3D NAVBALL COMPASS
    -- =========================================================================
    local nav_x = mfd_x + mfd_w + 6
    local nav_w = 50
    if mx - 82 > nav_x + nav_w then
        -- 3D Navball Compass (pointing toward Nav Target)
        local ncx = nav_x + 25
        local ncy = mfd_y + 24
        draw_rect(nav_x + 3, mfd_y + 2, 44, 44, cfg.COL_SLATE_2, 2)
        fill(nav_x + 5, ncy, 40, 1, cfg.COL_SLATE_2, 2)
        fill(ncx, mfd_y + 4, 1, 40, cfg.COL_SLATE_2, 2)
        local nav_tgt = state.nav_list and state.nav_list[state.nav_idx]
        if nav_tgt then
            local tx, ty, tz = math3d.world_to_cam(state, nav_tgt.x, nav_tgt.y, nav_tgt.z)
            local td = sqrt(tx * tx + ty * ty + tz * tz)
            if td > 0.1 then
                local px = ncx + floor((tx / td) * 17 + 0.5)
                local py = ncy + floor((ty / td) * 17 + 0.5)
                if tz >= 0 then
                    fill(px - 2, py - 2, 5, 5, cfg.COL_CYAN, 2)
                else
                    draw_rect(px - 2, py - 2, 5, 5, cfg.COL_GOLD, 2)
                end
            end
        end
        draw_text("NAVBAL", nav_x + 5, mfd_y + 49, 1, cfg.COL_SLATE_3, 2)

        -- Split Throttle / Velocity / G-Meter Column
        local tx0 = nav_x + nav_w + 4
        local tape_h = mfd_h - 14
        fill(tx0, mfd_y + 2, 10, tape_h, cfg.COL_BLACK, 2)
        draw_rect(tx0, mfd_y + 2, 10, tape_h, cfg.COL_SLATE_3, 2)
        -- Blue-zone optimal turn-rate band (40%..75%)
        local bz_y = mfd_y + 2 + floor(tape_h * 0.25)
        fill(tx0 + 1, bz_y, 2, floor(tape_h * 0.35), cfg.COL_AZURE_2, 2)
        -- Actual velocity fill
        local spd_frac = state.supercruise and min(1.0, (state.cur_speed or 0) / 12000.0) or min(1.0, (state.cur_speed or 0) / (ship.max_speed or 60.0))
        local fill_h = floor((tape_h - 2) * spd_frac)
        fill(tx0 + 3, mfd_y + tape_h + 1 - fill_h, 5, fill_h, state.supercruise and cfg.COL_CYAN or cfg.COL_VERDANT_3, 2)
        -- Set throttle notch
        local thr_val = state.supercruise and (state.sc_throttle or 0.85) or max(0, state.throttle or 0)
        local notch_y = mfd_y + tape_h - floor((tape_h - 3) * thr_val)
        fill(tx0 - 1, notch_y, 12, 2, cfg.COL_WHITE, 2)
        local g_val = (state.accel_rate or 0) / 9.8
        draw_text(string.format("%+.1fG", g_val), tx0 - 2, mfd_y + mfd_h - 10, 1, accent, 2)
    end

    -- =========================================================================
    -- CENTER PEDESTAL: 3D Perspective Scanner Dome
    -- =========================================================================
    local rw = min(148, floor(cw * 0.26))
    local rh = mfd_h
    local rx0 = mx - floor(rw * 0.5)
    local ry0 = mfd_y
    local rcx = mx
    local rcy = ry0 + floor(rh * 0.5)
    fill(rx0, ry0, rw, rh, cfg.COL_BLACK, 2)
    draw_rect(rx0, ry0, rw, rh, cfg.COL_AZURE_2, 2)
    fill(rx0 + 2, rcy, rw - 4, 1, cfg.COL_SLATE_2, 2)
    fill(rcx, ry0 + 2, 1, rh - 4, cfg.COL_SLATE_2, 2)
    -- Perspective FOV wedge lines
    hud.draw_line_p2(rcx, rcy, rcx - floor(rw * 0.32), ry0 + 3, cfg.shadow_col(cfg.COL_AZURE_2), rx0 + 1, ry0 + 1, rx0 + rw - 2, ry0 + rh - 2)
    hud.draw_line_p2(rcx, rcy, rcx + floor(rw * 0.32), ry0 + 3, cfg.shadow_col(cfg.COL_AZURE_2), rx0 + 1, ry0 + 1, rx0 + rw - 2, ry0 + rh - 2)

    local scale_r = (rw * 0.45) / 260.0
    for _, st in ipairs(state.stations or {}) do
        local sx_c, _, sz_c = math3d.world_to_cam(state, st.x, st.y, st.z)
        local bx = max(rx0 + 3, min(rx0 + rw - 4, rcx + floor(sx_c * scale_r)))
        local bz = max(ry0 + 3, min(ry0 + rh - 4, rcy - floor(sz_c * scale_r * 0.45)))
        fill(bx - 2, bz - 2, 4, 4, cfg.COL_CYAN, 2)
    end
    for _, a in ipairs(state.asteroids or {}) do
        local ax, _, az = math3d.world_to_cam(state, a.x, a.y, a.z)
        if abs(ax) < 260 and abs(az) < 260 then
            local apx = max(rx0 + 2, min(rx0 + rw - 3, rcx + floor(ax * scale_r)))
            local apz = max(ry0 + 2, min(ry0 + rh - 3, rcy - floor(az * scale_r * 0.45)))
            fill(apx, apz, 2, 2, cfg.COL_AMBER_2, 2)
        end
    end
    for _, e in ipairs(state.enemies or {}) do
        local ex, ey, ez = math3d.world_to_cam(state, e.x, e.y, e.z)
        local px = max(rx0 + 3, min(rx0 + rw - 4, rcx + floor(ex * scale_r)))
        local pz = max(ry0 + 3, min(ry0 + rh - 4, rcy - floor(ez * scale_r * 0.45)))
        local alt = max(-8, min(8, floor(-ey * 0.25)))
        local py = max(ry0 + 2, min(ry0 + rh - 3, pz - alt))
        if py < pz then fill(px, py, 1, pz - py, cfg.COL_CRIMSON_2, 2)
        elseif py > pz then fill(px, pz, 1, py - pz, cfg.COL_CRIMSON_2, 2) end
        fill(px - 1, py - 1, 3, 3, cfg.COL_CRIMSON_3, 2)
    end

    -- =========================================================================
    -- RIGHT MFD: 3D Target Wireframe Hologram, Speed, Fuel + Jump-Cost Preview
    -- =========================================================================
    local rmfd_x = cx + cw - mfd_w - 8 + floor(cx_off * 0.4)
    fill(rmfd_x, mfd_y, mfd_w, mfd_h, cfg.COL_BLACK, 2)
    draw_rect(rmfd_x, mfd_y, mfd_w, mfd_h, accent, 2)

    local holo_w = 46
    draw_target_holo(state, rmfd_x + 4, mfd_y + 4, holo_w, mfd_h - 16, trim)

    local info_x = rmfd_x + holo_w + 8
    local cs = state.cur_speed or 0
    local spd_txt = (state.supercruise and "SC " or "") .. hud.fmt_spd(cs)
    draw_text(spd_txt, info_x, mfd_y + 5, 1, state.supercruise and cfg.COL_CYAN or cfg.COL_VERDANT_3, 2)
    draw_text(string.format("CR:%d", state.credits or 0), info_x, mfd_y + 16, 1, cfg.COL_GOLD, 2)
    local sys_name = (state.galaxy and state.galaxy[state.sys_id] and state.galaxy[state.sys_id].name or "SOL"):sub(1, 9)
    draw_text("SYS:" .. sys_name, info_x, mfd_y + 27, 1, cfg.COL_WHITE, 2)

    -- Fuel Bar + Jump-Cost Preview Segment
    local fuel = state.fuel or 0
    local max_f = max(1.0, state.max_fuel or 14.0)
    local f_bar_w = mfd_w - holo_w - 14
    local f_fill = floor(f_bar_w * min(1.0, fuel / max_f))
    draw_text(string.format("FUEL:%.1fLY", fuel), info_x, mfd_y + 39, 1, cfg.COL_GOLD, 2)
    fill(info_x, mfd_y + 49, f_bar_w, 5, cfg.COL_SLATE_0, 2)
    fill(info_x, mfd_y + 49, f_fill, 5, cfg.COL_GOLD, 2)
    if state.galaxy and state.sys_id and state.target_sys_id and state.target_sys_id ~= state.sys_id then
        local csys = state.galaxy[state.sys_id]
        local dsys = state.galaxy[state.target_sys_id]
        if csys and dsys then
            local cost = galaxy.dist_ly(csys, dsys)
            if cost <= fuel then
                local cost_w = min(f_fill, floor(f_bar_w * (cost / max_f)))
                fill(info_x + f_fill - cost_w, mfd_y + 49, cost_w, 5, cfg.COL_CYAN, 2)
            else
                fill(info_x, mfd_y + 49, f_fill, 5, cfg.COL_CRIMSON_3, 2)
            end
        end
    end
    draw_text("[1]NAV [2]SHIP [H]HELP", rmfd_x + 4, mfd_y + mfd_h - 10, 1, cfg.COL_SLATE_3, 2)
end

return M
