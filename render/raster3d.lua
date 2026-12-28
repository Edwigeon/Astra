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
    local vdp = _G.vdp
    if vdp and vdp.draw_line_z and vdp.clear_zbuffer then
        vdp.draw_line_z(sx0, sy0, max(0.011, z0 * 0.01), sx1, sy1, max(0.011, z1 * 0.01), col, 7, 2)
    else
        M.draw_line_p1(sx0, sy0, sx1, sy1, col, min_x, min_y, max_x, max_y)
    end
end

local face_sort = {}

local function push_clipped_tri(fcount, x1, y1, z1, x2, y2, z2, x3, y3, z3, col, band, focal, cx_p1, cy_p1)
    fcount = fcount + 1
    local slot = face_sort[fcount]
    if not slot then slot = {}; face_sort[fcount] = slot end
    slot.z = (z1 + z2 + z3) * 0.3333
    slot.z1, slot.z2, slot.z3 = z1, z2, z3
    slot.x1 = floor(cx_p1 + (x1 / z1) * focal + 0.5)
    slot.y1 = floor(cy_p1 + (y1 / z1) * focal + 0.5)
    slot.x2 = floor(cx_p1 + (x2 / z2) * focal + 0.5)
    slot.y2 = floor(cy_p1 + (y2 / z2) * focal + 0.5)
    slot.x3 = floor(cx_p1 + (x3 / z3) * focal + 0.5)
    slot.y3 = floor(cy_p1 + (y3 / z3) * focal + 0.5)
    slot.col = col
    slot.band = band
    return fcount
end

local function clip_tri_near(fcount, x1, y1, z1, x2, y2, z2, x3, y3, z3, col, band, focal, cx_p1, cy_p1)
    local nz = ctrl.NEAR_Z
    local i1, i2, i3 = (z1 >= nz), (z2 >= nz), (z3 >= nz)
    local inside = (i1 and 1 or 0) + (i2 and 1 or 0) + (i3 and 1 or 0)
    if inside == 0 then return fcount end
    if inside == 3 then
        return push_clipped_tri(fcount, x1, y1, z1, x2, y2, z2, x3, y3, z3, col, band, focal, cx_p1, cy_p1)
    end
    if inside == 1 then
        if i2 then x1,y1,z1, x2,y2,z2, x3,y3,z3 = x2,y2,z2, x3,y3,z3, x1,y1,z1
        elseif i3 then x1,y1,z1, x2,y2,z2, x3,y3,z3 = x3,y3,z3, x1,y1,z1, x2,y2,z2 end
        local t2 = (nz - z1) / (z2 - z1)
        local ax, ay = x1 + (x2 - x1) * t2, y1 + (y2 - y1) * t2
        local t3 = (nz - z1) / (z3 - z1)
        local bx, by = x1 + (x3 - x1) * t3, y1 + (y3 - y1) * t3
        return push_clipped_tri(fcount, x1, y1, z1, ax, ay, nz, bx, by, nz, col, band, focal, cx_p1, cy_p1)
    else
        if not i1 then x1,y1,z1, x2,y2,z2, x3,y3,z3 = x2,y2,z2, x3,y3,z3, x1,y1,z1
        elseif not i2 then x1,y1,z1, x2,y2,z2, x3,y3,z3 = x3,y3,z3, x1,y1,z1, x2,y2,z2 end
        local t1 = (nz - z1) / (z3 - z1)
        local ax, ay = x1 + (x3 - x1) * t1, y1 + (y3 - y1) * t1
        local t2 = (nz - z2) / (z3 - z2)
        local bx, by = x2 + (x3 - x2) * t2, y2 + (y3 - y2) * t2
        fcount = push_clipped_tri(fcount, x1, y1, z1, x2, y2, z2, bx, by, nz, col, band, focal, cx_p1, cy_p1)
        return push_clipped_tri(fcount, x1, y1, z1, bx, by, nz, ax, ay, nz, col, band, focal, cx_p1, cy_p1)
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

    local st_x = (state.star and state.star.x) or 0
    local st_y = (state.star and state.star.y) or 0
    local st_z = (state.star and state.star.z) or 0
    local sdx, sdy, sdz = math3d.v_norm(st_x - ox, st_y - oy, st_z - oz)
    local slx, sly, slz = math3d.dir_to_cam(state, sdx, sdy, sdz)

    local vdp = _G.vdp
    local use_hw = (vdp and vdp.draw_tri and vdp.clear_zbuffer) and (not z_min and not z_max)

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
                local band = 6
                if self_lit or override_col == pal.COL_WHITE then
                    band = 8
                else
                    local nl = sqrt(nx * nx + ny * ny + nz * nz)
                    local inv_nl = (nl > 1e-5) and (1.0 / nl) or 0.0
                    local nnx, nny, nnz = nx * inv_nl, ny * inv_nl, nz * inv_nl
                    local ndotl = nnx * slx + nny * sly + nnz * slz
                    local mx, my, mz = (x1 + x2 + x3) * 0.3333, (y1 + y2 + y3) * 0.3333, (z1 + z2 + z3) * 0.3333
                    local vl = sqrt(mx * mx + my * my + mz * mz)
                    local inv_vl = (vl > 1e-5) and (1.0 / vl) or 0.0
                    local vx, vy, vz = -mx * inv_vl, -my * inv_vl, -mz * inv_vl
                    local ndotv = max(0.0, min(1.0, nnx * vx + nny * vy + nnz * vz))
                    local rim = (1.0 - ndotv) * 0.75
                    local spec = 0.0
                    if ndotl > 0.0 then
                        local hx, hy, hz = slx + vx, sly + vy, slz + vz
                        local hl = sqrt(hx * hx + hy * hy + hz * hz)
                        if hl > 1e-5 then
                            local ndoth = max(0.0, (nnx * hx + nny * hy + nnz * hz) / hl)
                            if ndoth > 0.80 then
                                local st = (ndoth - 0.80) / 0.20
                                spec = st * st * 2.4
                            end
                        end
                    end
                    band = floor(max(0, min(8, 2.2 + max(0.0, ndotl + 0.15) * 4.2 + rim + spec)) + 0.5)
                    if not use_hw then
                        if ndotl > 0.30 then fcol = pal.highlight_col(base_col)
                        elseif ndotl < -0.10 then fcol = pal.shadow_col(base_col) end
                    end
                end
                fcount = clip_tri_near(fcount, x1, y1, z1, x2, y2, z2, x3, y3, z3, fcol, band, focal, cx_p1, cy_p1)
            end
        end
    end

    if use_hw then
        local draw_tri, draw_line_z = vdp.draw_tri, vdp.draw_line_z
        for i = 1, fcount do
            local f = face_sort[i]
            local x1, y1, x2, y2, x3, y3 = f.x1, f.y1, f.x2, f.y2, f.x3, f.y3
            if not ((x1 < min_x and x2 < min_x and x3 < min_x) or (x1 > max_x and x2 > max_x and x3 > max_x)
                 or (y1 < min_y and y2 < min_y and y3 < min_y) or (y1 > max_y and y2 > max_y and y3 > max_y)) then
                local z1s = max(0.011, f.z1 * 0.01)
                local z2s = max(0.011, f.z2 * 0.01)
                local z3s = max(0.011, f.z3 * 0.01)
                draw_tri(x1, y1, z1s, x2, y2, z2s, x3, y3, z3s, f.col, f.band, 2, 15, false)
                if draw_line_z then
                    local eb = (f.band >= 4) and min(8, f.band + 2) or max(1, f.band)
                    draw_line_z(x1, y1, z1s, x2, y2, z2s, edge_col, eb, 2)
                    draw_line_z(x2, y2, z2s, x3, y3, z3s, edge_col, eb, 2)
                    draw_line_z(x3, y3, z3s, x1, y1, z1s, edge_col, eb, 2)
                end
            end
        end
        return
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

return M
