-- =============================================================================
-- Astra Plane 1 (240x144) Hardware 3D Textured Planet & Ring Renderer
-- =============================================================================
local load_mod = _G._astra_load_mod or require
local pal      = load_mod("data/palette.dat")
local math3d   = load_mod("core/math3d")
local lighting = load_mod("render/lighting")

local M = {}

local floor, abs, min, max, sqrt = math.floor, math.abs, math.min, math.max, math.sqrt
local sin, cos, pi = math.sin, math.cos, math.pi

local VRAM_TEX = {}
local LAST_3D_STATUS = "INIT"

function M.get_3d_status()
    return LAST_3D_STATUS
end

function M.free_textures()
    local vdp = _G.vdp
    if vdp and vdp.free_texture then
        for _, tid in pairs(VRAM_TEX) do
            if type(tid) == "number" then
                pcall(vdp.free_texture, tid)
            end
        end
    end
    VRAM_TEX = {}
    LAST_3D_STATUS = "UNLOADED"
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
local SP_X, SP_Y, SP_Z, SP_U, SP_V, SP_L = {}, {}, {}, {}, {}, {}
local SP_SX, SP_SY, SP_SZB, SP_IN = {}, {}, {}, {}

local function z_map(z)
    local zs = z * Z_SCALE
    if zs < 0.011 then return 0.011 end
    if zs > 500000.0 then return 500000.0 end
    return zs
end

local VP_X0, VP_Y0, VP_X1, VP_Y1 = 0, 0, 719, 431

local function emit_tri_tex_clipped(x0, y0, z0, u0, v0, x1, y1, z1, u1, v1, x2, y2, z2, u2, v2, tex_id, band, op, focal, cx_p1, cy_p1, draw_tri_tex, wrap_uv)
    local nz = 1.0
    local wrap = wrap_uv == true
    local i0, i1, i2 = (z0 >= nz), (z1 >= nz), (z2 >= nz)
    local inside = (i0 and 1 or 0) + (i1 and 1 or 0) + (i2 and 1 or 0)
    if inside == 0 then return end
    if inside == 3 then
        local sx0, sy0 = cx_p1 + (x0 / z0) * focal, cy_p1 + (y0 / z0) * focal
        local sx1, sy1 = cx_p1 + (x1 / z1) * focal, cy_p1 + (y1 / z1) * focal
        local sx2, sy2 = cx_p1 + (x2 / z2) * focal, cy_p1 + (y2 / z2) * focal
        if (sx0 < VP_X0 and sx1 < VP_X0 and sx2 < VP_X0) or (sx0 > VP_X1 and sx1 > VP_X1 and sx2 > VP_X1) or
           (sy0 < VP_Y0 and sy1 < VP_Y0 and sy2 < VP_Y0) or (sy0 > VP_Y1 and sy1 > VP_Y1 and sy2 > VP_Y1) then
            return
        end
        draw_tri_tex(
            sx0, sy0, z_map(z0), u0, v0,
            sx1, sy1, z_map(z1), u1, v1,
            sx2, sy2, z_map(z2), u2, v2,
            tex_id, band, 2, op, wrap, false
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
        local sx0, sy0 = cx_p1 + (x0 / z0) * focal, cy_p1 + (y0 / z0) * focal
        local sax, say = cx_p1 + ax * focal, cy_p1 + ay * focal
        local sbx, sby = cx_p1 + bx * focal, cy_p1 + by * focal
        local zb_nz = z_map(nz)
        draw_tri_tex(
            sx0, sy0, z_map(z0), u0, v0,
            sax, say, zb_nz,     au, av,
            sbx, sby, zb_nz,     bu, bv,
            tex_id, band, 2, op, wrap, false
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
        local sx0, sy0, zb0 = cx_p1 + (x0 / z0) * focal, cy_p1 + (y0 / z0) * focal, z_map(z0)
        local sx1, sy1, zb1 = cx_p1 + (x1 / z1) * focal, cy_p1 + (y1 / z1) * focal, z_map(z1)
        local sax, say = cx_p1 + ax * focal, cy_p1 + ay * focal
        local sbx, sby = cx_p1 + bx * focal, cy_p1 + by * focal
        local zb_nz = z_map(nz)
        draw_tri_tex(sx0, sy0, zb0, u0, v0, sx1, sy1, zb1, u1, v1, sbx, sby, zb_nz, bu, bv, tex_id, band, 2, op, wrap, false)
        draw_tri_tex(sx0, sy0, zb0, u0, v0, sbx, sby, zb_nz, bu, bv, sax, say, zb_nz, au, av, tex_id, band, 2, op, wrap, false)
    end
end

-- Screen-space 4x4 Bayer shadow dither over a single textured ring triangle that straddles
-- the planetary/lunar shadow boundary. Preserves Cassini gap (u in [0.435, 0.535]) and
-- skips pixels occluded behind the planet sphere.
local function dither_ring_tri_shadow(
    x0, y0, z0, u0, wx0, wy0, wz0,
    x1, y1, z1, u1, wx1, wy1, wz1,
    x2, y2, z2, u2, wx2, wy2, wz2,
    bcx, bcy, bcz, c_sph, focal, cx_p2, cy_p2,
    sdx, sdy, sdz, rad, occ_world, bx, by, bz
)
    local vdp = _G.vdp
    local fill_dither, fill_rect = vdp.fill_rect_dither, vdp.fill_rect
    if not fill_dither then return end
    if z0 < 1.0 or z1 < 1.0 or z2 < 1.0 then return end

    local sx0, sy0 = cx_p2 + (x0 / z0) * focal, cy_p2 + (y0 / z0) * focal
    local sx1, sy1 = cx_p2 + (x1 / z1) * focal, cy_p2 + (y1 / z1) * focal
    local sx2, sy2 = cx_p2 + (x2 / z2) * focal, cy_p2 + (y2 / z2) * focal

    if (sx0 < VP_X0 and sx1 < VP_X0 and sx2 < VP_X0) or (sx0 > VP_X1 and sx1 > VP_X1 and sx2 > VP_X1) or
       (sy0 < VP_Y0 and sy1 < VP_Y0 and sy2 < VP_Y0) or (sy0 > VP_Y1 and sy1 > VP_Y1 and sy2 > VP_Y1) then
        return
    end

    local denom = (sy1 - sy2) * (sx0 - sx2) + (sx2 - sx1) * (sy0 - sy2)
    if abs(denom) < 0.5 then return end
    local inv_den = 1.0 / denom

    local min_y = max(VP_Y0, floor(min(sy0, sy1, sy2)))
    local max_y = min(VP_Y1, math.ceil(max(sy0, sy1, sy2)))
    local min_x = max(VP_X0, floor(min(sx0, sx1, sx2)))
    local max_x = min(VP_X1, math.ceil(max(sx0, sx1, sx2)))
    if max_y < min_y or max_x < min_x then return end

    local inv_z0, inv_z1, inv_z2 = 1.0 / z0, 1.0 / z1, 1.0 / z2
    local u0z, u1z, u2z = u0 * inv_z0, u1 * inv_z1, u2 * inv_z2
    local wx0z, wx1z, wx2z = wx0 * inv_z0, wx1 * inv_z1, wx2 * inv_z2
    local wy0z, wy1z, wy2z = wy0 * inv_z0, wy1 * inv_z1, wy2 * inv_z2
    local wz0z, wz1z, wz2z = wz0 * inv_z0, wz1 * inv_z1, wz2 * inv_z2

    local inv_f = 1.0 / focal
    local span_w = max_x - min_x + 1
    local span_h = max_y - min_y + 1
    local step_y = (span_h >= 120) and 2 or 1
    local step_x = (span_w >= 140) and 2 or 1
    local cov_fn = lighting.ring_shadow_coverage
    local op_fn = lighting.ring_shadow_dither_op

    for y = min_y, max_y, step_y do
        local h_row = min(step_y, max_y - y + 1)
        local py = y + (h_row - 1) * 0.5
        local ry = (py - cy_p2) * inv_f
        local ry2_1 = ry * ry + 1.0
        local ry_bcy_bcz = ry * bcy + bcz

        local run_x, run_op = min_x, -1
        for x = min_x, max_x, step_x do
            local px = x + (step_x - 1) * 0.5
            local l0 = ((sy1 - sy2) * (px - sx2) + (sx2 - sx1) * (py - sy2)) * inv_den
            local l1 = ((sy2 - sy0) * (px - sx2) + (sx0 - sx2) * (py - sy2)) * inv_den
            local l2 = 1.0 - l0 - l1
            local op = 0
            if l0 >= -0.02 and l1 >= -0.02 and l2 >= -0.02 then
                local iz = l0 * inv_z0 + l1 * inv_z1 + l2 * inv_z2
                if iz > 1e-6 then
                    local z_r = 1.0 / iz
                    local u = (l0 * u0z + l1 * u1z + l2 * u2z) * z_r
                    -- Skip Cassini division gap so transparency mask remains untouched
                    if u <= 0.435 or u >= 0.535 then
                        local rx = (px - cx_p2) * inv_f
                        local occ = false
                        if c_sph > 0 then
                            local a = rx * rx + ry2_1
                            local b_dot = rx * bcx + ry_bcy_bcz
                            local disc = b_dot * b_dot - a * c_sph
                            if disc >= 0.0 then
                                local t_hit = (b_dot - sqrt(disc)) / a
                                if t_hit > 0.5 and t_hit < z_r then
                                    occ = true
                                end
                            end
                        end
                        if not occ then
                            local mx = (l0 * wx0z + l1 * wx1z + l2 * wx2z) * z_r
                            local my = (l0 * wy0z + l1 * wy1z + l2 * wy2z) * z_r
                            local mz = (l0 * wz0z + l1 * wz1z + l2 * wz2z) * z_r
                            local cov = cov_fn(mx, my, mz, sdx, sdy, sdz, rad, occ_world, bx, by, bz)
                            if cov > 0.0 then
                                op = op_fn(cov)
                            end
                        end
                    end
                end
            end
            if op ~= run_op then
                if run_op > 0 and x > run_x then
                    if run_op >= 15 then
                        fill_rect(run_x, y, x - run_x, h_row, pal.COL_VOID, 2)
                    else
                        fill_dither(run_x, y, x - run_x, h_row, pal.COL_VOID, run_op, 2)
                    end
                end
                run_x, run_op = x, op
            end
        end
        if run_op > 0 and max_x >= run_x then
            if run_op >= 15 then
                fill_rect(run_x, y, max_x - run_x + 1, h_row, pal.COL_VOID, 2)
            else
                fill_dither(run_x, y, max_x - run_x + 1, h_row, pal.COL_VOID, run_op, 2)
            end
        end
    end
end

local function draw_ring_3d_tex(state, b, r_px, focal, cx_p1, cy_p1, sdx, sdy, sdz, ring_tex, occ_world)
    local draw_tri_tex = _G.vdp.draw_tri_tex
    local segs = (r_px >= 60) and 32 or ((r_px >= 20) and 22 or 14)
    local n_x, n_y, n_z = b.ring_nx or 0.15, b.ring_ny or 0.96, b.ring_nz or 0.22
    local u_x, u_y, u_z = math3d.v_norm(math3d.v_cross(0, 1, 0, n_x, n_y, n_z))
    if abs(u_x) + abs(u_y) + abs(u_z) < 0.1 then u_x, u_y, u_z = 1, 0, 0 end
    local v_x, v_y, v_z = math3d.v_cross(n_x, n_y, n_z, u_x, u_y, u_z)

    local rad = b.rad
    local r_in, r_out = rad * 1.30, rad * 2.08
    local r_mid = rad * 1.69
    local step = (pi * 2.0) / segs
    local bcx, bcy, bcz = b.cx_o, b.cy_o, b.cz
    local r_occ = rad * 0.99
    local c_sph = bcx * bcx + bcy * bcy + bcz * bcz - r_occ * r_occ
    local cov_fn = lighting.ring_shadow_coverage

    local pxi, pyi, pzi, pxo, pyo, pzo
    local p_dx, p_dy, p_dz
    local pc_in, pc_out

    for s = 0, segs do
        local a = (s == segs) and 0 or (s * step)
        local ca, sa = cos(a), sin(a)
        local dx, dy, dz = u_x * ca + v_x * sa, u_y * ca + v_y * sa, u_z * ca + v_z * sa

        local wxi, wyi, wzi = dx * r_in,  dy * r_in,  dz * r_in
        local wxo, wyo, wzo = dx * r_out, dy * r_out, dz * r_out
        local xi, yi, zi = math3d.world_to_cam(state, b.x + wxi, b.y + wyi, b.z + wzi)
        local xo, yo, zo = math3d.world_to_cam(state, b.x + wxo, b.y + wyo, b.z + wzo)

        local c_in = cov_fn(wxi, wyi, wzi, sdx, sdy, sdz, rad, occ_world, b.x, b.y, b.z)
        local c_out = cov_fn(wxo, wyo, wzo, sdx, sdy, sdz, rad, occ_world, b.x, b.y, b.z)

        if s > 0 and (zi >= 1.0 or zo >= 1.0 or pzi >= 1.0 or pzo >= 1.0) then
            local mx = ((p_dx + dx) * 0.5) * r_mid
            local my = ((p_dy + dy) * 0.5) * r_mid
            local mz = ((p_dz + dz) * 0.5) * r_mid
            local band, tri_op = lighting.ring_segment_light(mx, my, mz, r_mid, sdx, sdy, sdz, n_x, n_y, n_z, rad, occ_world, b.x, b.y, b.z)

            local all_lit = (pc_in <= 0.0 and pc_out <= 0.0 and c_in <= 0.0 and c_out <= 0.0)
            local all_dark = (pc_in >= 1.0 and pc_out >= 1.0 and c_in >= 1.0 and c_out >= 1.0)

            if all_dark then
                band = 0
            elseif not all_lit then
                -- Keep base ring illumination intact beneath the screen-space 4x4 Bayer shadow overlay
                local nl = abs(n_x * sdx + n_y * sdy + n_z * sdz)
                local proj = mx * sdx + my * sdy + mz * sdz
                band = (nl > 0.14 or (proj / max(1.0, r_mid)) > -0.35) and 5 or 3
            end

            emit_tri_tex_clipped(pxi, pyi, pzi, 0.0, 0.0, pxo, pyo, pzo, 1.0, 0.0, xo, yo, zo, 1.0, 1.0, ring_tex, band, tri_op, focal, cx_p1, cy_p1, draw_tri_tex)
            emit_tri_tex_clipped(pxi, pyi, pzi, 0.0, 0.0, xo, yo, zo, 1.0, 1.0, xi, yi, zi, 0.0, 1.0, ring_tex, band, tri_op, focal, cx_p1, cy_p1, draw_tri_tex)

            if not all_lit and not all_dark then
                local pwxi, pwyi, pwzi = p_dx * r_in,  p_dy * r_in,  p_dz * r_in
                local pwxo, pwyo, pwzo = p_dx * r_out, p_dy * r_out, p_dz * r_out
                dither_ring_tri_shadow(
                    pxi, pyi, pzi, 0.0, pwxi, pwyi, pwzi,
                    pxo, pyo, pzo, 1.0, pwxo, pwyo, pwzo,
                    xo,  yo,  zo,  1.0, wxo,  wyo,  wzo,
                    bcx, bcy, bcz, c_sph, focal, cx_p1, cy_p1,
                    sdx, sdy, sdz, rad, occ_world, b.x, b.y, b.z
                )
                dither_ring_tri_shadow(
                    pxi, pyi, pzi, 0.0, pwxi, pwyi, pwzi,
                    xo,  yo,  zo,  1.0, wxo,  wyo,  wzo,
                    xi,  yi,  zi,  0.0, wxi,  wyi,  wzi,
                    bcx, bcy, bcz, c_sph, focal, cx_p1, cy_p1,
                    sdx, sdy, sdz, rad, occ_world, b.x, b.y, b.z
                )
            end
        end
        pxi, pyi, pzi = xi, yi, zi
        pxo, pyo, pzo = xo, yo, zo
        p_dx, p_dy, p_dz = dx, dy, dz
        pc_in, pc_out = c_in, c_out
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

local function emit_u_span(u1a, u1b, u2a, u2b, inv_c, sx, y, h_row, op, min_x, max_x, fill_rect, fill_dither)
    if not u1a then return end
    local lx = max(min_x, floor(sx + u1a * inv_c + 0.5))
    local rx = min(max_x, floor(sx + u1b * inv_c + 0.5))
    if rx >= lx then
        if op >= 15 then
            fill_rect(lx, y, rx - lx + 1, h_row, pal.COL_VOID, 2)
        else
            fill_dither(lx, y, rx - lx + 1, h_row, pal.COL_VOID, op, 2)
        end
    end
    if u2a then
        local lx2 = max(min_x, floor(sx + u2a * inv_c + 0.5))
        local rx2 = min(max_x, floor(sx + u2b * inv_c + 0.5))
        if rx2 >= lx2 then
            if op >= 15 then
                fill_rect(lx2, y, rx2 - lx2 + 1, h_row, pal.COL_VOID, 2)
            else
                fill_dither(lx2, y, rx2 - lx2 + 1, h_row, pal.COL_VOID, op, 2)
            end
        end
    end
end

local function draw_planet_analytical_dither(state, b, sx, sy, ir, focal_p2, cx_p2, cy_p2, slx, sly, slz, occ_cam, min_x, min_y, max_x, max_y)
    local vdp = _G.vdp
    local fill_rect, fill_dither = vdp.fill_rect, vdp.fill_rect_dither
    if not fill_dither or ir < 5 then return end

    -- Rotate camera-space light vector into planet-centered view frame so shadow is viewport-invariant
    local bcx, bcy, bcz = b.cx_o, b.cy_o, b.cz
    local vzx, vzy, vzz = math3d.v_norm(bcx, bcy, bcz)
    local vxx, vxy, vxz = math3d.v_norm(vzz, 0, -vzx)
    if abs(vxx) + abs(vxy) + abs(vxz) < 0.1 then vxx, vxy, vxz = 1, 0, 0 end
    local vyx, vyy, vyz = math3d.v_cross(vzx, vzy, vzz, vxx, vxy, vxz)

    local lvx = slx * vxx + sly * vxy + slz * vxz
    local lvy = slx * vyx + sly * vyy + slz * vyz
    local lvz = slx * vzx + sly * vzy + slz * vzz

    local rad = b.rad * 1.004
    local rad2 = rad * rad
    local inv_rad = 1.0 / rad
    local c_sph = bcx * bcx + bcy * bcy + bcz * bcz - rad2
    if c_sph <= 0 then return end
    local A_s = bcx * bcx - c_sph
    if A_s >= -1e-6 then return end

    -- Exact perspective vertical bounds of the 3D sphere silhouette
    local y_top, y_bot = sy - ir - 2, sy + ir + 2
    local ya = rad2 - bcz * bcz
    if ya < -1e-4 then
        local yb = bcy * bcz
        local yc = rad2 - bcy * bcy
        local yd = yb * yb - ya * yc
        if yd > 0.0 then
            local ysd = sqrt(yd)
            local ry_t = (-yb + ysd) / ya
            local ry_b = (-yb - ysd) / ya
            if ry_t > ry_b then ry_t, ry_b = ry_b, ry_t end
            y_top = cy_p2 + ry_t * focal_p2
            y_bot = cy_p2 + ry_b * focal_p2
        end
    end
    local sy_p = (y_top + y_bot) * 0.5
    local inv_ry = 1.0 / max(1.0, (y_bot - y_top) * 0.5 + 1.0)

    local y0 = max(min_y, floor(y_top) - 1)
    local y1 = min(max_y, math.ceil(y_bot) + 1)
    if y1 < y0 then return end

    local step_y = (ir >= 150) and 4 or ((ir >= 80) and 3 or ((ir >= 40) and 2 or 1))

    local has_ring = b.has_ring == true
    local rnx, rny, rnz = 0, 1, 0
    if has_ring then
        rnx, rny, rnz = math3d.dir_to_cam(state, b.ring_nx or 0.15, b.ring_ny or 0.96, b.ring_nz or 0.22)
    end
    local has_occ = (occ_cam ~= nil and #occ_cam > 0)
    local needs_extra_shadow = has_ring or has_occ
    local r_in2, r_out2 = (b.rad * 1.30)^2, (b.rad * 2.08)^2
    local inv_f = 1.0 / focal_p2
    local ring_shadow_fn = lighting.ring_shadow_factor
    local eclipse_fn = lighting.sphere_eclipse_factor
    local step_x = max(5, floor(ir / 12))
    local nlx, nly, nlz = -lvx, -lvy, -lvz
    local fine_bands = (ir < 55)
    local fast_4 = (ir >= 95)

    for y = y0, y1, step_y do
        local h_row = min(step_y, y1 - y + 1)
        local y_mid = y + (h_row - 1) * 0.5
        local ry = (y_mid - cy_p2) * inv_f
        local ry2_1 = ry * ry + 1.0
        local ry_bcy_bcz = ry * bcy + bcz

        local B_s = bcx * ry_bcy_bcz
        local C_s = ry_bcy_bcz * ry_bcy_bcz - ry2_1 * c_sph
        local D_s = B_s * B_s - A_s * C_s
        if D_s > 0.0 then
            local sd_s = sqrt(D_s)
            local rx_l = (-B_s + sd_s) / A_s
            local rx_r = (-B_s - sd_s) / A_s
            if rx_l > rx_r then rx_l, rx_r = rx_r, rx_l end

            local xl_ex = cx_p2 + rx_l * focal_p2
            local xr_ex = cx_p2 + rx_r * focal_p2
            local sx_row = (xl_ex + xr_ex) * 0.5
            local hw_row = (xr_ex - xl_ex) * 0.5 + 1.5

            local ny = (y_mid - sy_p) * inv_ry
            if ny < -0.999 then ny = -0.999 elseif ny > 0.999 then ny = 0.999 end
            local c2 = 1.0 - ny * ny
            local c = sqrt(c2)
            local inv_c = hw_row / c

            -- Early-out: check outermost dither band first; if nil, entire row is 100% lit
            local a1, b1, c1, d1 = solve_lit_spans(c, c2, ny, nlx, nly, nlz, -0.32)
            if a1 then
                -- Check innermost solid umbra; if full row [-c, c], draw once and skip dither bands
                local a8, b8, c8, d8 = solve_lit_spans(c, c2, ny, nlx, nly, nlz, 0.24)
                if a8 and not c8 and a8 <= -c + 1e-4 and b8 >= c - 1e-4 then
                    emit_u_span(a8, b8, nil, nil, inv_c, sx_row, y, h_row, 15, min_x, max_x, fill_rect, fill_dither)
                elseif fast_4 and not c1 and a8 and not c8 and ((b1 >= c - 1e-4 and b8 >= c - 1e-4) or (a1 <= -c + 1e-4 and a8 <= -c + 1e-4)) then
                    local a2, b2 = solve_lit_spans(c, c2, ny, nlx, nly, nlz, -0.16)
                    local a3, b3 = solve_lit_spans(c, c2, ny, nlx, nly, nlz, 0.00)
                    local a4, b4 = solve_lit_spans(c, c2, ny, nlx, nly, nlz, 0.13)
                    if b1 >= c - 1e-4 then
                        emit_u_span(a1, a2 or b1, nil, nil, inv_c, sx_row, y, h_row, 3, min_x, max_x, fill_rect, fill_dither)
                        if a2 then emit_u_span(a2, a3 or b2, nil, nil, inv_c, sx_row, y, h_row, 7, min_x, max_x, fill_rect, fill_dither) end
                        if a3 then emit_u_span(a3, a4 or b3, nil, nil, inv_c, sx_row, y, h_row, 11, min_x, max_x, fill_rect, fill_dither) end
                        if a4 then emit_u_span(a4, a8, nil, nil, inv_c, sx_row, y, h_row, 13, min_x, max_x, fill_rect, fill_dither) end
                    else
                        emit_u_span(b2 or a1, b1, nil, nil, inv_c, sx_row, y, h_row, 3, min_x, max_x, fill_rect, fill_dither)
                        if b2 then emit_u_span(b3 or a2, b2, nil, nil, inv_c, sx_row, y, h_row, 7, min_x, max_x, fill_rect, fill_dither) end
                        if b3 then emit_u_span(b4 or a3, b3, nil, nil, inv_c, sx_row, y, h_row, 11, min_x, max_x, fill_rect, fill_dither) end
                        if b4 then emit_u_span(b8, b4, nil, nil, inv_c, sx_row, y, h_row, 13, min_x, max_x, fill_rect, fill_dither) end
                    end
                    emit_u_span(a8, b8, nil, nil, inv_c, sx_row, y, h_row, 15, min_x, max_x, fill_rect, fill_dither)
                elseif not fine_bands and not c1 and a8 and not c8 and ((b1 >= c - 1e-4 and b8 >= c - 1e-4) or (a1 <= -c + 1e-4 and a8 <= -c + 1e-4)) then
                    local a2, b2 = solve_lit_spans(c, c2, ny, nlx, nly, nlz, -0.20)
                    local a3, b3 = solve_lit_spans(c, c2, ny, nlx, nly, nlz, -0.09)
                    local a4, b4 = solve_lit_spans(c, c2, ny, nlx, nly, nlz, 0.02)
                    local a5, b5 = solve_lit_spans(c, c2, ny, nlx, nly, nlz, 0.13)
                    if b1 >= c - 1e-4 then
                        emit_u_span(a1, a2 or b1, nil, nil, inv_c, sx_row, y, h_row, 2, min_x, max_x, fill_rect, fill_dither)
                        if a2 then emit_u_span(a2, a3 or b2, nil, nil, inv_c, sx_row, y, h_row, 5, min_x, max_x, fill_rect, fill_dither) end
                        if a3 then emit_u_span(a3, a4 or b3, nil, nil, inv_c, sx_row, y, h_row, 8, min_x, max_x, fill_rect, fill_dither) end
                        if a4 then emit_u_span(a4, a5 or b4, nil, nil, inv_c, sx_row, y, h_row, 11, min_x, max_x, fill_rect, fill_dither) end
                        if a5 then emit_u_span(a5, a8, nil, nil, inv_c, sx_row, y, h_row, 13, min_x, max_x, fill_rect, fill_dither) end
                    else
                        emit_u_span(b2 or a1, b1, nil, nil, inv_c, sx_row, y, h_row, 2, min_x, max_x, fill_rect, fill_dither)
                        if b2 then emit_u_span(b3 or a2, b2, nil, nil, inv_c, sx_row, y, h_row, 5, min_x, max_x, fill_rect, fill_dither) end
                        if b3 then emit_u_span(b4 or a3, b3, nil, nil, inv_c, sx_row, y, h_row, 8, min_x, max_x, fill_rect, fill_dither) end
                        if b4 then emit_u_span(b5 or a4, b4, nil, nil, inv_c, sx_row, y, h_row, 11, min_x, max_x, fill_rect, fill_dither) end
                        if b5 then emit_u_span(b8, b5, nil, nil, inv_c, sx_row, y, h_row, 13, min_x, max_x, fill_rect, fill_dither) end
                    end
                    emit_u_span(a8, b8, nil, nil, inv_c, sx_row, y, h_row, 15, min_x, max_x, fill_rect, fill_dither)
                elseif fine_bands then
                    emit_u_span(a1, b1, c1, d1, inv_c, sx_row, y, h_row, 1, min_x, max_x, fill_rect, fill_dither)
                    local a2, b2, c2s, d2 = solve_lit_spans(c, c2, ny, nlx, nly, nlz, -0.24)
                    emit_u_span(a2, b2, c2s, d2, inv_c, sx_row, y, h_row, 3, min_x, max_x, fill_rect, fill_dither)
                    local a3, b3, c3, d3 = solve_lit_spans(c, c2, ny, nlx, nly, nlz, -0.16)
                    emit_u_span(a3, b3, c3, d3, inv_c, sx_row, y, h_row, 5, min_x, max_x, fill_rect, fill_dither)
                    local a4, b4, c4, d4 = solve_lit_spans(c, c2, ny, nlx, nly, nlz, -0.08)
                    emit_u_span(a4, b4, c4, d4, inv_c, sx_row, y, h_row, 7, min_x, max_x, fill_rect, fill_dither)
                    local a5, b5, c5, d5 = solve_lit_spans(c, c2, ny, nlx, nly, nlz, 0.00)
                    emit_u_span(a5, b5, c5, d5, inv_c, sx_row, y, h_row, 9, min_x, max_x, fill_rect, fill_dither)
                    local a6, b6, c6, d6 = solve_lit_spans(c, c2, ny, nlx, nly, nlz, 0.08)
                    emit_u_span(a6, b6, c6, d6, inv_c, sx_row, y, h_row, 11, min_x, max_x, fill_rect, fill_dither)
                    local a7, b7, c7, d7 = solve_lit_spans(c, c2, ny, nlx, nly, nlz, 0.16)
                    emit_u_span(a7, b7, c7, d7, inv_c, sx_row, y, h_row, 13, min_x, max_x, fill_rect, fill_dither)
                    emit_u_span(a8, b8, c8, d8, inv_c, sx_row, y, h_row, 15, min_x, max_x, fill_rect, fill_dither)
                else
                    emit_u_span(a1, b1, c1, d1, inv_c, sx_row, y, h_row, 2, min_x, max_x, fill_rect, fill_dither)
                    local a2, b2, c2s, d2 = solve_lit_spans(c, c2, ny, nlx, nly, nlz, -0.20)
                    emit_u_span(a2, b2, c2s, d2, inv_c, sx_row, y, h_row, 5, min_x, max_x, fill_rect, fill_dither)
                    local a3, b3, c3, d3 = solve_lit_spans(c, c2, ny, nlx, nly, nlz, -0.09)
                    emit_u_span(a3, b3, c3, d3, inv_c, sx_row, y, h_row, 8, min_x, max_x, fill_rect, fill_dither)
                    local a4, b4, c4, d4 = solve_lit_spans(c, c2, ny, nlx, nly, nlz, 0.02)
                    emit_u_span(a4, b4, c4, d4, inv_c, sx_row, y, h_row, 11, min_x, max_x, fill_rect, fill_dither)
                    local a5, b5, c5, d5 = solve_lit_spans(c, c2, ny, nlx, nly, nlz, 0.13)
                    emit_u_span(a5, b5, c5, d5, inv_c, sx_row, y, h_row, 13, min_x, max_x, fill_rect, fill_dither)
                    emit_u_span(a8, b8, c8, d8, inv_c, sx_row, y, h_row, 15, min_x, max_x, fill_rect, fill_dither)
                end
            end

            -- Ring & moon eclipse shadows on the lit hemisphere
            if needs_extra_shadow then
                local xl_row = max(min_x, floor(xl_ex + 0.5))
                local xr_row = min(max_x, floor(xr_ex + 0.5))
                if xr_row >= xl_row then
                    local run_x, run_op = xl_row, -1
                    for x = xl_row, xr_row, step_x do
                        local rx = (x - cx_p2) * inv_f
                        local a = rx * rx + ry2_1
                        local b_dot = rx * bcx + ry_bcy_bcz
                        local disc = b_dot * b_dot - a * c_sph
                        local op = 0
                        if disc >= 0.0 then
                            local t = (b_dot - sqrt(disc)) / a
                            if t > 1.0 then
                                local vx_l = t * rx - bcx
                                local vy_l = t * ry - bcy
                                local vz_l = t - bcz
                                local ndotl = (vx_l * slx + vy_l * sly + vz_l * slz) * inv_rad
                                if ndotl > -0.05 then
                                    local sh_f = 1.0
                                    if has_ring then
                                        sh_f = min(sh_f, ring_shadow_fn(vx_l, vy_l, vz_l, slx, sly, slz, rnx, rny, rnz, r_in2, r_out2))
                                    end
                                    if has_occ then
                                        local px, py, pz = bcx + vx_l, bcy + vy_l, bcz + vz_l
                                        for oi = 1, #occ_cam do
                                            local o = occ_cam[oi]
                                            sh_f = min(sh_f, eclipse_fn(px, py, pz, slx, sly, slz, o.cx, o.cy, o.cz, o.rad))
                                        end
                                    end
                                    if sh_f < 0.99 then
                                        op = (sh_f <= 0.30) and 12 or 6
                                    end
                                end
                            end
                        end
                        if op ~= run_op then
                            if run_op > 0 and x > run_x then
                                fill_dither(run_x, y, x - run_x, h_row, pal.COL_VOID, run_op, 2)
                            end
                            run_x, run_op = x, op
                        end
                    end
                    if run_op > 0 and xr_row >= run_x then
                        fill_dither(run_x, y, xr_row - run_x + 1, h_row, pal.COL_VOID, run_op, 2)
                    end
                end
            end
        end
    end
end

local function draw_planet_3d_tex(state, b, focal, cx_p1, cy_p1, ax_w, ay_w, az_w, slx, sly, slz, tex_id, lon_segs, lat_segs, self_lit, occ_cam, skip_tri_shadow, needs_dark_z)
    local vdp = _G.vdp
    local draw_tri_tex, draw_tri = vdp.draw_tri_tex, vdp.draw_tri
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

    local rnx, rny, rnz = 0, 1, 0
    if b.has_ring then
        rnx, rny, rnz = math3d.dir_to_cam(state, b.ring_nx or 0.15, b.ring_ny or 0.96, b.ring_nz or 0.22)
    end
    local r_in2, r_out2 = (rad * 1.30) * (rad * 1.30), (rad * 2.08) * (rad * 2.08)

    local inv_rad = 1.0 / max(1e-5, rad)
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
            local lx = wx * rrx + wy * rry + wz * rrz
            local ly = -(wx * uux + wy * uuy + wz * uuz)
            local lz = wx * ffx + wy * ffy + wz * ffz
            local vx, vy, vz = bcx + lx, bcy + ly, bcz + lz
            SP_X[idx], SP_Y[idx], SP_Z[idx] = vx, vy, vz
            SP_U[idx], SP_V[idx] = u, v
            if vz >= 1.0 then
                local inv_z = focal / vz
                SP_SX[idx] = cx_p1 + vx * inv_z
                SP_SY[idx] = cy_p1 + vy * inv_z
                SP_SZB[idx] = z_map(vz)
                SP_IN[idx] = true
            else
                SP_IN[idx] = false
            end
            if skip_tri_shadow then
                SP_L[idx] = (lx * slx + ly * sly + lz * slz) * inv_rad
            end
            idx = idx + 1
        end
    end

    local function emit_tri(ia, ib, ic, dither_idx)
        local in0, in1, in2 = SP_IN[ia], SP_IN[ib], SP_IN[ic]
        if not (in0 or in1 or in2) then return end
        local all_in = in0 and in1 and in2
        local sx0, sy0, sx1, sy1, sx2, sy2
        if all_in then
            sx0, sy0 = SP_SX[ia], SP_SY[ia]
            sx1, sy1 = SP_SX[ib], SP_SY[ib]
            sx2, sy2 = SP_SX[ic], SP_SY[ic]
            if (sx0 < VP_X0 and sx1 < VP_X0 and sx2 < VP_X0) or (sx0 > VP_X1 and sx1 > VP_X1 and sx2 > VP_X1) or
               (sy0 < VP_Y0 and sy1 < VP_Y0 and sy2 < VP_Y0) or (sy0 > VP_Y1 and sy1 > VP_Y1 and sy2 > VP_Y1) then
                return
            end
        end
        local x0, y0, z0 = SP_X[ia], SP_Y[ia], SP_Z[ia]
        local x1, y1, z1 = SP_X[ib], SP_Y[ib], SP_Z[ib]
        local x2, y2, z2 = SP_X[ic], SP_Y[ic], SP_Z[ic]
        local e1x, e1y, e1z = x1 - x0, y1 - y0, z1 - z0
        local e2x, e2y, e2z = x2 - x0, y2 - y0, z2 - z0
        local nx = e1y * e2z - e1z * e2y
        local ny = e1z * e2x - e1x * e2z
        local nz = e1x * e2y - e1y * e2x
        if (nx * x0 + ny * y0 + nz * z0) < 0 then
            if self_lit then
                if all_in then
                    draw_tri_tex(sx0, sy0, SP_SZB[ia], SP_U[ia], SP_V[ia], sx1, sy1, SP_SZB[ib], SP_U[ib], SP_V[ib], sx2, sy2, SP_SZB[ic], SP_U[ic], SP_V[ic], tex_id, 5, 2, 15, false, false)
                else
                    emit_tri_tex_clipped(x0, y0, z0, SP_U[ia], SP_V[ia], x1, y1, z1, SP_U[ib], SP_V[ib], x2, y2, z2, SP_U[ic], SP_V[ic], tex_id, 5, 15, focal, cx_p1, cy_p1, draw_tri_tex)
                end
            elseif skip_tri_shadow then
                local la, lb, lc = SP_L[ia], SP_L[ib], SP_L[ic]
                if la <= -0.24 and lb <= -0.24 and lc <= -0.24 then
                    if not needs_dark_z and la <= -0.30 and lb <= -0.30 and lc <= -0.30 then
                        return
                    end
                    if all_in then
                        draw_tri(sx0, sy0, SP_SZB[ia], sx1, sy1, SP_SZB[ib], sx2, sy2, SP_SZB[ic], pal.COL_VOID, 0, 2, 15, false)
                    end
                    return
                end
                if all_in then
                    draw_tri_tex(sx0, sy0, SP_SZB[ia], SP_U[ia], SP_V[ia], sx1, sy1, SP_SZB[ib], SP_U[ib], SP_V[ib], sx2, sy2, SP_SZB[ic], SP_U[ic], SP_V[ic], tex_id, 5, 2, 15, false, false)
                else
                    emit_tri_tex_clipped(x0, y0, z0, SP_U[ia], SP_V[ia], x1, y1, z1, SP_U[ib], SP_V[ib], x2, y2, z2, SP_U[ic], SP_V[ic], tex_id, 5, 15, focal, cx_p1, cy_p1, draw_tri_tex)
                end
            else
                local nl = sqrt(nx * nx + ny * ny + nz * nz)
                local inv_nl = (nl > 1e-5) and (1.0 / nl) or 0.0
                local nnx, nny, nnz = nx * inv_nl, ny * inv_nl, nz * inv_nl
                local mx, my, mz = (x0 + x1 + x2) * 0.3333, (y0 + y1 + y2) * 0.3333, (z0 + z1 + z2) * 0.3333
                local band, sh_op = lighting.planet_face_shade(
                    mx - bcx, my - bcy, mz - bcz, nnx, nny, nnz, slx, sly, slz,
                    b.has_ring, rnx, rny, rnz, r_in2, r_out2,
                    occ_cam, bcx, bcy, bcz, dither_idx
                )
                if all_in then
                    draw_tri_tex(sx0, sy0, SP_SZB[ia], SP_U[ia], SP_V[ia], sx1, sy1, SP_SZB[ib], SP_U[ib], SP_V[ib], sx2, sy2, SP_SZB[ic], SP_U[ic], SP_V[ic], tex_id, band, 2, 15, false, false)
                else
                    emit_tri_tex_clipped(x0, y0, z0, SP_U[ia], SP_V[ia], x1, y1, z1, SP_U[ib], SP_V[ib], x2, y2, z2, SP_U[ic], SP_V[ic], tex_id, band, 15, focal, cx_p1, cy_p1, draw_tri_tex)
                end
                if sh_op > 0 and draw_tri and all_in then
                    draw_tri(
                        sx0, sy0, z_map(z0 * 0.995),
                        sx1, sy1, z_map(z1 * 0.995),
                        sx2, sy2, z_map(z2 * 0.995),
                        pal.COL_VOID, 0, 2, sh_op, false
                    )
                end
            end
        end
    end

    for j = 0, lat_segs - 1 do
        local row0 = j * stride + 1
        local row1 = (j + 1) * stride + 1
        for i = 0, lon_segs - 1 do
            local p00, p10 = row0 + i, row0 + i + 1
            local p01, p11 = row1 + i, row1 + i + 1
            local d_idx = i + j * 2
            if j > 0 then emit_tri(p00, p11, p10, d_idx) end
            if j < lat_segs - 1 then emit_tri(p00, p01, p11, d_idx + 1) end
        end
    end
    return true
end

local OCC_CAM, OCC_WORLD = {}, {}

-- Depth-tested camera-facing 2D billboard using the shared 256x256 Bayer-dithered
-- radial star_glow.simg mask. Drawn slightly behind the star's front sphere so:
--  * The star's visible 3D silhouette remains intact in front of the glow.
--  * Foreground planets/ships/stations occlude the glow via Plane 2's Z-buffer.
--  * Transparent mask bits (0) are discarded without writing depth.
local function draw_star_glow_billboard(b, p2_x, p2_y, r_raw, cz_eff, glow_tex, min_x, min_y, max_x, max_y)
    if not glow_tex or r_raw < 1.5 then return end
    local vdp = _G.vdp
    local glow_r = min(420.0, r_raw * 2.9)
    local x0, y0 = p2_x - glow_r, p2_y - glow_r
    local x1, y1 = p2_x + glow_r, p2_y + glow_r
    if x1 < min_x or x0 > max_x or y1 < min_y or y0 > max_y then return end

    local zb = z_map(cz_eff + b.rad * 0.25)
    local band = (r_raw >= 40.0) and 8 or ((r_raw >= 16.0) and 7 or ((r_raw >= 6.0) and 6 or 5))
    if vdp.draw_quad_tex then
        vdp.draw_quad_tex(x0, y0, zb, x1, y0, zb, x1, y1, zb, x0, y1, zb, glow_tex, band, 2, 15, false, false)
    elseif vdp.draw_tri_tex then
        vdp.draw_tri_tex(x0, y0, zb, 0.0, 0.0, x1, y0, zb, 1.0, 0.0, x1, y1, zb, 1.0, 1.0, glow_tex, band, 2, 15, false, false)
        vdp.draw_tri_tex(x0, y0, zb, 0.0, 0.0, x1, y1, zb, 1.0, 1.0, x0, y1, zb, 0.0, 1.0, glow_tex, band, 2, 15, false, false)
    end
end

function M.render_bodies(state, cx, cy, cw, view_h, focal, cx_p1, cy_p1)
    local list = state.dist_circles
    if not list or #list == 0 then return end
    local vdp, sys = _G.vdp, _G.sys
    local fill, draw_rect = vdp.fill_rect, vdp.draw_rect
    local min_x, min_y = cx + 2, cy + 2
    local max_x, max_y = cx + cw - 3, cy + view_h - 3
    VP_X0, VP_Y0, VP_X1, VP_Y1 = min_x, min_y, max_x, max_y
    local focal_p2, cx_p2, cy_p2 = focal * 3.0, cx_p1 * 3.0, cy_p1 * 3.0
    local hw_3d = (vdp.draw_tri_tex and vdp.clear_zbuffer and vdp.load_texture) and true or false

    local ci = (sys and sys.cycle_info) and sys.cycle_info() or nil
    local cpu_frac = ci and (ci.cpu_remaining / max(1, ci.cpu_cap)) or 1.0
    local vdp_frac = ci and (ci.vdp_remaining / max(1, ci.vdp_cap)) or 1.0
    local budget_frac = min(cpu_frac, vdp_frac)
    local lod_scale = (budget_frac < 0.20) and 0.55 or ((budget_frac < 0.35) and 0.75 or 1.0)
    local objs = state.obj_sort

    for i = 1, #list do
        local b = list[i]
        local cz_eff = max(b.rad * 0.15, b.cz)
        local p2_x = cx_p2 + (b.cx_o / cz_eff) * focal_p2
        local p2_y = cy_p2 + (b.cy_o / cz_eff) * focal_p2
        local sx = floor(p2_x + 0.5)
        local sy = floor(p2_y + 0.5)
        local d_eff = b.dist or max(b.rad * 1.05, b.cz)
        local app_d = (d_eff > b.rad * 1.02) and sqrt(d_eff * d_eff - b.rad * b.rad) or (b.rad * 0.20)
        local r_p1 = (b.rad / max(1.0, app_d)) * focal
        local r_raw = r_p1 * 3.0
        local ir = max(2, min(1800, floor(r_raw + 0.5)))
        local cull_r = b.has_ring and (ir * 2.2) or (b.self_lit and min(420, floor(r_raw * 2.9 + 0.5)) or ir)

        if sx + cull_r >= min_x and sx - cull_r <= max_x and sy + cull_r >= min_y and sy - cull_r <= max_y then
            local base_col = b.col or pal.COL_AZURE_1
            local sdx, sdy, sdz, slx, sly, slz = lighting.star_dir(state, b.x, b.y, b.z)

            -- Collect only planetary/lunar occluders actually between b and the star
            local oc = 0
            if not b.self_lit and #list > 1 then
                local brad = b.rad
                for j = 1, #list do
                    local ob = list[j]
                    if ob ~= b and not ob.self_lit then
                        local dx, dy, dz = ob.x - b.x, ob.y - b.y, ob.z - b.z
                        local proj = dx * sdx + dy * sdy + dz * sdz
                        if proj > 0.0 then
                            local max_r = brad + ob.rad * 1.25
                            local perp2 = (dx * dx + dy * dy + dz * dz) - proj * proj
                            if perp2 < max_r * max_r then
                                oc = oc + 1
                                local c_entry = OCC_CAM[oc]; if not c_entry then c_entry = {}; OCC_CAM[oc] = c_entry end
                                c_entry.cx, c_entry.cy, c_entry.cz, c_entry.rad = ob.cx_o, ob.cy_o, ob.cz, ob.rad
                                local w_entry = OCC_WORLD[oc]; if not w_entry then w_entry = {}; OCC_WORLD[oc] = w_entry end
                                w_entry.x, w_entry.y, w_entry.z, w_entry.rad = ob.x, ob.y, ob.z, ob.rad
                            end
                        end
                    end
                end
            end
            for k = oc + 1, #OCC_CAM do OCC_CAM[k] = nil; OCC_WORLD[k] = nil end

            local band_seed = floor((b.rad or 200) % 11)
            local ptype = b.pal_idx or 1
            local ax_w, ay_w, az_w
            if b.has_ring then
                ax_w, ay_w, az_w = b.ring_nx or 0.15, b.ring_ny or 0.96, b.ring_nz or 0.22
            else
                local tilt = (band_seed - 5) * 0.045
                ax_w, ay_w, az_w = math3d.v_norm(tilt, 0.98, tilt * 0.5)
            end

            local pl_tex
            if hw_3d and r_p1 >= 1.0 and budget_frac > 0.05 then
                if b.self_lit then
                    local stype = 1
                    if base_col == pal.COL_AZURE_2 or base_col == pal.COL_AZURE_1 or base_col == pal.COL_CYAN then
                        stype = 2
                    elseif base_col == pal.COL_CRIMSON_3 or base_col == pal.COL_CRIMSON_2 then
                        stype = 3
                    end
                    pl_tex = get_vram_tex("star_eq_" .. tostring(stype), "star_eq_" .. tostring(stype) .. ".simg")
                else
                    pl_tex = get_vram_tex("planet_eq_" .. tostring(ptype), "planet_eq_" .. tostring(ptype) .. ".simg")
                end
            end
            local ring_tex = (hw_3d and b.has_ring and r_p1 >= 1.5 and budget_frac > 0.08) and get_vram_tex("ring_band", "ring_band.simg") or nil
            local glow_tex = (hw_3d and b.self_lit and r_raw >= 1.5 and budget_frac > 0.08) and get_vram_tex("star_glow", "star_glow.simg") or nil

            local drew_3d = false
            if glow_tex then
                draw_star_glow_billboard(b, p2_x, p2_y, r_raw, cz_eff, glow_tex, min_x, min_y, max_x, max_y)
            end
            if pl_tex then
                local lon_s, lat_s
                if r_raw >= 120.0 then
                    lon_s, lat_s = 20, 12
                elseif r_raw >= 45.0 then
                    lon_s, lat_s = 16, 10
                elseif r_raw >= 16.0 then
                    lon_s, lat_s = 12, 8
                elseif r_raw >= 6.0 then
                    lon_s, lat_s = 10, 6
                else
                    lon_s, lat_s = 6, 4
                end
                if lod_scale < 1.0 then
                    lon_s = max(6, floor(lon_s * lod_scale + 0.5))
                    lat_s = max(4, floor(lat_s * lod_scale + 0.5))
                end

                local c_dist2 = b.cx_o * b.cx_o + b.cy_o * b.cy_o + b.cz * b.cz
                local use_analytical = (not b.self_lit) and (vdp.fill_rect_dither ~= nil) and (ir >= 6) and (c_dist2 > b.rad * b.rad * 1.04) and (budget_frac > 0.14)

                local needs_dark_z = (b.has_ring == true)
                if not needs_dark_z and use_analytical then
                    for j = 1, i - 1 do
                        local ob = list[j]
                        local ob_cz = max(ob.rad * 0.15, ob.cz)
                        local ob_x = cx_p2 + (ob.cx_o / ob_cz) * focal_p2
                        local ob_y = cy_p2 + (ob.cy_o / ob_cz) * focal_p2
                        local ob_r = (ob.rad / max(1.0, ob_cz)) * focal_p2 * (ob.has_ring and 2.2 or 1.1)
                        local lim = ir + ob_r
                        if abs(ob_x - sx) <= lim and abs(ob_y - sy) <= lim then
                            needs_dark_z = true; break
                        end
                    end
                end
                if not needs_dark_z and use_analytical and objs then
                    for oi = 1, #objs do
                        local o = objs[oi]
                        if o.cz >= b.cz - b.rad then
                            local ox_p = cx_p2 + (o.cx_o / max(1.0, o.cz)) * focal_p2
                            local oy_p = cy_p2 + (o.cy_o / max(1.0, o.cz)) * focal_p2
                            local or_p = (o.rad / max(1.0, o.cz)) * focal_p2 * 1.5
                            local lim = ir + or_p
                            if abs(ox_p - sx) <= lim and abs(oy_p - sy) <= lim then
                                needs_dark_z = true; break
                            end
                        end
                    end
                end

                drew_3d = draw_planet_3d_tex(state, b, focal_p2, cx_p2, cy_p2, ax_w, ay_w, az_w, slx, sly, slz, pl_tex, lon_s, lat_s, b.self_lit, (oc > 0) and OCC_CAM or nil, use_analytical, needs_dark_z)
                if drew_3d and use_analytical then
                    draw_planet_analytical_dither(state, b, sx, sy, ir, focal_p2, cx_p2, cy_p2, slx, sly, slz, (oc > 0) and OCC_CAM or nil, min_x, min_y, max_x, max_y)
                end
                if ring_tex and drew_3d then
                    local ring_px = floor(ir * lod_scale)
                    draw_ring_3d_tex(state, b, ring_px, focal_p2, cx_p2, cy_p2, sdx, sdy, sdz, ring_tex, (oc > 0) and OCC_WORLD or nil)
                end
            elseif hw_3d and vdp.draw_tri and cz_eff >= 1.0 then
                local zb = z_map(cz_eff)
                local pr = max(1.5, min(3.5, r_raw))
                local band = b.self_lit and 8 or ((slz > -0.2) and 6 or 3)
                vdp.draw_tri(p2_x - pr, p2_y - pr, zb, p2_x + pr, p2_y - pr, zb, p2_x + pr, p2_y + pr, zb, base_col, band, 2, 15, false)
                vdp.draw_tri(p2_x - pr, p2_y - pr, zb, p2_x + pr, p2_y + pr, zb, p2_x - pr, p2_y + pr, zb, base_col, band, 2, 15, false)
                drew_3d = true
            end

            if not drew_3d then
                -- Minimal Plane 2 fallback only when hardware 3D VDP is unavailable
                local fb_r = min(180, ir)
                local y0, y1 = max(min_y, sy - fb_r), min(max_y, sy + fb_r)
                local r2 = fb_r * fb_r
                local step_y = (fb_r > 80) and 2 or 1
                for y = y0, y1, step_y do
                    local dy = y - sy
                    local hw = floor(sqrt(max(0, r2 - dy * dy)) + 0.5)
                    local lx, rx = max(min_x, sx - hw), min(max_x, sx + hw)
                    if rx >= lx then
                        fill(lx, y, rx - lx + 1, min(step_y, y1 - y + 1), base_col, 2)
                    end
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
                            if ptz <= b.cz then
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

return M
