-- =============================================================================
-- Astra Plane 1 (240x144) 3D Software Rasterizer
-- =============================================================================
local load_mod = _G._astra_load_mod or require
local pal      = load_mod("data/palette.dat")
local ctrl     = load_mod("data/controls.dat")
local math3d   = load_mod("core/math3d")

local M = {}

local floor, abs, min, max = math.floor, math.abs, math.min, math.max
local sqrt, cos, sin = math.sqrt, math.cos, math.sin

function M.draw_line_p1(x0, y0, x1, y1, col, min_x, min_y, max_x, max_y)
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

function M.fill_tri_p1(x0, y0, x1, y1, x2, y2, col, min_x, min_y, max_x, max_y)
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
        if ex >= sx then fill(sx, y, ex - sx + 1, 1, col, 1) end
    end
end

function M.draw_3d_segment(state, ax, ay, az, bx, by, bz, col, focal, cx_p1, cy_p1, min_x, min_y, max_x, max_y)
    local x0, y0, z0 = math3d.world_to_cam(state, ax, ay, az)
    local x1, y1, z1 = math3d.world_to_cam(state, bx, by, bz)
    if z0 < ctrl.NEAR_Z and z1 < ctrl.NEAR_Z then return end
    if z0 < ctrl.NEAR_Z then
        local t = (ctrl.NEAR_Z - z0) / (z1 - z0)
        x0 = x0 + (x1 - x0) * t; y0 = y0 + (y1 - y0) * t; z0 = ctrl.NEAR_Z
    elseif z1 < ctrl.NEAR_Z then
        local t = (ctrl.NEAR_Z - z1) / (z0 - z1)
        x1 = x1 + (x0 - x1) * t; y1 = y1 + (y0 - y1) * t; z1 = ctrl.NEAR_Z
    end
    local sx0 = floor(cx_p1 + (x0 / z0) * focal + 0.5)
    local sy0 = floor(cy_p1 + (y0 / z0) * focal + 0.5)
    local sx1 = floor(cx_p1 + (x1 / z1) * focal + 0.5)
    local sy1 = floor(cy_p1 + (y1 / z1) * focal + 0.5)
    M.draw_line_p1(sx0, sy0, sx1, sy1, col, min_x, min_y, max_x, max_y)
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
    local nz = ctrl.NEAR_Z
    local i1, i2, i3 = (z1 >= nz), (z2 >= nz), (z3 >= nz)
    local inside = (i1 and 1 or 0) + (i2 and 1 or 0) + (i3 and 1 or 0)
    if inside == 0 then return fcount end
    if inside == 3 then
        return push_clipped_tri(fcount, x1, y1, z1, x2, y2, z2, x3, y3, z3, col, focal, cx_p1, cy_p1)
    end
    if inside == 1 then
        if i2 then x1,y1,z1, x2,y2,z2, x3,y3,z3 = x2,y2,z2, x3,y3,z3, x1,y1,z1
        elseif i3 then x1,y1,z1, x2,y2,z2, x3,y3,z3 = x3,y3,z3, x1,y1,z1, x2,y2,z2 end
        local t2 = (nz - z1) / (z2 - z1)
        local ax, ay = x1 + (x2 - x1) * t2, y1 + (y2 - y1) * t2
        local t3 = (nz - z1) / (z3 - z1)
        local bx, by = x1 + (x3 - x1) * t3, y1 + (y3 - y1) * t3
        return push_clipped_tri(fcount, x1, y1, z1, ax, ay, nz, bx, by, nz, col, focal, cx_p1, cy_p1)
    else
        if not i1 then x1,y1,z1, x2,y2,z2, x3,y3,z3 = x2,y2,z2, x3,y3,z3, x1,y1,z1
        elseif not i2 then x1,y1,z1, x2,y2,z2, x3,y3,z3 = x3,y3,z3, x1,y1,z1, x2,y2,z2 end
        local t1 = (nz - z1) / (z3 - z1)
        local ax, ay = x1 + (x3 - x1) * t1, y1 + (y3 - y1) * t1
        local t2 = (nz - z2) / (z3 - z2)
        local bx, by = x2 + (x3 - x2) * t2, y2 + (y3 - y2) * t2
        fcount = push_clipped_tri(fcount, x1, y1, z1, x2, y2, z2, bx, by, nz, col, focal, cx_p1, cy_p1)
        return push_clipped_tri(fcount, x1, y1, z1, bx, by, nz, ax, ay, nz, col, focal, cx_p1, cy_p1)
    end
end

function M.render_mesh(state, mesh, ox, oy, oz, rx, ry, rz, override_col, edge_override, scale, self_lit, focal, cx_p1, cy_p1, min_x, min_y, max_x, max_y, z_min, z_max)
    local verts, faces = mesh.v, mesh.f
    local sc = scale or 1.0
    local crx, srx = cos(rx), sin(rx)
    local cry, sry = cos(ry), sin(ry)
    local crz, srz = cos(rz), sin(rz)
    local tx, ty, tz = state.tx_x, state.tx_y, state.tx_z

    for i = 1, #verts do
        local p = verts[i]
        local vx, vy, vz = p[1] * sc, p[2] * sc, p[3] * sc
        if rz ~= 0 then local x1 = vx * crz - vy * srz; vy = vx * srz + vy * crz; vx = x1 end
        if rx ~= 0 then local y1 = vy * crx - vz * srx; vz = vy * srx + vz * crx; vy = y1 end
        if ry ~= 0 then local x1 = vx * cry + vz * sry; vz = -vx * sry + vz * cry; vx = x1 end
        tx[i], ty[i], tz[i] = math3d.world_to_cam(state, vx + ox, vy + oy, vz + oz)
    end

    local base_col = override_col or mesh.col
    local edge_col = edge_override or (override_col and pal.highlight_col(override_col)) or (mesh.edge or pal.highlight_col(base_col))
    local fcount = 0

    local sdx, sdy, sdz = math3d.v_norm(-ox, -oy, -oz)
    local slx, sly, slz = math3d.dir_to_cam(state, sdx, sdy, sdz)

    for i = 1, #faces do
        local fc = faces[i]
        local i1, i2, i3 = fc[1], fc[2], fc[3]
        local x1, y1, z1 = tx[i1], ty[i1], tz[i1]
        local x2, y2, z2 = tx[i2], ty[i2], tz[i2]
        local x3, y3, z3 = tx[i3], ty[i3], tz[i3]

        if z1 >= ctrl.NEAR_Z or z2 >= ctrl.NEAR_Z or z3 >= ctrl.NEAR_Z then
            local e1x, e1y, e1z = x2 - x1, y2 - y1, z2 - z1
            local e2x, e2y, e2z = x3 - x1, y3 - y1, z3 - z1
            local nx = e1y * e2z - e1z * e2y
            local ny = e1z * e2x - e1x * e2z
            local nz = e1x * e2y - e1y * e2x

            if (nx * x1 + ny * y1 + nz * z1) < 0 then
                local fcol = base_col
                if not (self_lit or override_col == pal.COL_WHITE) then
                    local nl = sqrt(nx * nx + ny * ny + nz * nz)
                    local ndotl = (nl > 1e-5) and ((-(nx * slx + ny * sly + nz * slz)) / nl) or 0
                    if ndotl > 0.30 then fcol = pal.highlight_col(base_col)
                    elseif ndotl < -0.10 then fcol = pal.shadow_col(base_col) end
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
            M.fill_tri_p1(f.x1, f.y1, f.x2, f.y2, f.x3, f.y3, f.col, min_x, min_y, max_x, max_y)
            M.draw_line_p1(f.x1, f.y1, f.x2, f.y2, edge_col, min_x, min_y, max_x, max_y)
            M.draw_line_p1(f.x2, f.y2, f.x3, f.y3, edge_col, min_x, min_y, max_x, max_y)
            M.draw_line_p1(f.x3, f.y3, f.x1, f.y1, edge_col, min_x, min_y, max_x, max_y)
        end
    end
end

function M.draw_sphere_p1(state, o, focal, cx_p1, cy_p1, min_x, min_y, max_x, max_y)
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
    local y0, y1 = max(min_y, sy - ir), min(max_y, sy + ir)
    local base_col = o.col or pal.COL_AZURE_1
    local hi_col, sh_col = pal.highlight_col(base_col), pal.shadow_col(base_col)
    local rim_col = o.edge or pal.COL_CYAN

    if o.self_lit then
        local r2 = ir * ir
        local core_r = floor(ir * 0.65)
        for y = y0, y1 do
            local dy = y - sy
            local hw = floor(sqrt(max(0, r2 - dy * dy)) + 0.5)
            local lx, rx = max(min_x, sx - hw), min(max_x, sx + hw)
            if rx >= lx then
                fill(lx, y, rx - lx + 1, 1, base_col, 1)
                if abs(dy) < core_r then
                    local chw = floor(sqrt(max(0, core_r * core_r - dy * dy)) + 0.5)
                    local clx, crx = max(min_x, sx - chw), min(max_x, sx + chw)
                    if crx >= clx then fill(clx, y, crx - clx + 1, 1, pal.COL_WHITE, 1) end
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
            local x_l, x_r = sx - hw, sx + hw
            if x_r >= min_x and x_l <= max_x then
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
                        if ndotl > 0.44 then col = is_polar and pal.COL_WHITE or hi_col
                        elseif ndotl > 0.10 then col = (is_polar and pal.COL_SILVER) or (lat_stripe and base_col or hi_col)
                        elseif ndotl > -0.18 then col = sh_col
                        else col = pal.COL_BLACK end
                        fill(bx0, y, bx1 - bx0 + 1, 1, col, 1)
                    end
                end
                local nz_l = -sqrt(max(0.0, 1.0 - cw_f * cw_f - ny * ny))
                if (-cw_f * slx + ny * sly + nz_l * slz) > 0.02 and x_l >= min_x and x_l <= max_x then set_px(x_l, y, rim_col) end
                if (cw_f * slx + ny * sly + nz_l * slz) > 0.02 and x_r >= min_x and x_r <= max_x then set_px(x_r, y, rim_col) end
            end
        end
    end
end

return M
