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

local function z_map(z)
    local zs = z * Z_SCALE
    if zs < 0.011 then return 0.011 end
    if zs > 500000.0 then return 500000.0 end
    return zs
end

local function emit_tri_tex_clipped(x0, y0, z0, u0, v0, x1, y1, z1, u1, v1, x2, y2, z2, u2, v2, tex_id, band, op, focal, cx_p1, cy_p1, draw_tri_tex, wrap_uv)
    local nz = 1.0
    local wrap = wrap_uv == true
    local i0, i1, i2 = (z0 >= nz), (z1 >= nz), (z2 >= nz)
    local inside = (i0 and 1 or 0) + (i1 and 1 or 0) + (i2 and 1 or 0)
    if inside == 0 then return end
    if inside == 3 then
        draw_tri_tex(
            cx_p1 + (x0 / z0) * focal, cy_p1 + (y0 / z0) * focal, z_map(z0), u0, v0,
            cx_p1 + (x1 / z1) * focal, cy_p1 + (y1 / z1) * focal, z_map(z1), u1, v1,
            cx_p1 + (x2 / z2) * focal, cy_p1 + (y2 / z2) * focal, z_map(z2), u2, v2,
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

local function draw_ring_3d_tex(state, b, r_px, focal, cx_p1, cy_p1, sdx, sdy, sdz, ring_tex, occ_world)
    local draw_tri_tex = _G.vdp.draw_tri_tex
    local segs = (r_px >= 60) and 32 or ((r_px >= 20) and 22 or 14)
    local n_x, n_y, n_z = b.ring_nx or 0.15, b.ring_ny or 0.96, b.ring_nz or 0.22
    local u_x, u_y, u_z = math3d.v_norm(math3d.v_cross(0, 1, 0, n_x, n_y, n_z))
    if abs(u_x) + abs(u_y) + abs(u_z) < 0.1 then u_x, u_y, u_z = 1, 0, 0 end
    local v_x, v_y, v_z = math3d.v_cross(n_x, n_y, n_z, u_x, u_y, u_z)

    local r_in, r_out = b.rad * 1.30, b.rad * 2.08
    local r_mid = b.rad * 1.69
    local step = (pi * 2.0) / segs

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
            local band, op = lighting.ring_segment_light(mx, my, mz, r_mid, sdx, sdy, sdz, n_x, n_y, n_z, b.rad, occ_world, b.x, b.y, b.z)

            emit_tri_tex_clipped(pxi, pyi, pzi, 0.0, 0.0, pxo, pyo, pzo, 1.0, 0.0, xo, yo, zo, 1.0, 1.0, ring_tex, band, op, focal, cx_p1, cy_p1, draw_tri_tex)
            emit_tri_tex_clipped(pxi, pyi, pzi, 0.0, 0.0, xo, yo, zo, 1.0, 1.0, xi, yi, zi, 0.0, 1.0, ring_tex, band, op, focal, cx_p1, cy_p1, draw_tri_tex)
        end
        pxi, pyi, pzi = xi, yi, zi
        pxo, pyo, pzo = xo, yo, zo
        p_dx, p_dy, p_dz = dx, dy, dz
    end
end

-- Helper: evaluate camera-space sphere ndotl at ray (rx, ry, 1)
local function eval_sphere_ndotl(rx, ry, ry2_1, ry_bcy_bcz, bcx, bcy, bcz, c_sph, inv_rad, slx, sly, slz)
    local a = rx * rx + ry2_1
    local b_dot = rx * bcx + ry_bcy_bcz
    local disc = b_dot * b_dot - a * c_sph
    if disc < 0.0 then return 1.0 end
    local t = (b_dot - sqrt(disc)) / a
    if t <= 1.0 then return 1.0 end
    return ((t * rx - bcx) * slx + (t * ry - bcy) * sly + (t - bcz) * slz) * inv_rad
end

-- Helper: solve exact perspective terminator intervals inside [rx_l, rx_r] where ndotl <= T
-- Returns up to 2 intervals (a1, b1, a2, b2) in rx-space
local function solve_persp_shadow_spans(rx_l, rx_r, ry, ry2_1, ry_bcy_bcz, bcx, bcy, bcz, rad, c_sph, inv_rad, slx, sly, slz, T)
    local K_L = bcx * slx + bcy * sly + bcz * slz + rad * T
    local S_yz = ry * sly + slz
    local r1, r2 = nil, nil
    local c_tol = c_sph * (1.0 + 1e-4)

    if abs(slx) >= 1e-4 then
        local inv_slx = 1.0 / slx
        local m = -S_yz * inv_slx
        local q = K_L * inv_slx - bcx
        local QA = m * m + ry2_1
        local QB = m * q - ry_bcy_bcz
        local QC = q * q + c_sph - bcx * bcx
        local disc = QB * QB - QA * QC
        if disc > 0.0 then
            local sd = sqrt(disc)
            local pz1 = (-QB - sd) / QA
            local pz2 = (-QB + sd) / QA
            if pz1 > 0.5 then
                local px1 = (K_L - S_yz * pz1) * inv_slx
                if px1 * bcx + ry_bcy_bcz * pz1 <= c_tol then
                    local rx1 = px1 / pz1
                    if rx1 > rx_l and rx1 < rx_r then r1 = rx1 end
                end
            end
            if pz2 > 0.5 then
                local px2 = (K_L - S_yz * pz2) * inv_slx
                if px2 * bcx + ry_bcy_bcz * pz2 <= c_tol then
                    local rx2 = px2 / pz2
                    if rx2 > rx_l and rx2 < rx_r then
                        if r1 then
                            if abs(rx2 - r1) > 1e-5 then r2 = rx2 end
                        else
                            r1 = rx2
                        end
                    end
                end
            end
        end
    elseif abs(S_yz) > 1e-5 then
        local pz = K_L / S_yz
        if pz > 0.5 then
            local dy = ry * pz - bcy
            local dz = pz - bcz
            local rem = rad * rad - dy * dy - dz * dz
            if rem > 0.0 then
                local dx = sqrt(rem)
                local px1, px2 = bcx - dx, bcx + dx
                if px1 * bcx + ry_bcy_bcz * pz <= c_tol then
                    local rx1 = px1 / pz
                    if rx1 > rx_l and rx1 < rx_r then r1 = rx1 end
                end
                if px2 * bcx + ry_bcy_bcz * pz <= c_tol then
                    local rx2 = px2 / pz
                    if rx2 > rx_l and rx2 < rx_r then
                        if r1 then
                            if abs(rx2 - r1) > 1e-5 then r2 = rx2 end
                        else
                            r1 = rx2
                        end
                    end
                end
            end
        end
    end

    if r1 and r2 and r1 > r2 then r1, r2 = r2, r1 end

    if not r1 then
        local mid = (rx_l + rx_r) * 0.5
        if eval_sphere_ndotl(mid, ry, ry2_1, ry_bcy_bcz, bcx, bcy, bcz, c_sph, inv_rad, slx, sly, slz) <= T then
            return rx_l, rx_r, nil, nil
        end
        return nil, nil, nil, nil
    elseif not r2 then
        local mid = (rx_l + r1) * 0.5
        if eval_sphere_ndotl(mid, ry, ry2_1, ry_bcy_bcz, bcx, bcy, bcz, c_sph, inv_rad, slx, sly, slz) <= T then
            return rx_l, r1, nil, nil
        else
            return r1, rx_r, nil, nil
        end
    else
        local mid = (rx_l + r1) * 0.5
        if eval_sphere_ndotl(mid, ry, ry2_1, ry_bcy_bcz, bcx, bcy, bcz, c_sph, inv_rad, slx, sly, slz) <= T then
            return rx_l, r1, r2, rx_r
        else
            return r1, r2, nil, nil
        end
    end
end

local function emit_rx_span(a, b, y, h_row, focal_p2, cx_p2, min_x, max_x, op, fill_rect, fill_dither)
    if not a or not b then return end
    local lx = max(min_x, floor(cx_p2 + a * focal_p2 + 0.5))
    local rx = min(max_x, floor(cx_p2 + b * focal_p2 + 0.5))
    if rx >= lx then
        if op >= 15 then
            fill_rect(lx, y, rx - lx + 1, h_row, pal.COL_VOID, 2)
        else
            fill_dither(lx, y, rx - lx + 1, h_row, pal.COL_VOID, op, 2)
        end
    end
end

local function draw_planet_analytical_dither(state, b, sx, sy, ir, focal_p2, cx_p2, cy_p2, slx, sly, slz, occ_cam, min_x, min_y, max_x, max_y)
    local vdp = _G.vdp
    local fill_rect, fill_dither = vdp.fill_rect, vdp.fill_rect_dither
    if not fill_dither or ir < 5 then return end

    local has_ring = b.has_ring == true
    local rnx, rny, rnz = 0, 1, 0
    if has_ring then
        rnx, rny, rnz = math3d.dir_to_cam(state, b.ring_nx or 0.15, b.ring_ny or 0.96, b.ring_nz or 0.22)
    end
    local rad = b.rad * 1.003
    local inv_rad = 1.0 / rad
    local r_in2, r_out2 = (b.rad * 1.30)^2, (b.rad * 2.08)^2
    local bcx, bcy, bcz = b.cx_o, b.cy_o, b.cz
    local c_sph = bcx * bcx + bcy * bcy + bcz * bcz - rad * rad
    if c_sph <= 0 then return end

    local pad_r = max(6, floor(ir * 1.35) + 4)
    local y0 = max(min_y, sy - pad_r)
    local y1 = min(max_y, sy + pad_r)
    if y1 < y0 then return end

    local inv_f = 1.0 / focal_p2
    local step_y = (ir >= 140) and 2 or 1
    local has_occ = (occ_cam ~= nil and #occ_cam > 0)
    local needs_extra_shadow = has_ring or has_occ
    local ring_shadow_fn = lighting.ring_shadow_factor
    local eclipse_fn = lighting.sphere_eclipse_factor
    local A_s = bcx * bcx - c_sph
    local step_x = max(3, floor(ir / 24))

    for y = y0, y1, step_y do
        local h_row = min(step_y, y1 - y + 1)
        local ry = ((y + (h_row - 1) * 0.5) - cy_p2) * inv_f
        local ry2_1 = ry * ry + 1.0
        local ry_bcy_bcz = ry * bcy + bcz

        local B_s = bcx * ry_bcy_bcz
        local C_s = ry_bcy_bcz * ry_bcy_bcz - ry2_1 * c_sph
        local D_s = B_s * B_s - A_s * C_s
        if D_s > 0.0 and A_s < -1e-6 then
            local sd_s = sqrt(D_s)
            local rx_l = (-B_s + sd_s) / A_s
            local rx_r = (-B_s - sd_s) / A_s
            if rx_l > rx_r then rx_l, rx_r = rx_r, rx_l end

            -- 3 smooth, round analytical Bayer-dithered terminator bands + solid pitch-black umbra
            local o1a, o1b, o2a, o2b = solve_persp_shadow_spans(rx_l, rx_r, ry, ry2_1, ry_bcy_bcz, bcx, bcy, bcz, rad, c_sph, inv_rad, slx, sly, slz, 0.22)
            emit_rx_span(o1a, o1b, y, h_row, focal_p2, cx_p2, min_x, max_x, 5, fill_rect, fill_dither)
            emit_rx_span(o2a, o2b, y, h_row, focal_p2, cx_p2, min_x, max_x, 5, fill_rect, fill_dither)

            local m1a, m1b, m2a, m2b = solve_persp_shadow_spans(rx_l, rx_r, ry, ry2_1, ry_bcy_bcz, bcx, bcy, bcz, rad, c_sph, inv_rad, slx, sly, slz, 0.04)
            emit_rx_span(m1a, m1b, y, h_row, focal_p2, cx_p2, min_x, max_x, 10, fill_rect, fill_dither)
            emit_rx_span(m2a, m2b, y, h_row, focal_p2, cx_p2, min_x, max_x, 10, fill_rect, fill_dither)

            local u1a, u1b, u2a, u2b = solve_persp_shadow_spans(rx_l, rx_r, ry, ry2_1, ry_bcy_bcz, bcx, bcy, bcz, rad, c_sph, inv_rad, slx, sly, slz, -0.14)
            emit_rx_span(u1a, u1b, y, h_row, focal_p2, cx_p2, min_x, max_x, 15, fill_rect, fill_dither)
            emit_rx_span(u2a, u2b, y, h_row, focal_p2, cx_p2, min_x, max_x, 15, fill_rect, fill_dither)

            -- Ring & moon eclipse shadows on the lit hemisphere
            if needs_extra_shadow then
                local xl_row = max(min_x, floor(cx_p2 + rx_l * focal_p2 + 0.5))
                local xr_row = min(max_x, floor(cx_p2 + rx_r * focal_p2 + 0.5))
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

local function draw_planet_3d_tex(state, b, focal, cx_p1, cy_p1, ax_w, ay_w, az_w, slx, sly, slz, tex_id, lon_segs, lat_segs, self_lit, occ_cam, skip_tri_shadow)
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
            SP_X[idx] = bcx + (wx * rrx + wy * rry + wz * rrz)
            SP_Y[idx] = bcy - (wx * uux + wy * uuy + wz * uuz)
            SP_Z[idx] = bcz + (wx * ffx + wy * ffy + wz * ffz)
            SP_U[idx], SP_V[idx] = u, v
            idx = idx + 1
        end
    end

    local function emit_tri(ia, ib, ic, dither_idx)
        local x0, y0, z0 = SP_X[ia], SP_Y[ia], SP_Z[ia]
        local x1, y1, z1 = SP_X[ib], SP_Y[ib], SP_Z[ib]
        local x2, y2, z2 = SP_X[ic], SP_Y[ic], SP_Z[ic]
        if z0 < 1.0 and z1 < 1.0 and z2 < 1.0 then return end
        local e1x, e1y, e1z = x1 - x0, y1 - y0, z1 - z0
        local e2x, e2y, e2z = x2 - x0, y2 - y0, z2 - z0
        local nx = e1y * e2z - e1z * e2y
        local ny = e1z * e2x - e1x * e2z
        local nz = e1x * e2y - e1y * e2x
        local n_dot_v = nx * x0 + ny * y0 + nz * z0
        if n_dot_v < 0 then
            local nl = sqrt(nx * nx + ny * ny + nz * nz)
            local inv_nl = (nl > 1e-5) and (1.0 / nl) or 0.0
            local nnx, nny, nnz = nx * inv_nl, ny * inv_nl, nz * inv_nl
            local mx, my, mz = (x0 + x1 + x2) * 0.3333, (y0 + y1 + y2) * 0.3333, (z0 + z1 + z2) * 0.3333
            if self_lit then
                local vl = sqrt(mx * mx + my * my + mz * mz)
                local ndotv = (vl > 1e-5) and max(0.0, min(1.0, -(nnx * mx + nny * my + nnz * mz) / vl)) or 1.0
                local band = floor(max(5, min(8, 5.5 + ndotv * 2.9 + lighting.bayer_offset(dither_idx) * 0.6)) + 0.5)
                emit_tri_tex_clipped(
                    x0, y0, z0, SP_U[ia], SP_V[ia],
                    x1, y1, z1, SP_U[ib], SP_V[ib],
                    x2, y2, z2, SP_U[ic], SP_V[ic],
                    tex_id, band, 15, focal, cx_p1, cy_p1, draw_tri_tex
                )
            elseif skip_tri_shadow then
                emit_tri_tex_clipped(
                    x0, y0, z0, SP_U[ia], SP_V[ia],
                    x1, y1, z1, SP_U[ib], SP_V[ib],
                    x2, y2, z2, SP_U[ic], SP_V[ic],
                    tex_id, 5, 15, focal, cx_p1, cy_p1, draw_tri_tex
                )
            else
                local band, sh_op = lighting.planet_face_shade(
                    mx - bcx, my - bcy, mz - bcz, nnx, nny, nnz, slx, sly, slz,
                    b.has_ring, rnx, rny, rnz, r_in2, r_out2,
                    occ_cam, bcx, bcy, bcz, dither_idx
                )
                emit_tri_tex_clipped(
                    x0, y0, z0, SP_U[ia], SP_V[ia],
                    x1, y1, z1, SP_U[ib], SP_V[ib],
                    x2, y2, z2, SP_U[ic], SP_V[ic],
                    tex_id, band, 15, focal, cx_p1, cy_p1, draw_tri_tex
                )
                if sh_op > 0 and draw_tri and z0 >= 1.0 and z1 >= 1.0 and z2 >= 1.0 then
                    draw_tri(
                        cx_p1 + (x0 / z0) * focal, cy_p1 + (y0 / z0) * focal, z_map(z0 * 0.995),
                        cx_p1 + (x1 / z1) * focal, cy_p1 + (y1 / z1) * focal, z_map(z1 * 0.995),
                        cx_p1 + (x2 / z2) * focal, cy_p1 + (y2 / z2) * focal, z_map(z2 * 0.995),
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

function M.render_bodies(state, cx, cy, cw, view_h, focal, cx_p1, cy_p1)
    local list = state.dist_circles
    if not list or #list == 0 then return end
    local vdp, sys = _G.vdp, _G.sys
    local fill, draw_rect = vdp.fill_rect, vdp.draw_rect
    local min_x, min_y = cx + 2, cy + 2
    local max_x, max_y = cx + cw - 3, cy + view_h - 3
    local focal_p2, cx_p2, cy_p2 = focal * 3.0, cx_p1 * 3.0, cy_p1 * 3.0
    local hw_3d = (vdp.draw_tri_tex and vdp.clear_zbuffer and vdp.load_texture) and true or false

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
        local cull_r = b.has_ring and (ir * 2.2) or ir

        if sx + cull_r >= min_x and sx - cull_r <= max_x and sy + cull_r >= min_y and sy - cull_r <= max_y then
            local base_col = b.col or pal.COL_AZURE_1
            local sdx, sdy, sdz, slx, sly, slz = lighting.star_dir(state, b.x, b.y, b.z)

            -- Collect nearby planetary/lunar occluders for eclipse shadows
            local oc = 0
            if not b.self_lit and #list > 1 then
                for j = 1, #list do
                    local ob = list[j]
                    if ob ~= b and not ob.self_lit then
                        oc = oc + 1
                        local c_entry = OCC_CAM[oc]; if not c_entry then c_entry = {}; OCC_CAM[oc] = c_entry end
                        c_entry.cx, c_entry.cy, c_entry.cz, c_entry.rad = ob.cx_o, ob.cy_o, ob.cz, ob.rad
                        local w_entry = OCC_WORLD[oc]; if not w_entry then w_entry = {}; OCC_WORLD[oc] = w_entry end
                        w_entry.x, w_entry.y, w_entry.z, w_entry.rad = ob.x, ob.y, ob.z, ob.rad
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

            local ci = (sys and sys.cycle_info) and sys.cycle_info() or nil
            local cpu_frac = ci and (ci.cpu_remaining / max(1, ci.cpu_cap)) or 1.0
            local vdp_frac = ci and (ci.vdp_remaining / max(1, ci.vdp_cap)) or 1.0
            local budget_frac = min(cpu_frac, vdp_frac)
            local lod_scale = (budget_frac < 0.20) and 0.55 or ((budget_frac < 0.35) and 0.75 or 1.0)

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

            local drew_3d = false
            if pl_tex then
                local lon_s, lat_s
                if r_raw >= 45.0 then
                    lon_s, lat_s = 26, 15
                elseif r_raw >= 16.0 then
                    lon_s, lat_s = 16, 10
                elseif r_raw >= 6.0 then
                    lon_s, lat_s = 10, 6
                else
                    lon_s, lat_s = 6, 4
                end
                if lod_scale < 1.0 then
                    lon_s = max(6, floor(lon_s * lod_scale + 0.5))
                    lat_s = max(4, floor(lat_s * lod_scale + 0.5))
                end
                local use_analytical = (not b.self_lit) and (vdp.fill_rect_dither ~= nil) and (ir >= 6) and (b.cz > b.rad * 0.85) and (budget_frac > 0.14)
                drew_3d = draw_planet_3d_tex(state, b, focal_p2, cx_p2, cy_p2, ax_w, ay_w, az_w, slx, sly, slz, pl_tex, lon_s, lat_s, b.self_lit, (oc > 0) and OCC_CAM or nil, use_analytical)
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
