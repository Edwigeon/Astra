-- =============================================================================
-- Astra Hybrid Plane 1 (240x144) 3D Pipeline & Plane 2 (720x432) HUD Orchestrator
-- =============================================================================
local load_mod = _G._astra_load_mod or require
local cfg      = load_mod("config")
local math3d   = load_mod("math3d")
local meshes   = load_mod("meshes")
local galaxy   = load_mod("galaxy")
local hud      = load_mod("hud")
local cockpit  = load_mod("cockpit")

local M = {}

local floor, abs, min, max = math.floor, math.abs, math.min, math.max
local sqrt, cos, sin = math.sqrt, math.cos, math.sin

local function draw_line_p1(x0, y0, x1, y1, col, min_x, min_y, max_x, max_y)
    if (x0 < min_x and x1 < min_x) or (x0 > max_x and x1 > max_x) then return end
    if (y0 < min_y and y1 < min_y) or (y0 > max_y and y1 > max_y) then return end

    local set_px = _G.vdp.set_plane1_pixel
    local dx = abs(x1 - x0)
    local sx = (x0 < x1) and 1 or -1
    local dy = -abs(y1 - y0)
    local sy = (y0 < y1) and 1 or -1
    local err = dx + dy

    for _ = 1, 300 do
        if x0 >= min_x and x0 <= max_x and y0 >= min_y and y0 <= max_y then
            set_px(x0, y0, col)
        end
        if x0 == x1 and y0 == y1 then break end
        local e2 = 2 * err
        if e2 >= dy then err = err + dy; x0 = x0 + sx end
        if e2 <= dx then err = err + dx; y0 = y0 + sy end
    end
end

local function fill_tri_p1(x0, y0, x1, y1, x2, y2, col, min_x, min_y, max_x, max_y)
    if y0 > y1 then x0, y0, x1, y1 = x1, y1, x0, y0 end
    if y1 > y2 then x1, y1, x2, y2 = x2, y2, x1, y1 end
    if y0 > y1 then x0, y0, x1, y1 = x1, y1, x0, y0 end
    if y2 < min_y or y0 > max_y or y2 == y0 then return end

    local fill = _G.vdp.fill_rect
    local total_h = y2 - y0
    local ys = max(min_y, y0)
    local ye = min(max_y, y2)

    for y = ys, ye do
        local second_half = (y > y1) or (y1 == y0)
        local seg_h = second_half and (y2 - y1) or (y1 - y0)
        local alpha = (y - y0) / total_h
        local beta = (seg_h == 0) and 0 or ((second_half and (y - y1) or (y - y0)) / seg_h)
        local ax = x0 + (x2 - x0) * alpha
        local bx = second_half and (x1 + (x2 - x1) * beta) or (x0 + (x1 - x0) * beta)
        if ax > bx then ax, bx = bx, ax end
        local sx = max(min_x, floor(ax + 0.5))
        local ex = min(max_x, floor(bx + 0.5))
        if ex >= sx then
            fill(sx, y, ex - sx + 1, 1, col, 1)
        end
    end
end

local function draw_3d_segment(state, ax, ay, az, bx, by, bz, col, focal, cx_p1, cy_p1, min_x, min_y, max_x, max_y)
    local x0, y0, z0 = math3d.world_to_cam(state, ax, ay, az)
    local x1, y1, z1 = math3d.world_to_cam(state, bx, by, bz)
    if z0 < cfg.NEAR_Z and z1 < cfg.NEAR_Z then return end
    if z0 < cfg.NEAR_Z then
        local t = (cfg.NEAR_Z - z0) / (z1 - z0)
        x0 = x0 + (x1 - x0) * t; y0 = y0 + (y1 - y0) * t; z0 = cfg.NEAR_Z
    elseif z1 < cfg.NEAR_Z then
        local t = (cfg.NEAR_Z - z1) / (z0 - z1)
        x1 = x1 + (x0 - x1) * t; y1 = y1 + (y0 - y1) * t; z1 = cfg.NEAR_Z
    end
    local sx0 = floor(cx_p1 + (x0 / z0) * focal + 0.5)
    local sy0 = floor(cy_p1 + (y0 / z0) * focal + 0.5)
    local sx1 = floor(cx_p1 + (x1 / z1) * focal + 0.5)
    local sy1 = floor(cy_p1 + (y1 / z1) * focal + 0.5)
    draw_line_p1(sx0, sy0, sx1, sy1, col, min_x, min_y, max_x, max_y)
end

local face_sort = {}

local function push_clipped_tri(fcount, x1, y1, z1, x2, y2, z2, x3, y3, z3, col, focal, cx_p1, cy_p1)
    fcount = fcount + 1
    local slot = face_sort[fcount]
    if not slot then slot = {}; face_sort[fcount] = slot end
    slot.z = (z1 + z2 + z3) * 0.3333
    slot.x1 = floor(cx_p1 + (x1 / z1) * focal + 0.5)
    slot.y1 = floor(cy_p1 + (y1 / z1) * focal + 0.5)
    slot.x2 = floor(cx_p1 + (x2 / z2) * focal + 0.5)
    slot.y2 = floor(cy_p1 + (y2 / z2) * focal + 0.5)
    slot.x3 = floor(cx_p1 + (x3 / z3) * focal + 0.5)
    slot.y3 = floor(cy_p1 + (y3 / z3) * focal + 0.5)
    slot.col = col
    return fcount
end

local function clip_tri_near(fcount, x1, y1, z1, x2, y2, z2, x3, y3, z3, col, focal, cx_p1, cy_p1)
    local nz = cfg.NEAR_Z
    local i1 = (z1 >= nz)
    local i2 = (z2 >= nz)
    local i3 = (z3 >= nz)
    local inside = (i1 and 1 or 0) + (i2 and 1 or 0) + (i3 and 1 or 0)

    if inside == 0 then return fcount end
    if inside == 3 then
        return push_clipped_tri(fcount, x1, y1, z1, x2, y2, z2, x3, y3, z3, col, focal, cx_p1, cy_p1)
    end

    if inside == 1 then
        if i2 then
            x1,y1,z1, x2,y2,z2, x3,y3,z3 = x2,y2,z2, x3,y3,z3, x1,y1,z1
        elseif i3 then
            x1,y1,z1, x2,y2,z2, x3,y3,z3 = x3,y3,z3, x1,y1,z1, x2,y2,z2
        end
        local t2 = (nz - z1) / (z2 - z1)
        local ax, ay = x1 + (x2 - x1) * t2, y1 + (y2 - y1) * t2
        local t3 = (nz - z1) / (z3 - z1)
        local bx, by = x1 + (x3 - x1) * t3, y1 + (y3 - y1) * t3
        return push_clipped_tri(fcount, x1, y1, z1, ax, ay, nz, bx, by, nz, col, focal, cx_p1, cy_p1)
    else
        if not i1 then
            x1,y1,z1, x2,y2,z2, x3,y3,z3 = x2,y2,z2, x3,y3,z3, x1,y1,z1
        elseif not i2 then
            x1,y1,z1, x2,y2,z2, x3,y3,z3 = x3,y3,z3, x1,y1,z1, x2,y2,z2
        end
        local t1 = (nz - z1) / (z3 - z1)
        local ax, ay = x1 + (x3 - x1) * t1, y1 + (y3 - y1) * t1
        local t2 = (nz - z2) / (z3 - z2)
        local bx, by = x2 + (x3 - x2) * t2, y2 + (y3 - y2) * t2
        fcount = push_clipped_tri(fcount, x1, y1, z1, x2, y2, z2, bx, by, nz, col, focal, cx_p1, cy_p1)
        return push_clipped_tri(fcount, x1, y1, z1, bx, by, nz, ax, ay, nz, col, focal, cx_p1, cy_p1)
    end
end

local function render_mesh(state, mesh, ox, oy, oz, rx, ry, rz, override_col, edge_override, scale, self_lit, focal, cx_p1, cy_p1, min_x, min_y, max_x, max_y, z_min, z_max)
    local verts = mesh.v
    local faces = mesh.f
    local sc = scale or 1.0
    local crx, srx = cos(rx), sin(rx)
    local cry, sry = cos(ry), sin(ry)
    local crz, srz = cos(rz), sin(rz)
    local tx, ty, tz = state.tx_x, state.tx_y, state.tx_z

    for i = 1, #verts do
        local p = verts[i]
        local vx, vy, vz = p[1] * sc, p[2] * sc, p[3] * sc
        if rz ~= 0 then
            local x1 = vx * crz - vy * srz
            vy = vx * srz + vy * crz; vx = x1
        end
        if rx ~= 0 then
            local y1 = vy * crx - vz * srx
            vz = vy * srx + vz * crx; vy = y1
        end
        if ry ~= 0 then
            local x1 = vx * cry + vz * sry
            vz = -vx * sry + vz * cry; vx = x1
        end
        tx[i], ty[i], tz[i] = math3d.world_to_cam(state, vx + ox, vy + oy, vz + oz)
    end

    local base_col = override_col or mesh.col
    local edge_col = edge_override or (override_col and cfg.highlight_col(override_col)) or (mesh.edge or cfg.highlight_col(base_col))
    local fcount = 0

    local sdx, sdy, sdz = math3d.v_norm(-ox, -oy, -oz)
    local slx, sly, slz = math3d.dir_to_cam(state, sdx, sdy, sdz)

    for i = 1, #faces do
        local fc = faces[i]
        local i1, i2, i3 = fc[1], fc[2], fc[3]
        local x1, y1, z1 = tx[i1], ty[i1], tz[i1]
        local x2, y2, z2 = tx[i2], ty[i2], tz[i2]
        local x3, y3, z3 = tx[i3], ty[i3], tz[i3]

        if z1 >= cfg.NEAR_Z or z2 >= cfg.NEAR_Z or z3 >= cfg.NEAR_Z then
            local e1x, e1y, e1z = x2 - x1, y2 - y1, z2 - z1
            local e2x, e2y, e2z = x3 - x1, y3 - y1, z3 - z1
            local nx = e1y * e2z - e1z * e2y
            local ny = e1z * e2x - e1x * e2z
            local nz = e1x * e2y - e1y * e2x

            if (nx * x1 + ny * y1 + nz * z1) < 0 then
                local fcol = base_col
                if self_lit or override_col == cfg.COL_WHITE then
                    fcol = base_col
                else
                    local nl = sqrt(nx * nx + ny * ny + nz * nz)
                    local ndotl = (nl > 1e-5) and ((-(nx * slx + ny * sly + nz * slz)) / nl) or 0
                    if ndotl > 0.30 then
                        fcol = cfg.highlight_col(base_col)
                    elseif ndotl < -0.10 then
                        fcol = cfg.shadow_col(base_col)
                    end
                end
                fcount = clip_tri_near(fcount, x1, y1, z1, x2, y2, z2, x3, y3, z3, fcol, focal, cx_p1, cy_p1)
            end
        end
    end

    for k = fcount + 1, #face_sort do face_sort[k] = nil end
    table.sort(face_sort, function(a, b) return a.z > b.z end)

    for i = 1, fcount do
        local f = face_sort[i]
        if (not z_min or f.z > z_min) and (not z_max or f.z <= z_max) then
            fill_tri_p1(f.x1, f.y1, f.x2, f.y2, f.x3, f.y3, f.col, min_x, min_y, max_x, max_y)
            draw_line_p1(f.x1, f.y1, f.x2, f.y2, edge_col, min_x, min_y, max_x, max_y)
            draw_line_p1(f.x2, f.y2, f.x3, f.y3, edge_col, min_x, min_y, max_x, max_y)
            draw_line_p1(f.x3, f.y3, f.x1, f.y1, edge_col, min_x, min_y, max_x, max_y)
        end
    end
end

-- Pixel-perfect round shaded Planet / Star rasterizer on Plane 1 (240x144)
local function draw_sphere_p1(state, o, focal, cx_p1, cy_p1, min_x, min_y, max_x, max_y)
    local cz = o.cz
    if cz <= 1.0 then return end
    local r_px = (o.rad / cz) * focal
    if r_px < 1.5 then return end

    local sx = floor(cx_p1 + (o.cx_o / cz) * focal + 0.5)
    local sy = floor(cy_p1 + (o.cy_o / cz) * focal + 0.5)
    local ir = floor(r_px + 0.5)
    if sx + ir < min_x or sx - ir > max_x or sy + ir < min_y or sy - ir > max_y then return end

    local fill = _G.vdp.fill_rect
    local set_px = _G.vdp.set_plane1_pixel
    local y0 = max(min_y, sy - ir)
    local y1 = min(max_y, sy + ir)
    local base_col = o.col or cfg.COL_AZURE_1
    local hi_col = cfg.highlight_col(base_col)
    local sh_col = cfg.shadow_col(base_col)
    local rim_col = o.edge or cfg.COL_CYAN

    if o.self_lit then
        local r2 = ir * ir
        local core_r = floor(ir * 0.65)
        -- Subtle Bayer corona ring on Plane 2 around close star
        if _G.vdp.fill_rect_dither and ir >= 6 and ir <= 52 then
            local c_rad = floor(ir * 3 * 1.28)
            local csx = sx * 3 - c_rad
            local csy = sy * 3 - c_rad
            _G.vdp.fill_rect_dither(csx, csy, c_rad * 2, c_rad * 2, base_col, 2, 2)
        end
        for y = y0, y1 do
            local dy = y - sy
            local hw = floor(sqrt(max(0, r2 - dy * dy)) + 0.5)
            local lx = max(min_x, sx - hw)
            local rx = min(max_x, sx + hw)
            if rx >= lx then
                fill(lx, y, rx - lx + 1, 1, base_col, 1)
                if abs(dy) < core_r then
                    local chw = floor(sqrt(max(0, core_r * core_r - dy * dy)) + 0.5)
                    local clx = max(min_x, sx - chw)
                    local crx = min(max_x, sx + chw)
                    if crx >= clx then
                        fill(clx, y, crx - clx + 1, 1, cfg.COL_WHITE, 1)
                    end
                end
            end
        end
        return
    end

    local sdx, sdy, sdz = math3d.v_norm(-o.x, -o.y, -o.z)
    local slx, sly, slz = math3d.dir_to_cam(state, sdx, sdy, sdz)
    local bands = (ir >= 28) and 10 or ((ir >= 14) and 6 or 4)
    local band_seed = floor((o.rad or 200) % 7)

    for y = y0, y1 do
        local dy = y - sy
        local ny = dy / r_px
        local cw_f = sqrt(max(0.0, 1.0 - ny * ny))
        local hw = floor(r_px * cw_f + 0.5)
        if hw >= 1 then
            local x_l = sx - hw
            local x_r = sx + hw
            if x_r >= min_x and x_l <= max_x then
                -- Subtle procedural latitude bands & polar caps for close planets
                local is_polar = (ir >= 16) and (abs(ny) > 0.84)
                local lat_stripe = (ir >= 16) and (floor((ny + 1.0) * 5.0 + band_seed) % 2 == 0)
                local seg_w = (hw * 2 + 1) / bands
                for b = 0, bands - 1 do
                    local bx0 = max(min_x, floor(x_l + b * seg_w))
                    local bx1 = min(max_x, floor(x_l + (b + 1) * seg_w) - 1)
                    if b == bands - 1 then bx1 = min(max_x, x_r) end
                    if bx1 >= bx0 then
                        local u = (((b + 0.5) / bands) * 2.0 - 1.0) * cw_f
                        local nz_f = -sqrt(max(0.0, 1.0 - u * u - ny * ny))
                        local ndotl = u * slx + ny * sly + nz_f * slz
                        local col
                        if ndotl > 0.44 then
                            col = is_polar and cfg.COL_WHITE or hi_col
                        elseif ndotl > 0.10 then
                            col = (is_polar and cfg.COL_SILVER) or (lat_stripe and base_col or hi_col)
                        elseif ndotl > -0.18 then
                            col = sh_col
                        else
                            col = cfg.COL_BLACK
                        end
                        fill(bx0, y, bx1 - bx0 + 1, 1, col, 1)
                    end
                end
                local nz_l = -sqrt(max(0.0, 1.0 - cw_f * cw_f - ny * ny))
                if (-cw_f * slx + ny * sly + nz_l * slz) > 0.02 and x_l >= min_x and x_l <= max_x then
                    set_px(x_l, y, rim_col)
                end
                if (cw_f * slx + ny * sly + nz_l * slz) > 0.02 and x_r >= min_x and x_r <= max_x then
                    set_px(x_r, y, rim_col)
                end
            end
        end
    end
end

local function draw_overlays(state, cx, cy, cw, ch)
    local vdp = _G.vdp
    local fill = vdp.fill_rect
    local draw_rect = vdp.draw_rect
    local draw_text = vdp.draw_text
    local dash_h = max(64, min(84, floor(ch * 0.25)))
    local view_h = ch - dash_h

    if (state.hurt_flash or 0) > 0 then
        draw_rect(cx + 8, cy + 8, cw - 16, view_h - 10, cfg.COL_CRIMSON_3, 2)
    end

    -- [H] Help & Settings Overlay (Plane 2)
    if state.help_open and state.phase == "PLAY" then
        local mw = min(cw - 24, 420)
        local mh = min(view_h - 14, 232)
        local ox = cx + floor((cw - mw) * 0.5)
        local oy = cy + floor((view_h - mh) * 0.5)
        if vdp.fill_rect_dither then
            vdp.fill_rect_dither(ox, oy, mw, mh, cfg.COL_BLACK, 13, 2)
        else
            fill(ox, oy, mw, mh, cfg.COL_BLACK, 2)
        end
        draw_rect(ox, oy, mw, mh, cfg.COL_CYAN, 2)
        draw_text("ASTRA FLIGHT MANUAL & SETTINGS", ox + 12, oy + 8, 1, cfg.COL_CYAN, 2)
        draw_text("[H/ESC] CLOSE", ox + mw - 104, oy + 8, 1, cfg.COL_GOLD, 2)

        local lx = ox + 12
        local controls = {
            "MOUSE/ARROWS : PITCH & YAW",
            "W/S / WHEEL  : THROTTLE",
            "A/D / Q/E    : ROLL / STRAFE",
            "Z / X        : FA / ALL STOP",
            "TAB / B      : SUPERCRUISE",
            "1 / 2        : NAV / SHIP DRAWER",
            "G / J / C    : MAP / WARP / DOCK",
            "SPACE / L-CLK: FIRE LASERS",
        }
        for i = 1, #controls do
            draw_text(controls[i], lx, oy + 30 + (i - 1) * 18, 1, cfg.COL_SILVER, 2)
        end

        local rx = ox + floor(mw * 0.52)
        local st = state.settings or {}
        local items = {
            string.format("[1] SENS : %.1fX", st.mouse_sens or 1.0),
            string.format("[2] INVRT: %s", st.invert_pitch and "ON" or "OFF"),
            string.format("[3] DEADZ: %.2f", st.deadzone or 0.08),
            string.format("[4] AUDIO: %s", state.muted and "MUTED" or "ON"),
            string.format("[5] PERF : %s", state.show_perf and "ON" or "OFF"),
        }
        for i = 1, #items do
            local ry = oy + 28 + (i - 1) * 24
            fill(rx, ry, mw - (rx - ox) - 12, 20, cfg.COL_SLATE_1, 2)
            draw_rect(rx, ry, mw - (rx - ox) - 12, 20, cfg.COL_AZURE_2, 2)
            draw_text(items[i], rx + 8, ry + 6, 1, cfg.COL_WHITE, 2)
        end
        draw_text("[S] SAVE COMMANDER LOG", rx, oy + mh - 24, 1, cfg.COL_VERDANT_3, 2)
    end

    -- Dual-Tab Map Overlay [G]: GALAXY SECTOR vs LOCAL SYSTEM ORRERY
    local nav_tgt = state.nav_list and state.nav_list[state.nav_idx]
    if state.map_open and state.phase == "PLAY" and state.galaxy then
        local mw = min(cw - 24, 400)
        local mh = min(view_h - 14, 232)
        local ox = cx + floor((cw - mw) * 0.5)
        local oy = cy + floor((view_h - mh) * 0.5)
        if vdp.fill_rect_dither then
            vdp.fill_rect_dither(ox, oy, mw, mh, cfg.COL_BLACK, 14, 2)
        else
            fill(ox, oy, mw, mh, cfg.COL_BLACK, 2)
        end
        draw_rect(ox, oy, mw, mh, cfg.COL_CYAN, 2)

        local is_gal = (state.map_tab ~= "SYSTEM")
        draw_text(is_gal and "[GALAXY]" or " GALAXY ", ox + 10, oy + 6, 1, is_gal and cfg.COL_GOLD or cfg.COL_SLATE_3, 2)
        draw_text(is_gal and " ORRERY " or "[ORRERY]", ox + 86, oy + 6, 1, is_gal and cfg.COL_SLATE_3 or cfg.COL_GOLD, 2)
        draw_text("[M]TAB [G]CLOSE", ox + mw - 126, oy + 6, 1, cfg.COL_CYAN, 2)

        local map_x0, map_y0 = ox + 10, oy + 20
        local map_w, map_h = mw - 20, mh - 64
        fill(map_x0, map_y0, map_w, map_h, cfg.COL_SLATE_0, 2)
        draw_rect(map_x0, map_y0, map_w, map_h, cfg.COL_SLATE_2, 2)

        local cur = state.galaxy[state.sys_id]
        if is_gal then
            for _, s in ipairs(state.galaxy) do
                local sx = map_x0 + floor((s.gx / 100) * map_w)
                local sy = map_y0 + floor((s.gy / 100) * map_h)
                local scol = s.star_col or cfg.COL_WHITE
                if s.id == state.sys_id then
                    draw_rect(sx - 4, sy - 4, 8, 8, cfg.COL_WHITE, 2)
                elseif s.id == state.target_sys_id then
                    draw_rect(sx - 4, sy - 4, 8, 8, cfg.COL_GOLD, 2)
                end
                local d_ly = galaxy.dist_ly(cur, s)
                if d_ly <= (state.fuel or 0) then
                    fill(sx - 1, sy - 1, 3, 3, scol, 2)
                else
                    fill(sx, sy, 2, 2, cfg.COL_SLATE_3, 2)
                end
            end
            local dst = state.galaxy[state.target_sys_id]
            if cur and dst then
                local d_ly = galaxy.dist_ly(cur, dst)
                local ok_col = (d_ly <= (state.fuel or 0)) and cfg.COL_VERDANT_3 or cfg.COL_CRIMSON_3
                draw_text(string.format("CUR:%s (%s/%s)", cur.name, cur.economy, cur.gov), ox + 10, oy + mh - 36, 1, cfg.COL_SILVER, 2)
                draw_text(string.format("TGT:%s  %.1fLY  [%d PL]", dst.name, d_ly, dst.planet_count), ox + 10, oy + mh - 24, 1, ok_col, 2)
                draw_text("CLICK STAR OR ARROWS TO SELECT  [J] JUMP", ox + 10, oy + mh - 12, 1, cfg.COL_GOLD, 2)
            end
        else
            local ocx = map_x0 + floor(map_w * 0.5)
            local ocy = map_y0 + floor(map_h * 0.5)
            local max_r = 46000.0
            local sc_orr = (min(map_w, map_h) * 0.45) / max_r

            fill(ocx - 3, ocy - 3, 7, 7, state.star and state.star.col or cfg.COL_GOLD, 2)
            for _, pl in ipairs(state.planets or {}) do
                local pr = floor(pl.orbit_r * sc_orr)
                local o_col = (nav_tgt == pl or (nav_tgt and nav_tgt.host_planet == pl.name)) and (pl.edge or cfg.COL_CYAN) or cfg.COL_SLATE_2
                for k = 0, 35 do
                    local a = (k / 36) * 6.283185
                    local oxp = ocx + floor(cos(a) * pr + 0.5)
                    local oyp = ocy + floor(sin(a) * pr + 0.5)
                    if oxp >= map_x0 and oxp < map_x0 + map_w and oyp >= map_y0 and oyp < map_y0 + map_h then
                        fill(oxp, oyp, 1, 1, o_col, 2)
                    end
                end
                local px = ocx + floor(pl.x * sc_orr)
                local pz = ocy + floor(pl.z * sc_orr)
                fill(px - 2, pz - 2, 5, 5, pl.edge or cfg.COL_CYAN, 2)
                if nav_tgt == pl then draw_rect(px - 4, pz - 4, 9, 9, cfg.COL_GOLD, 2) end
            end
            for _, st in ipairs(state.stations or {}) do
                local sx = ocx + floor(st.x * sc_orr)
                local sz = ocy + floor(st.z * sc_orr)
                fill(sx - 1, sz - 1, 3, 3, cfg.COL_WHITE, 2)
                if nav_tgt == st then draw_rect(sx - 4, sz - 4, 8, 8, cfg.COL_GOLD, 2) end
            end
            local shx = max(map_x0 + 2, min(map_x0 + map_w - 4, ocx + floor(state.px * sc_orr)))
            local shz = max(map_y0 + 2, min(map_y0 + map_h - 4, ocy + floor(state.pz * sc_orr)))
            fill(shx - 1, shz - 1, 3, 3, cfg.COL_VERDANT_3, 2)

            draw_text("SYSTEM ORRERY: " .. (cur and cur.name:upper() or ""), ox + 10, oy + mh - 36, 1, cfg.COL_CYAN, 2)
            draw_text("LOCK: " .. (nav_tgt and nav_tgt.name:upper() or "NONE"), ox + 10, oy + mh - 24, 1, cfg.COL_GOLD, 2)
            draw_text("[V]/CLICK: CYCLE LOCK  [O]ORBITS  [U]ASSIST", ox + 10, oy + mh - 12, 1, cfg.COL_SILVER, 2)
        end
    end

    if state.phase == "DOCKED" then
        local bw = min(cw - 24, 340)
        local bh = 154
        local ox = cx + floor((cw - bw) * 0.5)
        local oy = cy + floor((view_h - bh) * 0.5)
        local sys_info = state.galaxy and state.galaxy[state.sys_id]
        fill(ox, oy, bw, bh, cfg.COL_BLACK, 2)
        draw_rect(ox, oy, bw, bh, cfg.COL_GOLD, 2)
        draw_text("DOCKED: " .. (state.docked_station and state.docked_station.name or "STATION"):sub(1, 24), ox + 14, oy + 14, 1, cfg.COL_GOLD, 2)
        if sys_info then
            draw_text(string.format("SYS:%s  ECON:%s", sys_info.name, sys_info.economy), ox + 14, oy + 38, 1, cfg.COL_CYAN, 2)
            draw_text(string.format("GOV:%s  PLANETS:%d", sys_info.gov, sys_info.planet_count), ox + 14, oy + 52, 1, cfg.COL_SILVER, 2)
        end
        draw_text("SHIELD & WARP FUEL RESTORED (100%)", ox + 14, oy + 76, 1, cfg.COL_VERDANT_3, 2)
        draw_text("STARPORT TERMINAL COMING IN M3", ox + 14, oy + 92, 1, cfg.COL_SLATE_3, 2)
        fill(ox + 60, oy + 114, bw - 120, 24, cfg.COL_AZURE_1, 2)
        draw_rect(ox + 60, oy + 114, bw - 120, 24, cfg.COL_CYAN, 2)
        draw_text("[C] / SPACE: UNDOCK", ox + floor(bw * 0.5) - 76, oy + 122, 1, cfg.COL_WHITE, 2)
    elseif state.phase ~= "PLAY" then
        local bw = min(cw - 24, 332)
        local bh = 166
        local ox = cx + floor((cw - bw) * 0.5)
        local oy = cy + floor((view_h - bh) * 0.5)
        fill(ox, oy, bw, bh, cfg.COL_BLACK, 2)
        draw_rect(ox, oy, bw, bh, cfg.COL_CYAN, 2)
        if state.phase == "TITLE" then
            draw_text("ASTRA SPACE SIM", ox + 74, oy + 12, 1, cfg.COL_CYAN, 2)
            draw_text("MOUSE/ARROWS: PITCH & YAW", ox + 20, oy + 32, 1, cfg.COL_SILVER, 2)
            draw_text("W/S/WHEEL: THROTTLE  A/D: ROLL", ox + 20, oy + 46, 1, cfg.COL_SILVER, 2)
            draw_text("TAB/B: SUPCRUISE  Z: FA  U: AST", ox + 20, oy + 60, 1, cfg.COL_SILVER, 2)
            draw_text("1/2: DRAWERS  O: ORBIT  H: HELP", ox + 20, oy + 74, 1, cfg.COL_SILVER, 2)
            draw_text("G: MAPS  J: WARP  C: DOCK", ox + 20, oy + 88, 1, cfg.COL_SILVER, 2)
            fill(ox + 44, oy + 112, bw - 88, 24, cfg.COL_AZURE_1, 2)
            draw_rect(ox + 44, oy + 112, bw - 88, 24, cfg.COL_CYAN, 2)
            local cta = state.has_save and "SPACE/CLICK: CONTINUE" or "SPACE/CLICK: LAUNCH"
            draw_text(cta, ox + floor(bw * 0.5) - floor(#cta * 4), oy + 120, 1, cfg.COL_WHITE, 2)
            if state.has_save then
                draw_text("[N] NEW COMMANDER", ox + floor(bw * 0.5) - 68, oy + 144, 1, cfg.COL_GOLD, 2)
            end
        else
            draw_text("SHIP DESTROYED", ox + 74, oy + 28, 1, cfg.COL_CRIMSON_3, 2)
            draw_text(string.format("WAVE %d  SCORE %d", state.wave, state.score), ox + 62, oy + 58, 1, cfg.COL_GOLD, 2)
            fill(ox + 60, oy + 108, bw - 120, 26, cfg.COL_CRIMSON_2, 2)
            draw_rect(ox + 60, oy + 108, bw - 120, 26, cfg.COL_CRIMSON_3, 2)
            draw_text("SPACE: RELAUNCH", ox + floor(bw * 0.5) - 60, oy + 117, 1, cfg.COL_WHITE, 2)
        end
    end
end

function M.draw_frame(state, cx, cy, cw, ch)
    if cw < 32 or ch < 32 then return end
    local sys = _G.sys
    local vdp = _G.vdp
    local c_start = (sys and sys.cycles_remaining) and sys.cycles_remaining() or nil

    local dash_h = max(64, min(84, floor(ch * 0.25)))
    local view_h = ch - dash_h
    vdp.clear_rect(cx, cy, cw, view_h, 2)

    local p1_x0 = max(0, floor(cx / 3))
    local p1_y0 = max(0, floor(cy / 3))
    local p1_x1 = min(239, math.ceil((cx + cw) / 3) - 1)
    local p1_y1 = min(143, math.ceil((cy + view_h) / 3) - 1)
    local p1_w = max(1, p1_x1 - p1_x0 + 1)
    local p1_h = max(1, p1_y1 - p1_y0 + 1)

    vdp.fill_rect(p1_x0, p1_y0, p1_w, p1_h, cfg.COL_BLACK, 1)

    local cx_p1 = p1_x0 + p1_w * 0.5
    local cy_p1 = p1_y0 + p1_h * 0.5
    local focal = p1_h * 0.92
    local set_px = vdp.set_plane1_pixel

    -- 1. Layer 1: Infinite Skybox Stars
    for _, st in ipairs(state.sky_stars or {}) do
        local sx, sy, sz = math3d.dir_to_cam(state, st.dx, st.dy, st.dz)
        if sz > 0.25 then
            local px = floor(cx_p1 + (sx / sz) * focal + 0.5)
            local py = floor(cy_p1 + (sy / sz) * focal + 0.5)
            if px >= p1_x0 and px <= p1_x1 and py >= p1_y0 and py <= p1_y1 then
                set_px(px, py, st.bright and st.col or cfg.shadow_col(st.col))
            end
        end
    end

    -- 2. Layer 2: Local Speed-Dust Parallax
    local warping = (state.warp_t and state.warp_t > 0) or state.supercruise
    local streak_len = (state.warp_t and state.warp_t > 0) and 6.5 or (state.supercruise and 3.8 or ((state.cur_speed or 0) * 0.04))
    for i = 1, #state.stars do
        local st = state.stars[i]
        local sx, sy, sz = math3d.world_to_cam(state, st.x, st.y, st.z)
        if sz > 0.6 then
            local px = floor(cx_p1 + (sx / sz) * focal + 0.5)
            local py = floor(cy_p1 + (sy / sz) * focal + 0.5)
            if px >= p1_x0 and px <= p1_x1 and py >= p1_y0 and py <= p1_y1 then
                if warping or streak_len > 0.5 then
                    local sx2 = floor(cx_p1 + (sx / (sz + streak_len)) * focal + 0.5)
                    local sy2 = floor(cy_p1 + (sy / (sz + streak_len)) * focal + 0.5)
                    draw_line_p1(px, py, sx2, sy2, cfg.COL_SILVER, p1_x0, p1_y0, p1_x1, p1_y1)
                else
                    set_px(px, py, cfg.COL_SLATE_3)
                end
            end
        end
    end

    -- 3. Smooth Connected 1px 3D Orbital Rings on Plane 2
    hud.draw_orbital_lines_p2(state, cx, cy, cw, view_h, focal, cx_p1, cy_p1)

    -- 4. Multi-Tier Render Distance + Painter's Sort + Plane 2 Far-LOD Beacons
    local objs = state.obj_sort or {}
    state.obj_sort = objs
    local beacons = state.far_beacons or {}
    state.far_beacons = beacons
    local oc, bc = 0, 0

    local function push_obj(kind, m, x, y, z, rx, ry, rz, col, edge, sc, rad, self_lit, has_ring, max_dist)
        local cx_o, cy_o, cz = math3d.world_to_cam(state, x, y, z)
        if max_dist and cz > max_dist then return end
        local margin = (rad or 20.0) + 32.0
        if cz > -margin then
            local cz_safe = max(1.0, cz)
            local px_rad = ((rad or 10.0) / cz_safe) * focal
            if px_rad < 1.8 and cz > 40.0 then
                bc = bc + 1
                local b = beacons[bc]
                if not b then b = {}; beacons[bc] = b end
                b.kind = kind; b.cx_o = cx_o; b.cy_o = cy_o; b.cz = cz_safe
                b.col = edge or col or cfg.COL_WHITE
                return
            end
            oc = oc + 1
            local s = objs[oc]
            if not s then s = {}; objs[oc] = s end
            s.kind = kind; s.m = m; s.x = x; s.y = y; s.z = z
            s.rx = rx; s.ry = ry; s.rz = rz
            s.col = col; s.edge = edge; s.sc = sc or 1.0
            s.rad = rad or 10.0; s.cz = cz; s.cx_o = cx_o; s.cy_o = cy_o
            s.self_lit = self_lit == true
            s.has_ring = has_ring == true
        end
    end

    if state.star then
        push_obj("star", meshes.PLANET, state.star.x, state.star.y, state.star.z, 0, state.time * 0.02, 0, state.star.col, cfg.COL_WHITE, state.star.radius / 18.0, state.star.radius, true, false, nil)
    end
    for _, pl in ipairs(state.planets or {}) do
        push_obj("planet", meshes.PLANET, pl.x, pl.y, pl.z, 0, state.time * 0.03, 0, pl.col, pl.edge, pl.radius / 18.0, pl.radius, false, pl.has_ring, nil)
    end
    for _, st in ipairs(state.stations or {}) do
        local st_mesh = (st.kind == "outpost") and meshes.OUTPOST or meshes.CORIOLIS
        push_obj("station", st_mesh, st.x, st.y, st.z, 0, 0, state.time * 0.22, nil, nil, 1.0, 12.0, false, false, 14000.0)
    end
    for _, a in ipairs(state.asteroids or {}) do
        push_obj("rock", meshes.ROCK, a.x, a.y, a.z, a.rx, a.ry, 0, nil, nil, 1.0, 4.0, false, false, 1200.0)
    end
    for _, a in ipairs(state.belt_rocks or {}) do
        push_obj("rock", meshes.ROCK, a.x, a.y, a.z, a.rx, a.ry, 0, nil, nil, 1.0, 4.0, false, false, 600.0)
    end
    for _, e in ipairs(state.enemies or {}) do
        local col = (e.flash > 0) and cfg.COL_WHITE or nil
        push_obj("ship", meshes.TALON, e.x, e.y, e.z, e.pitch, e.yaw, e.roll, col, nil, 1.0, 3.0, false, false, 3000.0)
    end

    for k = oc + 1, #objs do objs[k] = nil end
    for k = bc + 1, #beacons do beacons[k] = nil end
    table.sort(objs, function(a, b) return a.cz > b.cz end)

    for i = 1, oc do
        local o = objs[i]
        if o.m == meshes.PLANET then
            if o.has_ring then
                render_mesh(state, meshes.RING, o.x, o.y, o.z, 0.35, state.time * 0.02, 0.22, cfg.COL_SLATE_2, o.edge, o.sc, false, focal, cx_p1, cy_p1, p1_x0, p1_y0, p1_x1, p1_y1, o.cz, nil)
            end
            draw_sphere_p1(state, o, focal, cx_p1, cy_p1, p1_x0, p1_y0, p1_x1, p1_y1)
            if o.has_ring then
                render_mesh(state, meshes.RING, o.x, o.y, o.z, 0.35, state.time * 0.02, 0.22, cfg.COL_SLATE_2, o.edge, o.sc, false, focal, cx_p1, cy_p1, p1_x0, p1_y0, p1_x1, p1_y1, nil, o.cz)
            end
        elseif o.kind == "station" and o.cz > 350.0 then
            render_mesh(state, meshes.STATION_LOW, o.x, o.y, o.z, o.rx, o.ry, o.rz, o.col, o.edge, o.sc, false, focal, cx_p1, cy_p1, p1_x0, p1_y0, p1_x1, p1_y1)
        else
            render_mesh(state, o.m, o.x, o.y, o.z, o.rx, o.ry, o.rz, o.col, o.edge, o.sc, o.self_lit, focal, cx_p1, cy_p1, p1_x0, p1_y0, p1_x1, p1_y1)
        end
    end

    for _, b in ipairs(state.bolts) do
        draw_3d_segment(state, b.x, b.y, b.z, b.x - b.vx * 0.04, b.y - b.vy * 0.04, b.z - b.vz * 0.04, b.col, focal, cx_p1, cy_p1, p1_x0, p1_y0, p1_x1, p1_y1)
    end
    for _, s in ipairs(state.shards) do
        draw_3d_segment(state, s.x, s.y, s.z, s.x + s.dx, s.y + s.dy, s.z + s.dz, s.col, focal, cx_p1, cy_p1, p1_x0, p1_y0, p1_x1, p1_y1)
    end

    -- 5. Plane 2 HD Far-LOD Beacons, 2.5D Cockpit, Canopy HUD, Drawers & Overlays
    hud.draw_far_beacons_p2(state, cx, cy, cw, view_h, focal, cx_p1, cy_p1)
    local sway_x, sway_y = cockpit.update_sway(state)
    hud.draw_canopy_hud(state, cx, cy, cw, view_h, focal, cx_p1, cy_p1, sway_x, sway_y)
    cockpit.draw_cockpit(state, cx, cy, cw, ch, sway_x, sway_y)
    hud.draw_side_drawers(state, cx, cy, cw, view_h)
    draw_overlays(state, cx, cy, cw, ch)

    -- 6. Perf Telemetry
    local p = state.perf
    if c_start and sys and sys.cycles_remaining then
        local used = c_start - sys.cycles_remaining()
        if used >= 0 then
            p.cyc_last = used
            p.cyc_avg = (p.cyc_avg == 0) and used or floor(p.cyc_avg * 0.85 + used * 0.15)
            if used > p.cyc_peak then p.cyc_peak = used end
        end
    end
    if sys and sys.uptime then
        local now_ms = sys.uptime()
        if p.last_ms == 0 then p.last_ms = now_ms end
        p.frames = p.frames + 1
        local el = now_ms - p.last_ms
        if el >= 500 then
            p.fps = floor((p.frames * 1000) / el + 0.5)
            p.frames = 0
            p.last_ms = now_ms
            p.cyc_peak = p.cyc_last
        end
    end
    if sys and sys.memory_used then
        p.mem_kb = floor(sys.memory_used() / 1024)
    end
    if state.show_perf then
        local pct = floor((p.cyc_avg * 100) / 600000)
        vdp.fill_rect(cx + 10, cy + 10, 152, 26, cfg.COL_BLACK, 2)
        vdp.draw_rect(cx + 10, cy + 10, 152, 26, cfg.COL_SLATE_3, 2)
        vdp.draw_text(string.format("FPS:%2d  MEM:%dK", p.fps, p.mem_kb), cx + 14, cy + 13, 1, cfg.COL_CYAN, 2)
        vdp.draw_text(string.format("RND:%3dK/600K(%2d%%)", floor(p.cyc_avg / 1000), pct), cx + 14, cy + 24, 1, cfg.COL_VERDANT_3, 2)
    end
end

return M
