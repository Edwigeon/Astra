-- =============================================================================
-- Astra Plane 2 (720x432) Primitives: Clipped Lines, Formatters & Distant Circles
-- =============================================================================
local load_mod = _G._astra_load_mod or require
local pal      = load_mod("data/palette.dat")
local math3d   = load_mod("core/math3d")

local M = {}

local floor, abs, min, max, sqrt = math.floor, math.abs, math.min, math.max, math.sqrt
local sin, cos, pi = math.sin, math.cos, math.pi

function M.fmt_dist(d)
    if d < 100.0 then
        return string.format("%dm", floor(d * 10.0))
    elseif d < 300.0 then
        return string.format("%.1fkm", d * 0.01)
    elseif d < 500.0 then
        return string.format("%.0fkm", (d - 300.0) * 150.0 + 3.0)
    else
        local ls = d / 500.0
        if ls >= 100.0 then return string.format("%.0fLs", ls) end
        return string.format("%.1fLs", ls)
    end
end

function M.fmt_spd(u)
    if u <= 90.0 then
        return string.format("%dm/s", floor(u * 10.0 + 0.5))
    elseif u < 150.0 then
        return string.format("%.0fkm/s", (u - 90.0) * 500.0)
    else
        return string.format("%.2fc", u / 500.0)
    end
end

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
        local both_l = (c0 % 2 == 1) and (c1 % 2 == 1)
        local both_r = (floor(c0 / 2) % 2 == 1) and (floor(c1 / 2) % 2 == 1)
        local both_t = (floor(c0 / 8) % 2 == 1) and (floor(c1 / 8) % 2 == 1)
        local both_b = (floor(c0 / 4) % 2 == 1) and (floor(c1 / 4) % 2 == 1)
        if both_l or both_r or both_t or both_b then return end

        local co = (c0 ~= 0) and c0 or c1
        local x, y = 0, 0
        local dx, dy = bx - ax, by - ay
        if floor(co / 8) % 2 == 1 then x = ax + dx * (min_y - ay) / (dy ~= 0 and dy or 1); y = min_y
        elseif floor(co / 4) % 2 == 1 then x = ax + dx * (max_y - ay) / (dy ~= 0 and dy or 1); y = max_y
        elseif floor(co / 2) % 2 == 1 then y = ay + dy * (max_x - ax) / (dx ~= 0 and dx or 1); x = max_x
        elseif co % 2 == 1 then y = ay + dy * (min_x - ax) / (dx ~= 0 and dx or 1); x = min_x end
        if co == c0 then ax, ay = x, y; c0 = outcode(ax, ay, min_x, min_y, max_x, max_y)
        else bx, by = x, y; c1 = outcode(bx, by, min_x, min_y, max_x, max_y) end
    end

    local ix0, iy0 = floor(ax + 0.5), floor(ay + 0.5)
    local ix1, iy1 = floor(bx + 0.5), floor(by + 0.5)
    local fill = _G.vdp.fill_rect

    if iy0 == iy1 then fill(min(ix0, ix1), iy0, abs(ix1 - ix0) + 1, 1, col, 2); return
    elseif ix0 == ix1 then fill(ix0, min(iy0, iy1), 1, abs(iy1 - iy0) + 1, col, 2); return end

    local dx, dy = abs(ix1 - ix0), abs(iy1 - iy0)
    local sx, sy = (ix0 < ix1) and 1 or -1, (iy0 < iy1) and 1 or -1

    if dx >= dy then
        local err, run_x, run_len, x, y = dx - dy, ix0, 1, ix0, iy0
        for _ = 1, dx do
            local e2 = 2 * err
            if e2 > -dy then err = err - dy; x = x + sx end
            if e2 < dx then
                fill(sx > 0 and run_x or (run_x - run_len + 1), y, run_len, 1, col, 2)
                err = err + dx; y = y + sy; run_x = x; run_len = 1
            else run_len = run_len + 1 end
        end
        fill(sx > 0 and run_x or (run_x - run_len + 1), y, run_len, 1, col, 2)
    else
        local err, run_y, run_len, x, y = dy - dx, iy0, 1, ix0, iy0
        for _ = 1, dy do
            local e2 = 2 * err
            if e2 > -dx then err = err - dx; y = y + sy; run_len = run_len + 1 end
            if e2 < dy then
                fill(x, sy > 0 and run_y or (run_y - run_len + 1), 1, run_len, col, 2)
                err = err + dy; x = x + sx; run_y = y; run_len = 1
            end
        end
        fill(x, sy > 0 and run_y or (run_y - run_len + 1), 1, run_len, col, 2)
    end
end

local CIRCLE_SPANS = {}
local function get_span(ir, dy)
    if ir <= 64 then
        local sp = CIRCLE_SPANS[ir]
        if not sp then
            sp = {}
            local r2 = ir * ir
            for d = -ir, ir do sp[d + ir + 1] = floor(sqrt(max(0, r2 - d * d)) + 0.5) end
            CIRCLE_SPANS[ir] = sp
        end
        return sp[dy + ir + 1]
    end
    return floor(sqrt(max(0, ir * ir - dy * dy)) + 0.5)
end

local function fill_tri_p2(x0, y0, x1, y1, x2, y2, col, step_y, fill, min_x, min_y, max_x, max_y)
    if y0 > y1 then x0, y0, x1, y1 = x1, y1, x0, y0 end
    if y1 > y2 then x1, y1, x2, y2 = x2, y2, x1, y1 end
    if y0 > y1 then x0, y0, x1, y1 = x1, y1, x0, y0 end

    local y_start = max(min_y, floor(y0 + 0.5))
    local y_end   = min(max_y, floor(y2 + 0.5))
    if y_end < y_start then return end
    if step_y > 1 then
        local off = y_start % step_y
        if off ~= 0 then y_start = y_start + (step_y - off) end
    end

    local dy02 = y2 - y0
    if abs(dy02) < 0.25 then return end
    local dy01 = y1 - y0
    local dy12 = y2 - y1

    for y = y_start, y_end, step_y do
        local fy = y + 0.5
        local xa = x0 + (x2 - x0) * ((fy - y0) / dy02)
        local xb
        if fy < y1 then
            xb = (abs(dy01) >= 0.25) and (x0 + (x1 - x0) * ((fy - y0) / dy01)) or x0
        else
            xb = (abs(dy12) >= 0.25) and (x1 + (x2 - x1) * ((fy - y1) / dy12)) or x1
        end
        if xa > xb then xa, xb = xb, xa end
        local lx = max(min_x, floor(xa + 0.5))
        local rx = min(max_x, floor(xb + 0.5))
        local bh = min(step_y, y_end - y + 1)
        if rx >= lx and bh > 0 then
            fill(lx, y, rx - lx + 1, bh, col, 2)
        end
    end
end

local function proj_ring_pair(x0, y0, z0, x1, y1, z1, focal, cx_p1, cy_p1)
    local nz = 1.0
    if z0 < nz and z1 < nz then return nil end
    if z0 < nz then
        local t = (nz - z0) / (z1 - z0)
        x0 = x0 + (x1 - x0) * t; y0 = y0 + (y1 - y0) * t; z0 = nz
    elseif z1 < nz then
        local t = (nz - z1) / (z0 - z1)
        x1 = x1 + (x0 - x1) * t; y1 = y1 + (y0 - y1) * t; z1 = nz
    end
    return (cx_p1 + (x0 / z0) * focal) * 3.0, (cy_p1 + (y0 / z0) * focal) * 3.0,
           (cx_p1 + (x1 / z1) * focal) * 3.0, (cy_p1 + (y1 / z1) * focal) * 3.0, (z0 + z1) * 0.5
end

local function draw_ring_3d_p2(state, b, r_px, col, edge_col, front_pass, focal, cx_p1, cy_p1, min_x, min_y, max_x, max_y, sdx, sdy, sdz)
    local segs = (r_px >= 60) and 36 or ((r_px >= 20) and 24 or 16)
    local n_x, n_y, n_z = b.ring_nx or 0.15, b.ring_ny or 0.96, b.ring_nz or 0.22
    local u_x, u_y, u_z = math3d.v_norm(math3d.v_cross(0, 1, 0, n_x, n_y, n_z))
    if abs(u_x) + abs(u_y) + abs(u_z) < 0.1 then u_x, u_y, u_z = 1, 0, 0 end
    local v_x, v_y, v_z = math3d.v_cross(n_x, n_y, n_z, u_x, u_y, u_z)

    local r_in1, r_out1 = b.rad * 1.30, b.rad * 1.66
    local r_in2, r_out2 = b.rad * 1.74, b.rad * 2.08
    local r_mid = b.rad * 1.69
    local r2_sh = b.rad * b.rad * 0.96
    local step = (pi * 2.0) / segs
    local sh_col = pal.shadow_col(col)
    local fill = _G.vdp.fill_rect
    local step_y = (r_px >= 180) and 2 or 1
    local nl = abs(n_x * sdx + n_y * sdy + n_z * sdz)

    local pxi1, pyi1, pzi1, pxo1, pyo1, pzo1
    local pxi2, pyi2, pzi2, pxo2, pyo2, pzo2
    local p_dx, p_dy, p_dz

    for s = 0, segs do
        local a = (s == segs) and 0 or (s * step)
        local ca, sa = cos(a), sin(a)
        local dx, dy, dz = u_x * ca + v_x * sa, u_y * ca + v_y * sa, u_z * ca + v_z * sa

        local xi1, yi1, zi1 = math3d.world_to_cam(state, b.x + dx * r_in1,  b.y + dy * r_in1,  b.z + dz * r_in1)
        local xo1, yo1, zo1 = math3d.world_to_cam(state, b.x + dx * r_out1, b.y + dy * r_out1, b.z + dz * r_out1)
        local xi2, yi2, zi2 = math3d.world_to_cam(state, b.x + dx * r_in2,  b.y + dy * r_in2,  b.z + dz * r_in2)
        local xo2, yo2, zo2 = math3d.world_to_cam(state, b.x + dx * r_out2, b.y + dy * r_out2, b.z + dz * r_out2)

        if s > 0 then
            local z_chk = (zi1 + pzi1) * 0.5
            if ((z_chk <= b.cz) == front_pass) then
                local mx = ((p_dx + dx) * 0.5) * r_mid
                local my = ((p_dy + dy) * 0.5) * r_mid
                local mz = ((p_dz + dz) * 0.5) * r_mid
                local proj = mx * sdx + my * sdy + mz * sdz
                local perp2 = (mx * mx + my * my + mz * mz) - proj * proj
                local in_shadow = (proj < 0) and (perp2 < r2_sh)

                local c1, c2
                if in_shadow then
                    c1, c2 = pal.COL_BLACK, pal.COL_BLACK
                elseif nl > 0.14 or (proj / r_mid) > -0.35 then
                    c1, c2 = col, edge_col
                else
                    c1, c2 = sh_col, col
                end

                local ax0, ay0, ax1, ay1 = proj_ring_pair(pxi1, pyi1, pzi1, xi1, yi1, zi1, focal, cx_p1, cy_p1)
                local bx0, by0, bx1, by1 = proj_ring_pair(pxo1, pyo1, pzo1, xo1, yo1, zo1, focal, cx_p1, cy_p1)
                if ax0 and bx0 then
                    fill_tri_p2(ax0, ay0, bx0, by0, bx1, by1, c1, step_y, fill, min_x, min_y, max_x, max_y)
                    fill_tri_p2(ax0, ay0, bx1, by1, ax1, ay1, c1, step_y, fill, min_x, min_y, max_x, max_y)
                end

                local cx0, cy0, cx1, cy1 = proj_ring_pair(pxi2, pyi2, pzi2, xi2, yi2, zi2, focal, cx_p1, cy_p1)
                local dx0, dy0, dx1, dy1 = proj_ring_pair(pxo2, pyo2, pzo2, xo2, yo2, zo2, focal, cx_p1, cy_p1)
                if cx0 and dx0 then
                    fill_tri_p2(cx0, cy0, dx0, dy0, dx1, dy1, c2, step_y, fill, min_x, min_y, max_x, max_y)
                    fill_tri_p2(cx0, cy0, dx1, dy1, cx1, cy1, c2, step_y, fill, min_x, min_y, max_x, max_y)
                end
            end
        end
        pxi1, pyi1, pzi1 = xi1, yi1, zi1
        pxo1, pyo1, pzo1 = xo1, yo1, zo1
        pxi2, pyi2, pzi2 = xi2, yi2, zi2
        pxo2, pyo2, pzo2 = xo2, yo2, zo2
        p_dx, p_dy, p_dz = dx, dy, dz
    end
end

-- Exact analytical terminator span solver on semicircle u in [-c, +c]
local function solve_lit_spans(c, c2, ny, slx, sly, slz, T)
    local K = T - ny * sly
    local L2 = slx * slx + slz * slz
    if L2 < 1e-6 then
        if K <= 0 then return -c, c, nil, nil end
        return nil, nil, nil, nil
    end
    local disc_v = c2 * L2 - K * K
    if disc_v <= 0 then
        if K <= 0 then return -c, c, nil, nil end
        return nil, nil, nil, nil
    end
    local sd = abs(slz) * sqrt(disc_v)
    local u1 = (K * slx - sd) / L2
    local u2 = (K * slx + sd) / L2
    if u1 > u2 then u1, u2 = u2, u1 end

    local v1 = (abs(slz) <= 1e-5) or ((u1 * slx - K) * slz >= -1e-5)
    local v2 = (abs(slz) <= 1e-5) or ((u2 * slx - K) * slz >= -1e-5)
    v1 = v1 and (u1 >= -c and u1 <= c)
    v2 = v2 and (u2 >= -c and u2 <= c)

    local fL = (-c * slx) >= K
    local fR = ( c * slx) >= K
    local fM = (-slz * c) >= K

    if v1 and v2 and abs(u2 - u1) > 1e-4 then
        if slz < 0 then return u1, u2, nil, nil
        else return -c, u1, u2, c end
    elseif v1 then
        if fR then return u1, c, nil, nil else return -c, u1, nil, nil end
    elseif v2 then
        if fR then return u2, c, nil, nil else return -c, u2, nil, nil end
    else
        if fM or fL then return -c, c, nil, nil end
        return nil, nil, nil, nil
    end
end

local function fill_u_spans(u1a, u1b, u2a, u2b, c, sx, hw, y, bh, col, fill, min_x, max_x)
    if not u1a or c < 1e-5 then return end
    local inv_c = hw / c
    local lx = max(min_x, floor(sx + u1a * inv_c + 0.5))
    local rx = min(max_x, floor(sx + u1b * inv_c + 0.5))
    if rx >= lx then fill(lx, y, rx - lx + 1, bh, col, 2) end
    if u2a then
        local lx2 = max(min_x, floor(sx + u2a * inv_c + 0.5))
        local rx2 = min(max_x, floor(sx + u2b * inv_c + 0.5))
        if rx2 >= lx2 then fill(lx2, y, rx2 - lx2 + 1, bh, col, 2) end
    end
end

local function fill_u_spans_dither(u1a, u1b, u2a, u2b, c, sx, hw, y, bh, col, op, fill_d, min_x, max_x)
    if not u1a or c < 1e-5 then return end
    local inv_c = hw / c
    local lx = max(min_x, floor(sx + u1a * inv_c + 0.5))
    local rx = min(max_x, floor(sx + u1b * inv_c + 0.5))
    if rx >= lx then fill_d(lx, y, rx - lx + 1, bh, col, op, 2) end
    if u2a then
        local lx2 = max(min_x, floor(sx + u2a * inv_c + 0.5))
        local rx2 = min(max_x, floor(sx + u2b * inv_c + 0.5))
        if rx2 >= lx2 then fill_d(lx2, y, rx2 - lx2 + 1, bh, col, op, 2) end
    end
end

local function fill_1x1_clipped(fa, fb, la, lb, c, sx, hw, y, bh, col, fill, min_x, max_x)
    if not fa or not la or c < 1e-5 then return end
    local ua = max(fa, la)
    local ub = min(fb, lb)
    if ub > ua then
        local inv_c = hw / c
        local lx = max(min_x, floor(sx + ua * inv_c + 0.5))
        local rx = min(max_x, floor(sx + ub * inv_c + 0.5))
        if rx >= lx then fill(lx, y, rx - lx + 1, bh, col, 2) end
    end
end

local function fill_2x2_clipped(fa, fb, fc, fd, la, lb, lc, ld, c, sx, hw, y, bh, col, fill, min_x, max_x)
    if not fa or not la then return end
    fill_1x1_clipped(fa, fb, la, lb, c, sx, hw, y, bh, col, fill, min_x, max_x)
    if lc then fill_1x1_clipped(fa, fb, lc, ld, c, sx, hw, y, bh, col, fill, min_x, max_x) end
    if fc then
        fill_1x1_clipped(fc, fd, la, lb, c, sx, hw, y, bh, col, fill, min_x, max_x)
        if lc then fill_1x1_clipped(fc, fd, lc, ld, c, sx, hw, y, bh, col, fill, min_x, max_x) end
    end
end

local VRAM_TEX = {}
local LAST_3D_STATUS = "INIT"

function M.get_3d_status()
    return LAST_3D_STATUS
end

local function get_vram_tex(key, png_name)
    local cached = VRAM_TEX[key]
    if cached ~= nil then return cached or nil end
    local vdp = _G.vdp
    if not vdp then LAST_3D_STATUS = "NO_VDP"; VRAM_TEX[key] = false; return nil end
    if not vdp.load_texture then LAST_3D_STATUS = "NO_LOADTEX"; VRAM_TEX[key] = false; return nil end
    if not vdp.draw_tri_tex then LAST_3D_STATUS = "NO_TRITEX"; VRAM_TEX[key] = false; return nil end
    if not vdp.clear_zbuffer then LAST_3D_STATUS = "NO_ZBUF"; VRAM_TEX[key] = false; return nil end

    local fs = _G.fs
    local try_paths = {}
    local function add_candidate(p)
        if p and p:find("://", 1, true) then
            try_paths[#try_paths + 1] = p
        end
    end

    if _G._astra_base_dir then
        add_candidate(_G._astra_base_dir .. "assets/textures/" .. png_name)
    end
    add_candidate("cart://assets/textures/" .. png_name)
    add_candidate("user://Astra/assets/textures/" .. png_name)
    add_candidate("user://astra/assets/textures/" .. png_name)
    add_candidate("user://Desktop/Astra/assets/textures/" .. png_name)
    add_candidate("user://Desktop/astra/assets/textures/" .. png_name)
    add_candidate("user://assets/textures/" .. png_name)
    add_candidate("rom://astra/assets/textures/" .. png_name)

    if fs and fs.list then
        local ok_l, entries = pcall(fs.list, "user://")
        if ok_l and type(entries) == "table" then
            for _, entry in ipairs(entries) do
                local name = type(entry) == "table" and (entry.name or entry.path) or tostring(entry)
                name = name:gsub("/$", "")
                if name ~= "" and name ~= "." and name ~= ".." then
                    add_candidate("user://" .. name .. "/assets/textures/" .. png_name)
                end
            end
        end
    end

    local last_err = "NOT_FOUND"
    for _, p in ipairs(try_paths) do
        if not (fs and fs.exists) or fs.exists(p) then
            local ok, tid, err = pcall(vdp.load_texture, p)
            if ok and tid then
                VRAM_TEX[key] = tid
                LAST_3D_STATUS = "OK:" .. tostring(tid)
                return tid
            end
            last_err = tostring(err or tid or "nil")
        end
    end
    LAST_3D_STATUS = "ERR:" .. last_err:sub(1, 18)
    VRAM_TEX[key] = false
    return nil
end

local Z_SCALE = 0.01
local SP_X, SP_Y, SP_Z, SP_U, SP_V = {}, {}, {}, {}, {}

local function emit_tri_tex_clipped(x0, y0, z0, u0, v0, x1, y1, z1, u1, v1, x2, y2, z2, u2, v2, tex_id, band, focal, cx_p1, cy_p1, draw_tri_tex)
    local nz = 1.0
    local i0, i1, i2 = (z0 >= nz), (z1 >= nz), (z2 >= nz)
    local inside = (i0 and 1 or 0) + (i1 and 1 or 0) + (i2 and 1 or 0)
    if inside == 0 then return end
    if inside == 3 then
        draw_tri_tex(
            cx_p1 + (x0 / z0) * focal, cy_p1 + (y0 / z0) * focal, max(0.011, z0 * Z_SCALE), u0, v0,
            cx_p1 + (x1 / z1) * focal, cy_p1 + (y1 / z1) * focal, max(0.011, z1 * Z_SCALE), u1, v1,
            cx_p1 + (x2 / z2) * focal, cy_p1 + (y2 / z2) * focal, max(0.011, z2 * Z_SCALE), u2, v2,
            tex_id, band, 1, 15, false, false
        )
        return
    end
    if inside == 1 then
        if i1 then
            x0,y0,z0,u0,v0, x1,y1,z1,u1,v1, x2,y2,z2,u2,v2 = x1,y1,z1,u1,v1, x2,y2,z2,u2,v2, x0,y0,z0,u0,v0
        elseif i2 then
            x0,y0,z0,u0,v0, x1,y1,z1,u1,v1, x2,y2,z2,u2,v2 = x2,y2,z2,u2,v2, x0,y0,z0,u0,v0, x1,y1,z1,u1,v1
        end
        local t1 = (nz - z0) / (z1 - z0)
        local ax, ay, au, av = x0 + (x1 - x0) * t1, y0 + (y1 - y0) * t1, u0 + (u1 - u0) * t1, v0 + (v1 - v0) * t1
        local t2 = (nz - z0) / (z2 - z0)
        local bx, by, bu, bv = x0 + (x2 - x0) * t2, y0 + (y2 - y0) * t2, u0 + (u2 - u0) * t2, v0 + (v2 - v0) * t2
        local zb_nz = max(0.011, nz * Z_SCALE)
        draw_tri_tex(
            cx_p1 + (x0 / z0) * focal, cy_p1 + (y0 / z0) * focal, max(0.011, z0 * Z_SCALE), u0, v0,
            cx_p1 + ax * focal,        cy_p1 + ay * focal,        zb_nz,                      au, av,
            cx_p1 + bx * focal,        cy_p1 + by * focal,        zb_nz,                      bu, bv,
            tex_id, band, 1, 15, false, false
        )
    else
        if not i0 then
            x0,y0,z0,u0,v0, x1,y1,z1,u1,v1, x2,y2,z2,u2,v2 = x1,y1,z1,u1,v1, x2,y2,z2,u2,v2, x0,y0,z0,u0,v0
        elseif not i1 then
            x0,y0,z0,u0,v0, x1,y1,z1,u1,v1, x2,y2,z2,u2,v2 = x2,y2,z2,u2,v2, x0,y0,z0,u0,v0, x1,y1,z1,u1,v1
        end
        local t0 = (nz - z0) / (z2 - z0)
        local ax, ay, au, av = x0 + (x2 - x0) * t0, y0 + (y2 - y0) * t0, u0 + (u2 - u0) * t0, v0 + (v2 - v0) * t0
        local t1 = (nz - z1) / (z2 - z1)
        local bx, by, bu, bv = x1 + (x2 - x1) * t1, y1 + (y2 - y1) * t1, u1 + (u2 - u1) * t1, v1 + (v2 - v1) * t1
        local sx0, sy0, zb0 = cx_p1 + (x0 / z0) * focal, cy_p1 + (y0 / z0) * focal, max(0.011, z0 * Z_SCALE)
        local sx1, sy1, zb1 = cx_p1 + (x1 / z1) * focal, cy_p1 + (y1 / z1) * focal, max(0.011, z1 * Z_SCALE)
        local sax, say = cx_p1 + ax * focal, cy_p1 + ay * focal
        local sbx, sby = cx_p1 + bx * focal, cy_p1 + by * focal
        local zb_nz = max(0.011, nz * Z_SCALE)
        draw_tri_tex(sx0, sy0, zb0, u0, v0, sx1, sy1, zb1, u1, v1, sbx, sby, zb_nz, bu, bv, tex_id, band, 1, 15, false, false)
        draw_tri_tex(sx0, sy0, zb0, u0, v0, sbx, sby, zb_nz, bu, bv, sax, say, zb_nz, au, av, tex_id, band, 1, 15, false, false)
    end
end

local function draw_ring_3d_tex(state, b, r_px, focal, cx_p1, cy_p1, sdx, sdy, sdz, ring_tex)
    local draw_tri_tex = _G.vdp.draw_tri_tex
    local segs = (r_px >= 60) and 32 or ((r_px >= 20) and 22 or 14)
    local n_x, n_y, n_z = b.ring_nx or 0.15, b.ring_ny or 0.96, b.ring_nz or 0.22
    local u_x, u_y, u_z = math3d.v_norm(math3d.v_cross(0, 1, 0, n_x, n_y, n_z))
    if abs(u_x) + abs(u_y) + abs(u_z) < 0.1 then u_x, u_y, u_z = 1, 0, 0 end
    local v_x, v_y, v_z = math3d.v_cross(n_x, n_y, n_z, u_x, u_y, u_z)

    local r_in, r_out = b.rad * 1.30, b.rad * 2.08
    local r_mid = b.rad * 1.69
    local r2_sh = b.rad * b.rad * 0.96
    local step = (pi * 2.0) / segs
    local nl = abs(n_x * sdx + n_y * sdy + n_z * sdz)

    local pxi, pyi, pzi, pxo, pyo, pzo
    local p_dx, p_dy, p_dz

    for s = 0, segs do
        local a = (s == segs) and 0 or (s * step)
        local ca, sa = cos(a), sin(a)
        local dx, dy, dz = u_x * ca + v_x * sa, u_y * ca + v_y * sa, u_z * ca + v_z * sa

        local xi, yi, zi = math3d.world_to_cam(state, b.x + dx * r_in,  b.y + dy * r_in,  b.z + dz * r_in)
        local xo, yo, zo = math3d.world_to_cam(state, b.x + dx * r_out, b.y + dy * r_out, b.z + dz * r_out)

        if s > 0 and (zi >= 1.0 or zo >= 1.0 or pzi >= 1.0 or pzo >= 1.0) then
            local mx = ((p_dx + dx) * 0.5) * r_mid
            local my = ((p_dy + dy) * 0.5) * r_mid
            local mz = ((p_dz + dz) * 0.5) * r_mid
            local proj = mx * sdx + my * sdy + mz * sdz
            local perp2 = (mx * mx + my * my + mz * mz) - proj * proj
            local in_shadow = (proj < 0) and (perp2 < r2_sh)
            local band = in_shadow and 0 or ((nl > 0.14 or (proj / r_mid) > -0.35) and 5 or 3)

            emit_tri_tex_clipped(pxi, pyi, pzi, 0.0, 0.0, pxo, pyo, pzo, 1.0, 0.0, xo, yo, zo, 1.0, 1.0, ring_tex, band, focal, cx_p1, cy_p1, draw_tri_tex)
            emit_tri_tex_clipped(pxi, pyi, pzi, 0.0, 0.0, xo, yo, zo, 1.0, 1.0, xi, yi, zi, 0.0, 1.0, ring_tex, band, focal, cx_p1, cy_p1, draw_tri_tex)
        end
        pxi, pyi, pzi = xi, yi, zi
        pxo, pyo, pzo = xo, yo, zo
        p_dx, p_dy, p_dz = dx, dy, dz
    end
end

local function draw_planet_3d_tex(state, b, focal, cx_p1, cy_p1, ax_w, ay_w, az_w, slx, sly, slz, tex_id, lon_segs, lat_segs)
    local draw_tri_tex = _G.vdp.draw_tri_tex
    local u_x, u_y, u_z = math3d.v_norm(math3d.v_cross(0, 1, 0, ax_w, ay_w, az_w))
    if abs(u_x) + abs(u_y) + abs(u_z) < 0.1 then u_x, u_y, u_z = 1, 0, 0 end
    local v_x, v_y, v_z = math3d.v_cross(ax_w, ay_w, az_w, u_x, u_y, u_z)

    local spin = (state.time or 0) * 0.06 + (b.rad or 0)
    local rad = b.rad
    local stride = lon_segs + 1
    local idx = 1
    local bcx, bcy, bcz = b.cx_o, b.cy_o, b.cz
    local rrx, rry, rrz = state.rx, state.ry, state.rz
    local uux, uuy, uuz = state.ux, state.uy, state.uz
    local ffx, ffy, ffz = state.fx, state.fy, state.fz

    for j = 0, lat_segs do
        local v = j / lat_segs
        local lat = (v - 0.5) * pi
        local clat, slat = cos(lat), sin(lat)
        local srad = slat * rad
        local ax_s, ay_s, az_s = ax_w * srad, ay_w * srad, az_w * srad
        local r_lat = clat * rad
        for i = 0, lon_segs do
            local u = i / lon_segs
            local lon = u * pi * 2.0 + spin
            local clon, slon = cos(lon), sin(lon)
            local wx = (u_x * clon + v_x * slon) * r_lat + ax_s
            local wy = (u_y * clon + v_y * slon) * r_lat + ay_s
            local wz = (u_z * clon + v_z * slon) * r_lat + az_s
            SP_X[idx] = bcx + wx * rrx + wy * rry + wz * rrz
            SP_Y[idx] = bcy + wx * uux + wy * uuy + wz * uuz
            SP_Z[idx] = bcz + wx * ffx + wy * ffy + wz * ffz
            SP_U[idx], SP_V[idx] = u, v
            idx = idx + 1
        end
    end

    local function emit_tri(ia, ib, ic)
        local x0, y0, z0 = SP_X[ia], SP_Y[ia], SP_Z[ia]
        local x1, y1, z1 = SP_X[ib], SP_Y[ib], SP_Z[ib]
        local x2, y2, z2 = SP_X[ic], SP_Y[ic], SP_Z[ic]
        if z0 < 1.0 and z1 < 1.0 and z2 < 1.0 then return end
        local e1x, e1y, e1z = x1 - x0, y1 - y0, z1 - z0
        local e2x, e2y, e2z = x2 - x0, y2 - y0, z2 - z0
        local nx = e1y * e2z - e1z * e2y
        local ny = e1z * e2x - e1x * e2z
        local nz = e1x * e2y - e1y * e2x
        if (nx * x0 + ny * y0 + nz * z0) < 0 then
            local nl = sqrt(nx * nx + ny * ny + nz * nz)
            local ndotl = (nl > 1e-5) and ((nx * slx + ny * sly + nz * slz) / nl) or 0
            local band = floor(max(0, min(8, 3.6 + ndotl * 4.4)) + 0.5)
            emit_tri_tex_clipped(
                x0, y0, z0, SP_U[ia], SP_V[ia],
                x1, y1, z1, SP_U[ib], SP_V[ib],
                x2, y2, z2, SP_U[ic], SP_V[ic],
                tex_id, band, focal, cx_p1, cy_p1, draw_tri_tex
            )
        end
    end

    for j = 0, lat_segs - 1 do
        local row0 = j * stride + 1
        local row1 = (j + 1) * stride + 1
        for i = 0, lon_segs - 1 do
            local p00, p10 = row0 + i, row0 + i + 1
            local p01, p11 = row1 + i, row1 + i + 1
            if j > 0 then emit_tri(p00, p11, p10) end
            if j < lat_segs - 1 then emit_tri(p00, p01, p11) end
        end
    end
    return true
end

function M.draw_distant_bodies_p2(state, cx, cy, cw, view_h, focal, cx_p1, cy_p1)
    local list = state.dist_circles
    if not list or #list == 0 then return end
    local vdp = _G.vdp
    local fill, draw_rect, fill_d = vdp.fill_rect, vdp.draw_rect, vdp.fill_rect_dither
    local min_x, min_y = cx + 2, cy + 2
    local max_x, max_y = cx + cw - 3, cy + view_h - 3
    local hw_3d = (vdp.draw_tri_tex and vdp.clear_zbuffer and vdp.load_texture) and true or false

    for i = 1, #list do
        local b = list[i]
        local cz_eff = max(b.rad * 0.15, b.cz)
        local sx = floor((cx_p1 + (b.cx_o / cz_eff) * focal) * 3.0 + 0.5)
        local sy = floor((cy_p1 + (b.cy_o / cz_eff) * focal) * 3.0 + 0.5)
        local d_eff = b.dist or max(b.rad * 1.05, b.cz)
        local app_d = (d_eff > b.rad * 1.02) and sqrt(d_eff * d_eff - b.rad * b.rad) or (b.rad * 0.20)
        local r_p1 = (b.rad / max(1.0, app_d)) * focal
        local r_raw = r_p1 * 3.0
        local ir = max(2, min(1200, floor(r_raw + 0.5)))

        if sx + ir * 2 >= min_x and sx - ir * 2 <= max_x and sy + ir >= min_y and sy - ir <= max_y then
            local base_col = b.col or pal.COL_AZURE_1
            local hi_col, sh_col = pal.highlight_col(base_col), pal.shadow_col(base_col)
            local rim_col = b.edge or pal.COL_CYAN
            local step_y = (ir > 240) and 3 or ((ir > 120) and 2 or 1)
            local y0 = max(min_y, sy - ir)
            local y1 = min(max_y, sy + ir)
            if step_y > 1 then
                local off = (y0 - (sy - ir)) % step_y
                if off ~= 0 then y0 = y0 - off end
            end

            if b.self_lit then
                local core_r = max(1, floor(ir * 0.62))
                for y = y0, y1, step_y do
                    local dy = max(-ir, min(ir, y - sy))
                    local hw = get_span(ir, dy)
                    local lx, rx = max(min_x, sx - hw), min(max_x, sx + hw)
                    local bh = min(step_y, y1 - y + 1)
                    if rx >= lx and bh > 0 then
                        fill(lx, y, rx - lx + 1, bh, base_col, 2)
                        if abs(dy) <= core_r then
                            local chw = get_span(core_r, dy)
                            local clx, crx = max(min_x, sx - chw), min(max_x, sx + chw)
                            if crx >= clx then fill(clx, y, crx - clx + 1, bh, pal.COL_WHITE, 2) end
                        end
                    end
                end
            else
                local st_x = (state.star and state.star.x) or 0
                local st_y = (state.star and state.star.y) or 0
                local st_z = (state.star and state.star.z) or 0
                local sdx, sdy, sdz = math3d.v_norm(st_x - b.x, st_y - b.y, st_z - b.z)
                local slx, sly, slz = math3d.dir_to_cam(state, sdx, sdy, sdz)
                local band_seed = floor((b.rad or 200) % 11)
                local ptype = b.pal_idx or 1
                local is_gas = (ptype == 4 or ptype == 5)

                local ax_w, ay_w, az_w
                if b.has_ring then
                    ax_w, ay_w, az_w = b.ring_nx or 0.15, b.ring_ny or 0.96, b.ring_nz or 0.22
                else
                    local tilt = (band_seed - 5) * 0.045
                    ax_w, ay_w, az_w = math3d.v_norm(tilt, 0.98, tilt * 0.5)
                end

                local sys = _G.sys
                local cyc_rem = (sys and sys.cycles_remaining) and sys.cycles_remaining() or 600000
                local ring_tex = (hw_3d and b.has_ring and r_p1 >= 1.8 and cyc_rem > 100000) and get_vram_tex("ring_band", "ring_band.png") or nil
                local pl_tex = (hw_3d and r_p1 >= 1.2 and cyc_rem > 85000) and get_vram_tex("planet_eq_" .. tostring(ptype), "planet_eq_" .. tostring(ptype) .. ".png") or nil

                local drew_3d = false
                if pl_tex then
                    local lon_s, lat_s
                    if cyc_rem < 160000 then
                        lon_s, lat_s = 8, 4
                    elseif r_p1 >= 14.0 then
                        lon_s, lat_s = 12, 8
                    elseif r_p1 >= 5.0 then
                        lon_s, lat_s = 10, 6
                    else
                        lon_s, lat_s = 8, 4
                    end
                    drew_3d = draw_planet_3d_tex(state, b, focal, cx_p1, cy_p1, ax_w, ay_w, az_w, slx, sly, slz, pl_tex, lon_s, lat_s)
                end

                if ring_tex and drew_3d then
                    draw_ring_3d_tex(state, b, ir, focal, cx_p1, cy_p1, sdx, sdy, sdz, ring_tex)
                elseif not drew_3d then
                    if b.has_ring and ir >= 5 then
                        draw_ring_3d_p2(state, b, ir, pal.COL_SILVER, rim_col, false, focal, cx_p1, cy_p1, min_x, min_y, max_x, max_y, sdx, sdy, sdz)
                    end
                    local pax, pay, paz = math3d.dir_to_cam(state, ax_w, ay_w, az_w)
                    for y = y0, y1, step_y do
                        local dy = max(-ir, min(ir, y - sy))
                        local ny = dy / max(1.0, r_raw)
                        local c2 = max(0.0, 1.0 - ny * ny)
                        local c = sqrt(c2)
                        local hw = get_span(ir, dy)
                        local bh = min(step_y, y1 - y + 1)
                        if hw >= 1 and bh > 0 then
                            local x_l, x_r = max(min_x, sx - hw), min(max_x, sx + hw)
                            if x_r >= x_l then
                                if r_p1 < 1.2 then
                                    fill(x_l, y, x_r - x_l + 1, bh, (slz > -0.2) and base_col or sh_col, 2)
                                    if dy == 0 and sx >= min_x and sx <= max_x then
                                        fill(sx, y, 1, 1, rim_col, 2)
                                    end
                                else
                                    fill(x_l, y, x_r - x_l + 1, bh, pal.COL_BLACK, 2)
                                    local s1a, s1b, s2a, s2b = solve_lit_spans(c, c2, ny, slx, sly, slz, -0.18)
                                    fill_u_spans(s1a, s1b, s2a, s2b, c, sx, hw, y, bh, sh_col, fill, min_x, max_x)
                                    local m1a, m1b, m2a, m2b = solve_lit_spans(c, c2, ny, slx, sly, slz, 0.06)
                                    fill_u_spans(m1a, m1b, m2a, m2b, c, sx, hw, y, bh, base_col, fill, min_x, max_x)
                                    local h1a, h1b, h2a, h2b = solve_lit_spans(c, c2, ny, slx, sly, slz, 0.42)
                                    fill_u_spans(h1a, h1b, h2a, h2b, c, sx, hw, y, bh, hi_col, fill, min_x, max_x)
                                    if ir >= 8 and m1a then
                                        local n1a, n1b, n2a, n2b = solve_lit_spans(c, c2, ny,  pax,  pay,  paz, 0.24)
                                        local b1a, b1b, b2a, b2b = solve_lit_spans(c, c2, ny, -pax, -pay, -paz, 0.24)
                                        fill_2x2_clipped(n1a, n1b, n2a, n2b, m1a, m1b, m2a, m2b, c, sx, hw, y, bh, hi_col, fill, min_x, max_x)
                                        fill_2x2_clipped(b1a, b1b, b2a, b2b, m1a, m1b, m2a, m2b, c, sx, hw, y, bh, hi_col, fill, min_x, max_x)
                                        if ir >= 14 and is_gas then
                                            local g1a, g1b, g2a, g2b = solve_lit_spans(c, c2, ny,  pax,  pay,  paz, 0.54)
                                            local k1a, k1b, k2a, k2b = solve_lit_spans(c, c2, ny, -pax, -pay, -paz, 0.54)
                                            fill_2x2_clipped(g1a, g1b, g2a, g2b, m1a, m1b, m2a, m2b, c, sx, hw, y, bh, base_col, fill, min_x, max_x)
                                            fill_2x2_clipped(k1a, k1b, k2a, k2b, m1a, m1b, m2a, m2b, c, sx, hw, y, bh, base_col, fill, min_x, max_x)
                                        end
                                        if ir >= 10 then
                                            local pn1, pn2, pn3, pn4 = solve_lit_spans(c, c2, ny,  pax,  pay,  paz, 0.84)
                                            local ps1, ps2, ps3, ps4 = solve_lit_spans(c, c2, ny, -pax, -pay, -paz, 0.84)
                                            fill_2x2_clipped(pn1, pn2, pn3, pn4, m1a, m1b, m2a, m2b, c, sx, hw, y, bh, pal.COL_SILVER, fill, min_x, max_x)
                                            fill_2x2_clipped(ps1, ps2, ps3, ps4, m1a, m1b, m2a, m2b, c, sx, hw, y, bh, pal.COL_SILVER, fill, min_x, max_x)
                                        end
                                    end
                                    if fill_d and ir >= 16 then
                                        local p1a, p1b, p2a, p2b = solve_lit_spans(c, c2, ny, -slx, -sly, -slz, -0.02)
                                        fill_u_spans_dither(p1a, p1b, p2a, p2b, c, sx, hw, y, bh, pal.COL_BLACK, 7, fill_d, min_x, max_x)
                                        local u1a, u1b, u2a, u2b = solve_lit_spans(c, c2, ny, -slx, -sly, -slz, 0.18)
                                        fill_u_spans(u1a, u1b, u2a, u2b, c, sx, hw, y, bh, pal.COL_BLACK, fill, min_x, max_x)
                                    end
                                    if (-c * slx + ny * sly) > 0.02 and (sx - hw) >= min_x and (sx - hw) <= max_x then
                                        fill(sx - hw, y, 1, bh, rim_col, 2)
                                    end
                                    if (c * slx + ny * sly) > 0.02 and (sx + hw) >= min_x and (sx + hw) <= max_x then
                                        fill(sx + hw, y, 1, bh, rim_col, 2)
                                    end
                                end
                            end
                        end
                    end
                    if b.has_ring and ir >= 5 then
                        draw_ring_3d_p2(state, b, ir, pal.COL_SILVER, rim_col, true, focal, cx_p1, cy_p1, min_x, min_y, max_x, max_y, sdx, sdy, sdz)
                    end
                end

                -- Surface City / Port Beacon projected onto planet sphere
                if b.ports and ir >= 10 then
                    for _, pt in ipairs(b.ports) do
                        local ptx, pty, ptz = math3d.world_to_cam(state, pt.x, pt.y, pt.z)
                        if ptz > 1.0 then
                            local psx = floor((cx_p1 + (ptx / ptz) * focal) * 3.0 + 0.5)
                            local psy = floor((cy_p1 + (pty / ptz) * focal) * 3.0 + 0.5)
                            if psx >= min_x + 3 and psx <= max_x - 3 and psy >= min_y + 3 and psy <= max_y - 3 then
                                local near_side = (ptz <= b.cz)
                                if near_side then
                                    draw_rect(psx - 3, psy - 3, 6, 6, pal.COL_GOLD, 2)
                                    fill(psx, psy, 1, 1, pal.COL_WHITE, 2)
                                else
                                    draw_rect(psx - 2, psy - 2, 4, 4, pal.COL_SLATE_3, 2)
                                end
                            end
                        end
                    end
                end
            end
        end
    end
end

function M.draw_far_beacons_p2(state, cx, cy, cw, view_h, focal, cx_p1, cy_p1)
    local beacons = state.far_beacons
    if not beacons or #beacons == 0 then return end
    local vdp = _G.vdp
    local fill, draw_rect = vdp.fill_rect, vdp.draw_rect
    local min_x, min_y = cx + 8, cy + 8
    local max_x, max_y = cx + cw - 10, cy + view_h - 6

    for i = 1, #beacons do
        local b = beacons[i]
        local sx = floor((cx_p1 + (b.cx_o / b.cz) * focal) * 3.0 + 0.5)
        local sy = floor((cy_p1 + (b.cy_o / b.cz) * focal) * 3.0 + 0.5)
        if sx >= min_x and sx <= max_x and sy >= min_y and sy <= max_y then
            if b.kind == "star" then
                fill(sx - 2, sy, 5, 1, pal.COL_WHITE, 2)
                fill(sx, sy - 2, 1, 5, pal.COL_WHITE, 2)
                fill(sx - 1, sy - 1, 3, 3, b.col or pal.COL_GOLD, 2)
            elseif b.kind == "station" then
                draw_rect(sx - 2, sy - 2, 5, 5, pal.COL_CYAN, 2)
                fill(sx, sy, 1, 1, pal.COL_WHITE, 2)
            elseif b.kind == "ship" then
                fill(sx - 1, sy - 1, 2, 2, b.col or pal.COL_CRIMSON_3, 2)
            else
                fill(sx - 1, sy - 1, 3, 3, b.col or pal.COL_CYAN, 2)
                fill(sx, sy, 1, 1, pal.COL_WHITE, 2)
            end
        end
    end
end

return M
