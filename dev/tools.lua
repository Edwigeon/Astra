-- =============================================================================
-- Astra Dev Tools: Interactive 3D Model, Texture, Lighting & Shading Lab
-- =============================================================================
local load_mod = _G._astra_load_mod or require
local pal      = load_mod("data/palette.dat")
local math3d   = load_mod("core/math3d")
local meshes   = load_mod("assets/meshes")
local raster3d = load_mod("render/raster3d")
local planets3d= load_mod("render/planets3d")
local lighting = load_mod("render/lighting")
local draw2d   = load_mod("render/draw2d")
local sfx      = load_mod("assets/audio")

local M = {}

local floor, min, max, sqrt, sin, cos, pi = math.floor, math.min, math.max, math.sqrt, math.sin, math.cos, math.pi

local SUBJECTS = {
    { kind = "planet", name = "PLANET 1 (ROCKY)",   tex = "planet_eq_1.simg", key = "planet_eq_1", pal_idx = 1 },
    { kind = "planet", name = "PLANET 2 (OCEAN)",   tex = "planet_eq_2.simg", key = "planet_eq_2", pal_idx = 2 },
    { kind = "planet", name = "PLANET 3 (GAS)",     tex = "planet_eq_3.simg", key = "planet_eq_3", pal_idx = 3 },
    { kind = "planet", name = "PLANET 4 (ICE)",     tex = "planet_eq_4.simg", key = "planet_eq_4", pal_idx = 4 },
    { kind = "planet", name = "PLANET 5 (DESERT)",  tex = "planet_eq_5.simg", key = "planet_eq_5", pal_idx = 5 },
    { kind = "star",   name = "STAR 1 (YELLOW)",    tex = "star_eq_1.simg",   key = "star_eq_1",   col = pal.COL_GOLD },
    { kind = "star",   name = "STAR 2 (BLUE)",      tex = "star_eq_2.simg",   key = "star_eq_2",   col = pal.COL_CYAN },
    { kind = "star",   name = "STAR 3 (RED)",       tex = "star_eq_3.simg",   key = "star_eq_3",   col = pal.COL_CRIMSON_3 },
    { kind = "mesh",   name = "SHIP: TALON",        mesh = meshes.TALON,      sc = 1.6 },
    { kind = "mesh",   name = "STATION: CORIOLIS",  mesh = meshes.CORIOLIS,   sc = 1.2 },
    { kind = "mesh",   name = "STATION: OUTPOST",   mesh = meshes.OUTPOST,    sc = 1.4 },
    { kind = "mesh",   name = "STATION: LOW-POLY",  mesh = meshes.STATION_LOW,sc = 1.4 },
    { kind = "mesh",   name = "ASTEROID: ROCK",     mesh = meshes.ROCK,       sc = 2.4 },
    { kind = "mesh",   name = "CARGO POD",          mesh = meshes.CARGO,      sc = 2.8 },
}

local SHADE_MODES = { "ANALYTICAL", "BAYER", "FLAT_LUT", "UNLIT" }
local LOD_PRESETS = {
    { label = "24x14", lon = 24, lat = 14 },
    { label = "20x12", lon = 20, lat = 12 },
    { label = "16x10", lon = 16, lat = 10 },
    { label = "12x8",  lon = 12, lat = 8  },
    { label = "8x5",   lon = 8,  lat = 5  },
}

local function ensure_dev(state)
    if not state.dev then
        state.dev = {
            sub_idx = 1,
            tex_idx = 1,
            shade_idx = 1,
            lod_idx = 2,
            rings = false,
            moon_eclipse = false,
            auto_spin = true,
            auto_light = false,
            light_az = 0.65,
            light_el = 0.25,
            rot_x = 0.22,
            rot_y = 0.0,
            zoom = 1.0,
            time = 0.0,
        }
    end
    return state.dev
end

function M.enter(state)
    ensure_dev(state)
    state.phase = "DEV_TOOLS"
    state.menu_sub = nil
    state.help_open = false
end

function M.exit(state)
    local vdp = _G.vdp
    if M._tex_cache and vdp and vdp.free_texture then
        for _, tid in pairs(M._tex_cache) do
            if type(tid) == "number" then pcall(vdp.free_texture, tid) end
        end
    end
    M._tex_cache = {}
    if planets3d and planets3d.free_textures then
        planets3d.free_textures()
    end
    state.phase = "TITLE"
    state.menu_sub = nil
    state.menu_cursor = 1
end

function M.step(state, dt)
    local d = ensure_dev(state)
    d.time = d.time + dt
    if d.auto_spin then
        d.rot_y = (d.rot_y + dt * 0.45) % (pi * 2.0)
    end
    if d.auto_light then
        d.light_az = (d.light_az + dt * 0.70) % (pi * 2.0)
    end
    local input = _G.input
    if input and input.pointer_down and input.pointer_down("LEFT") and input.pointer_pos then
        local px, py = input.pointer_pos()
        if py > 40 and py < 395 then
            d.light_az = ((px / 720.0) - 0.5) * pi * 2.2
            d.light_el = -((py / 432.0) - 0.5) * pi * 0.95
        end
    end
end

local function load_dev_tex(key, fname)
    local vdp, fs = _G.vdp, _G.fs
    if not (vdp and vdp.load_texture) then return nil end
    M._tex_cache = M._tex_cache or {}
    if M._tex_cache[key] ~= nil then return M._tex_cache[key] or nil end
    local candidates = {
        (_G._astra_base_dir or "user://astra/") .. "assets/textures/" .. fname,
        "user://Astra/assets/textures/" .. fname,
        "user://astra/assets/textures/" .. fname,
        "cart://assets/textures/" .. fname,
    }
    for _, p in ipairs(candidates) do
        if not (fs and fs.exists) or fs.exists(p) then
            local ok, tid = pcall(vdp.load_texture, p)
            if ok and tid then
                M._tex_cache[key] = tid
                return tid
            end
        end
    end
    M._tex_cache[key] = false
    return nil
end

local function draw_sphere_lab(d, sub, cx_p1, cy_p1, focal_p2, cx_p2, cy_p2, slx, sly, slz)
    local vdp = _G.vdp
    local draw_tri_tex = vdp.draw_tri_tex
    if not draw_tri_tex then return end

    local tex_key = sub.key
    local tex_file = sub.tex
    if d.tex_idx and d.tex_idx > 1 and sub.kind ~= "mesh" then
        local ov = SUBJECTS[d.tex_idx]
        if ov and ov.tex then tex_key, tex_file = ov.key, ov.tex end
    end
    local pl_tex = load_dev_tex(tex_key, tex_file)
    if not pl_tex then return end

    local shade_mode = SHADE_MODES[d.shade_idx] or "BAYER"
    local shadow_tex = (shade_mode == "BAYER" and sub.kind ~= "star") and load_dev_tex("shadow_grad", "shadow_grad.simg") or nil
    local lod = LOD_PRESETS[d.lod_idx] or LOD_PRESETS[2]
    local lon_s, lat_s = lod.lon, lod.lat

    local rad = 120.0
    local z_dist = 360.0 / max(0.35, min(3.0, d.zoom))
    local ax_w, ay_w, az_w = math3d.v_norm(0.12, 0.98, 0.16)
    local u_x, u_y, u_z = math3d.v_norm(math3d.v_cross(0, 1, 0, ax_w, ay_w, az_w))
    local v_x, v_y, v_z = math3d.v_cross(ax_w, ay_w, az_w, u_x, u_y, u_z)

    local spin = d.rot_y
    local crx, srx = cos(d.rot_x), sin(d.rot_x)
    local stride = lon_s + 1
    local sx_a, sy_a, sz_a, su_a, sv_a, sl_a = {}, {}, {}, {}, {}, {}
    local idx = 1

    local rnx, rny, rnz = ax_w, ay_w, az_w
    local rny_t = rny * crx - rnz * srx
    local rnz_t = rny * srx + rnz * crx
    local r_in2, r_out2 = (rad * 1.30)^2, (rad * 2.08)^2

    local occ_cam = nil
    local moon_cx, moon_cy, moon_cz, moon_rad = 0, 0, 0, 26.0
    if d.moon_eclipse and sub.kind ~= "star" then
        local ma = d.time * 0.85
        local mr = rad * 2.15
        local mwx, mwy, mwz = cos(ma) * mr, sin(ma * 0.7) * 28.0, sin(ma) * mr
        local mpy = mwy * crx - mwz * srx
        local mpz = mwy * srx + mwz * crx
        moon_cx, moon_cy, moon_cz = mwx, -mpy, z_dist + mpz
        occ_cam = { { cx = moon_cx, cy = moon_cy, cz = moon_cz, rad = moon_rad } }
    end

    for j = 0, lat_s do
        local v = j / lat_s
        local lat = (v - 0.5) * pi
        local clat, slat = cos(lat), sin(lat)
        local srad = slat * rad
        local r_lat = clat * rad
        for i = 0, lon_s do
            local u = i / lon_s
            local lon = u * pi * 2.0 + spin
            local clon, slon = cos(lon), sin(lon)
            local px = (u_x * clon + v_x * slon) * r_lat + ax_w * srad
            local py = (u_y * clon + v_y * slon) * r_lat + ay_w * srad
            local pz = (u_z * clon + v_z * slon) * r_lat + az_w * srad
            local py_t = py * crx - pz * srx
            local pz_t = py * srx + pz * crx
            sx_a[idx] = px
            sy_a[idx] = -py_t
            sz_a[idx] = z_dist + pz_t
            su_a[idx], sv_a[idx] = u, v
            sl_a[idx] = lighting.planet_vertex_u(
                px, -py_t, pz_t, 1.0 / rad, slx, sly, slz,
                d.rings and sub.kind ~= "star", rnx, -rny_t, rnz_t, r_in2, r_out2,
                occ_cam, 0, 0, z_dist
            )
            idx = idx + 1
        end
    end

    local function z_m(z) return max(0.011, z * 0.01) end

    local function emit(ia, ib, ic, d_idx)
        local x0, y0, z0 = sx_a[ia], sy_a[ia], sz_a[ia]
        local x1, y1, z1 = sx_a[ib], sy_a[ib], sz_a[ib]
        local x2, y2, z2 = sx_a[ic], sy_a[ic], sz_a[ic]
        if z0 < 2.0 or z1 < 2.0 or z2 < 2.0 then return end
        local e1x, e1y, e1z = x1 - x0, y1 - y0, z1 - z0
        local e2x, e2y, e2z = x2 - x0, y2 - y0, z2 - z0
        local nx = e1y * e2z - e1z * e2y
        local ny = e1z * e2x - e1x * e2z
        local nz = e1x * e2y - e1y * e2x
        if (nx * x0 + ny * y0 + nz * z0) < 0 then
            local p0x, p0y = cx_p2 + (x0 / z0) * focal_p2, cy_p2 + (y0 / z0) * focal_p2
            local p1x, p1y = cx_p2 + (x1 / z1) * focal_p2, cy_p2 + (y1 / z1) * focal_p2
            local p2x, p2y = cx_p2 + (x2 / z2) * focal_p2, cy_p2 + (y2 / z2) * focal_p2
            if sub.kind == "star" or shade_mode == "UNLIT" or shade_mode == "ANALYTICAL" then
                local band = (sub.kind == "star") and 7 or 5
                draw_tri_tex(p0x, p0y, z_m(z0), su_a[ia], sv_a[ia], p1x, p1y, z_m(z1), su_a[ib], sv_a[ib], p2x, p2y, z_m(z2), su_a[ic], sv_a[ic], pl_tex, band, 2, 15, false, false)
            elseif shade_mode == "BAYER" then
                local nl = sqrt(nx * nx + ny * ny + nz * nz)
                local inv_nl = (nl > 1e-5) and (1.0 / nl) or 0.0
                local nnx, nny, nnz = nx * inv_nl, ny * inv_nl, nz * inv_nl
                local mx, my, mz = (x0 + x1 + x2) * 0.3333, (y0 + y1 + y2) * 0.3333, (z0 + z1 + z2) * 0.3333
                local band, sh_op = lighting.planet_face_shade(
                    mx, my, mz - z_dist, nnx, nny, nnz, slx, sly, slz,
                    d.rings and sub.kind ~= "star", rnx, -rny_t, rnz_t, r_in2, r_out2,
                    occ_cam, 0, 0, z_dist, d_idx
                )
                draw_tri_tex(p0x, p0y, z_m(z0), su_a[ia], sv_a[ia], p1x, p1y, z_m(z1), su_a[ib], sv_a[ib], p2x, p2y, z_m(z2), su_a[ic], sv_a[ic], pl_tex, band, 2, 15, false, false)
                if sh_op > 0 and vdp.draw_tri then
                    vdp.draw_tri(
                        p0x, p0y, z_m(z0 * 0.995),
                        p1x, p1y, z_m(z1 * 0.995),
                        p2x, p2y, z_m(z2 * 0.995),
                        pal.COL_BLACK, 0, 2, sh_op, false
                    )
                end
            else
                local nl = sqrt(nx * nx + ny * ny + nz * nz)
                local ndotl = (nl > 1e-5) and ((nx * slx + ny * sly + nz * slz) / nl) or 0
                local band = floor(max(0, min(8, 3.8 + ndotl * 4.5 + lighting.bayer_offset(d_idx))) + 0.5)
                draw_tri_tex(p0x, p0y, z_m(z0), su_a[ia], sv_a[ia], p1x, p1y, z_m(z1), su_a[ib], sv_a[ib], p2x, p2y, z_m(z2), su_a[ic], sv_a[ic], pl_tex, band, 2, 15, false, false)
            end
        end
    end

    for j = 0, lat_s - 1 do
        local r0, r1 = j * stride + 1, (j + 1) * stride + 1
        for i = 0, lon_s - 1 do
            local p00, p10, p01, p11 = r0 + i, r0 + i + 1, r1 + i, r1 + i + 1
            if j > 0 then emit(p00, p11, p10, i + j * 2) end
            if j < lat_s - 1 then emit(p00, p01, p11, i + j * 2 + 1) end
        end
    end

    if shade_mode == "ANALYTICAL" and sub.kind ~= "star" and vdp.fill_rect_dither then
        local ir = floor((rad / z_dist) * focal_p2 + 0.5)
        local sx, sy = floor(cx_p2 + 0.5), floor(cy_p2 + 0.5)
        if ir >= 6 then
            local y0, y1 = max(28, sy - ir), min(396, sy + ir)
            local r2, inv_r = ir * ir, 1.0 / ir
            local step_y = max(2, floor(ir / 26))
            for y = y0, y1, step_y do
                local dy = y - sy
                local hw = floor(sqrt(max(0, r2 - dy * dy)) + 0.5)
                local xl, xr = max(2, sx - hw), min(717, sx + hw)
                if xr >= xl then
                    local ny_c = dy * inv_r
                    local ny2 = ny_c * ny_c
                    local h_row = min(step_y, y1 - y + 1)
                    local step_x = max(3, floor((xr - xl) / 14))
                    local run_x, run_op = xl, -1
                    for x = xl, xr, step_x do
                        local nx_c = (x - sx) * inv_r
                        local nz_c = -sqrt(max(0.0, 1.0 - nx_c * nx_c - ny2))
                        local op = lighting.analytical_sphere_shadow(
                            nx_c, ny_c, nz_c, rad, slx, sly, slz,
                            d.rings, rnx, -rny_t, rnz_t, r_in2, r_out2,
                            occ_cam, 0, 0, z_dist
                        )
                        if op ~= run_op then
                            if run_op > 0 and x > run_x then
                                vdp.fill_rect_dither(run_x, y, x - run_x, h_row, pal.COL_BLACK, run_op, 2)
                            end
                            run_x, run_op = x, op
                        end
                    end
                    if run_op > 0 and xr >= run_x then
                        vdp.fill_rect_dither(run_x, y, xr - run_x + 1, h_row, pal.COL_BLACK, run_op, 2)
                    end
                end
            end
        end
    end

    if d.moon_eclipse and sub.kind ~= "star" and vdp.draw_tri then
        local msx, msy = cx_p2 + (moon_cx / moon_cz) * focal_p2, cy_p2 + (moon_cy / moon_cz) * focal_p2
        local mr_px = (moon_rad / moon_cz) * focal_p2
        local mzb = z_m(moon_cz)
        local m_ef = lighting.sphere_eclipse_factor(moon_cx, moon_cy, moon_cz, slx, sly, slz, 0, 0, z_dist, rad)
        local mband = floor(max(0, min(7, 2 + m_ef * 5)) + 0.5)
        for s = 0, 9 do
            local a0, a1 = (s / 10) * pi * 2, ((s + 1) / 10) * pi * 2
            vdp.draw_tri(msx, msy, mzb, msx + cos(a0) * mr_px, msy + sin(a0) * mr_px, mzb, msx + cos(a1) * mr_px, msy + sin(a1) * mr_px, mzb, pal.COL_SILVER, mband, 2, 15, false)
        end
    end

    if d.rings and sub.kind ~= "star" then
        local ring_tex = load_dev_tex("ring_band", "ring_band.simg")
        if ring_tex then
            local segs = 28
            local r_in, r_out = rad * 1.30, rad * 2.08
            local r_mid = rad * 1.69
            local step = (pi * 2.0) / segs
            local pxi, pyi, pzi, pxo, pyo, pzo
            local p_rx, p_ry, p_rz
            for s = 0, segs do
                local a = (s == segs) and 0 or (s * step)
                local ca, sa = cos(a), sin(a)
                local rx_w, ry_w, rz_w = u_x * ca + v_x * sa, u_y * ca + v_y * sa, u_z * ca + v_z * sa
                local function xform(rr)
                    local px, py, pz = rx_w * rr, ry_w * rr, rz_w * rr
                    local pyt = py * crx - pz * srx
                    local pzt = py * srx + pz * crx
                    return px, -pyt, z_dist + pzt
                end
                local xi, yi, zi = xform(r_in)
                local xo, yo, zo = xform(r_out)
                if s > 0 and zi > 2 and zo > 2 and pzi > 2 and pzo > 2 then
                    local mx = ((p_rx + rx_w) * 0.5) * r_mid
                    local my = ((p_ry + ry_w) * 0.5) * r_mid
                    local mz = ((p_rz + rz_w) * 0.5) * r_mid
                    local my_t = my * crx - mz * srx
                    local mz_t = my * srx + mz * crx
                    local rband, rop = lighting.ring_segment_light(mx, -my_t, mz_t, r_mid, slx, sly, slz, rnx, -rny_t, rnz_t, rad, nil, 0, 0, 0)
                    local six, siy = cx_p2 + (xi / zi) * focal_p2, cy_p2 + (yi / zi) * focal_p2
                    local sox, soy = cx_p2 + (xo / zo) * focal_p2, cy_p2 + (yo / zo) * focal_p2
                    local spix, spiy = cx_p2 + (pxi / pzi) * focal_p2, cy_p2 + (pyi / pzi) * focal_p2
                    local spox, spoy = cx_p2 + (pxo / pzo) * focal_p2, cy_p2 + (pyo / pzo) * focal_p2
                    draw_tri_tex(spix, spiy, z_m(pzi), 0, 0, spox, spoy, z_m(pzo), 1, 0, sox, soy, z_m(zo), 1, 1, ring_tex, rband, 2, rop, false, false)
                    draw_tri_tex(spix, spiy, z_m(pzi), 0, 0, sox, soy, z_m(zo), 1, 1, six, siy, z_m(zi), 0, 1, ring_tex, rband, 2, rop, false, false)
                end
                pxi, pyi, pzi, pxo, pyo, pzo = xi, yi, zi, xo, yo, zo
                p_rx, p_ry, p_rz = rx_w, ry_w, rz_w
            end
        end
    end
end

local function draw_mesh_lab(d, sub, cx_p2, cy_p2, focal_p2, slx, sly, slz)
    local vdp = _G.vdp
    local draw_tri, draw_line_z = vdp.draw_tri, vdp.draw_line_z
    if not draw_tri then return end
    local mesh = sub.mesh
    local verts, faces = mesh.v, mesh.f
    local sc = (sub.sc or 1.4) * 3.2
    local z_dist = 85.0 / max(0.35, min(3.0, d.zoom))
    local crx, srx = cos(d.rot_x), sin(d.rot_x)
    local cry, sry = cos(d.rot_y), sin(d.rot_y)
    local shade_mode = SHADE_MODES[d.shade_idx] or "BAYER"
    local tx, ty, tz = {}, {}, {}

    for i = 1, #verts do
        local p = verts[i]
        local x, y, z = p[1] * sc, p[2] * sc, p[3] * sc
        local x1, z1 = x * cry + z * sry, -x * sry + z * cry
        local y2, z2 = y * crx - z1 * srx, y * srx + z1 * crx
        tx[i], ty[i], tz[i] = x1, -y2, z_dist + z2
    end

    local base_col = mesh.col or pal.COL_CYAN
    local edge_col = mesh.edge or pal.highlight_col(base_col)
    for i = 1, #faces do
        local fc = faces[i]
        local x1, y1, z1 = tx[fc[1]], ty[fc[1]], tz[fc[1]]
        local x2, y2, z2 = tx[fc[2]], ty[fc[2]], tz[fc[2]]
        local x3, y3, z3 = tx[fc[3]], ty[fc[3]], tz[fc[3]]
        if z1 > 2 and z2 > 2 and z3 > 2 then
            local e1x, e1y, e1z = x2 - x1, y2 - y1, z2 - z1
            local e2x, e2y, e2z = x3 - x1, y3 - y1, z3 - z1
            local nx, ny, nz = e1y * e2z - e1z * e2y, e1z * e2x - e1x * e2z, e1x * e2y - e1y * e2x
            if (nx * x1 + ny * y1 + nz * z1) < 0 then
                local band = 5
                if shade_mode ~= "UNLIT" then
                    local mx, my, mz = (x1 + x2 + x3) * 0.3333, (y1 + y2 + y3) * 0.3333, (z1 + z2 + z3) * 0.3333
                    band = lighting.mesh_face_band(nx, ny, nz, mx, my, mz, slx, sly, slz)
                end
                local sx1, sy1, sz1 = cx_p2 + (x1 / z1) * focal_p2, cy_p2 + (y1 / z1) * focal_p2, max(0.011, z1 * 0.01)
                local sx2, sy2, sz2 = cx_p2 + (x2 / z2) * focal_p2, cy_p2 + (y2 / z2) * focal_p2, max(0.011, z2 * 0.01)
                local sx3, sy3, sz3 = cx_p2 + (x3 / z3) * focal_p2, cy_p2 + (y3 / z3) * focal_p2, max(0.011, z3 * 0.01)
                draw_tri(sx1, sy1, sz1, sx2, sy2, sz2, sx3, sy3, sz3, base_col, band, 2, 15, false)
                if draw_line_z then
                    local eb = (band >= 4) and min(8, band + 2) or max(1, band)
                    draw_line_z(sx1, sy1, sz1, sx2, sy2, sz2, edge_col, eb, 2)
                    draw_line_z(sx2, sy2, sz2, sx3, sy3, sz3, edge_col, eb, 2)
                    draw_line_z(sx3, sy3, sz3, sx1, sy1, sz1, edge_col, eb, 2)
                end
            end
        end
    end
end

function M.draw(state, cx, cy, cw, ch)
    local d = ensure_dev(state)
    local vdp, sys = _G.vdp, _G.sys
    local fill, draw_rect, draw_text = vdp.fill_rect, vdp.draw_rect, vdp.draw_text

    vdp.clear_rect(cx, cy, cw, ch, 2)
    local p1_x0, p1_y0 = max(0, floor(cx / 3)), max(0, floor(cy / 3))
    local p1_x1, p1_y1 = min(239, math.ceil((cx + cw) / 3) - 1), min(143, math.ceil((cy + ch) / 3) - 1)
    vdp.fill_rect(p1_x0, p1_y0, max(1, p1_x1 - p1_x0 + 1), max(1, p1_y1 - p1_y0 + 1), pal.COL_BLACK, 1)

    if vdp.clear_zbuffer and vdp.set_ztest then
        vdp.clear_zbuffer(2)
        vdp.set_ztest(true, 2)
    end

    local cx_p1, cy_p1 = cx / 3.0 + (cw / 6.0), cy / 3.0 + (ch / 6.0)
    local focal = (ch / 3.0) * 1.15
    local focal_p2, cx_p2, cy_p2 = focal * 3.0, cx_p1 * 3.0, cy_p1 * 3.0

    local slx = cos(d.light_el) * sin(d.light_az)
    local sly = -sin(d.light_el)
    local slz = cos(d.light_el) * cos(d.light_az)
    slx, sly, slz = math3d.v_norm(slx, sly, slz)

    local sub = SUBJECTS[d.sub_idx] or SUBJECTS[1]
    if sub.kind == "mesh" then
        draw_mesh_lab(d, sub, cx_p2, cy_p2, focal_p2, slx, sly, slz)
    else
        draw_sphere_lab(d, sub, cx_p1, cy_p1, focal_p2, cx_p2, cy_p2, slx, sly, slz)
    end

    if vdp.set_ztest then vdp.set_ztest(false, 2) end

    -- Light direction widget (top-right)
    local lcx, lcy = cx + cw - 42, cy + 56
    draw_rect(lcx - 24, lcy - 24, 48, 48, pal.COL_SLATE_2, 2)
    fill(lcx - 1, lcy - 1, 3, 3, pal.COL_CYAN, 2)
    local lpx, lpy = lcx + floor(slx * 18 + 0.5), lcy + floor(sly * 18 + 0.5)
    draw2d.draw_line_p2(lcx, lcy, lpx, lpy, pal.COL_GOLD, lcx - 22, lcy - 22, lcx + 22, lcy + 22)
    fill(lpx - 2, lpy - 2, 5, 5, pal.COL_GOLD, 2)
    draw_text("LIGHT", lcx - 20, lcy + 27, 1, pal.COL_GOLD, 2)

    -- Top info bar
    fill(cx, cy, cw, 28, pal.COL_BLACK, 2)
    draw_rect(cx, cy, cw, 28, pal.COL_CYAN, 2)
    draw_text(string.format("DEV TOOLS [%d/%d] %s", d.sub_idx, #SUBJECTS, sub.name), cx + 8, cy + 5, 1, pal.COL_CYAN, 2)
    local lod = LOD_PRESETS[d.lod_idx] or LOD_PRESETS[2]
    local ci = (sys and sys.cycle_info) and sys.cycle_info() or nil
    local vdp_k = ci and floor((ci.vdp_cap - ci.vdp_remaining) / 1000) or 0
    draw_text(string.format("SHADE:%s  LOD:%s  ZOOM:%.1fX  VDP:%dK", SHADE_MODES[d.shade_idx], lod.label, d.zoom, vdp_k), cx + 8, cy + 16, 1, pal.COL_SILVER, 2)

    -- Bottom interactive toolbar
    local by = cy + ch - 34
    fill(cx, by, cw, 34, pal.COL_BLACK, 2)
    draw_rect(cx, by, cw, 34, pal.COL_SLATE_3, 2)
    draw_text("[Q/E]MODEL [T]TEX [B]SHADE [R]RING [M]MOON [V]LOD [P]SPIN [L]ORBIT [WASD/DRAG]LIGHT [ESC]BACK", cx + 6, by + 4, 1, pal.COL_GOLD, 2)

    local btns = {
        "< PREV", "NEXT >", "TEX", "SHADE", "RING", "MOON", "SPIN", "LIGHT", "EXIT"
    }
    local bw = floor((cw - 16) / #btns)
    for i = 1, #btns do
        local bx = cx + 8 + (i - 1) * bw
        fill(bx, by + 16, bw - 4, 14, pal.COL_AZURE_1, 2)
        draw_rect(bx, by + 16, bw - 4, 14, pal.COL_CYAN, 2)
        draw_text(btns[i], bx + floor((bw - 4) * 0.5) - (#btns[i] * 4), by + 19, 1, pal.COL_WHITE, 2)
    end
end

function M.handle_key(state, key, is_special)
    local d = ensure_dev(state)
    local k = type(key) == "string" and key:lower() or ""
    if k == "escape" or k == "esc" then M.exit(state); sfx.play_sfx(state, "ui_click"); return true end
    if not is_special then
        if k == "q" then d.sub_idx = ((d.sub_idx - 2) % #SUBJECTS) + 1; d.tex_idx = 1; sfx.play_sfx(state, "ui_click")
        elseif k == "e" then d.sub_idx = (d.sub_idx % #SUBJECTS) + 1; d.tex_idx = 1; sfx.play_sfx(state, "ui_click")
        elseif k == "t" then d.tex_idx = (d.tex_idx % 8) + 1; sfx.play_sfx(state, "ui_click")
        elseif k == "b" then d.shade_idx = (d.shade_idx % #SHADE_MODES) + 1; sfx.play_sfx(state, "ui_click")
        elseif k == "v" then d.lod_idx = (d.lod_idx % #LOD_PRESETS) + 1; sfx.play_sfx(state, "ui_click")
        elseif k == "r" then d.rings = not d.rings; sfx.play_sfx(state, "ui_click")
        elseif k == "m" then d.moon_eclipse = not d.moon_eclipse; sfx.play_sfx(state, "ui_click")
        elseif k == "p" then d.auto_spin = not d.auto_spin; sfx.play_sfx(state, "ui_click")
        elseif k == "l" then d.auto_light = not d.auto_light; sfx.play_sfx(state, "ui_click")
        elseif k == "a" then d.light_az = d.light_az - 0.18
        elseif k == "d" then d.light_az = d.light_az + 0.18
        elseif k == "w" then d.light_el = min(1.3, d.light_el + 0.15)
        elseif k == "s" then d.light_el = max(-1.3, d.light_el - 0.15)
        elseif k == "z" or k == "-" then d.zoom = max(0.35, d.zoom - 0.15)
        elseif k == "x" or k == "=" then d.zoom = min(3.0, d.zoom + 0.15) end
    else
        if k == "left" then d.rot_y = d.rot_y - 0.15; d.auto_spin = false
        elseif k == "right" then d.rot_y = d.rot_y + 0.15; d.auto_spin = false
        elseif k == "up" then d.rot_x = min(1.2, d.rot_x + 0.12)
        elseif k == "down" then d.rot_x = max(-1.2, d.rot_x - 0.12)
        elseif k == "backspace" then d.rot_x, d.rot_y, d.zoom, d.light_az, d.light_el = 0.22, 0.0, 1.0, 0.65, 0.25 end
    end
    return true
end

function M.handle_scroll(state, wy)
    local d = ensure_dev(state)
    d.zoom = max(0.35, min(3.0, d.zoom + (wy > 0 and 0.15 or -0.15)))
end

function M.handle_click(state, cw, ch, lx, ly)
    local d = ensure_dev(state)
    if ly >= ch - 20 then
        local bw = floor((cw - 16) / 9)
        local bi = floor((lx - 8) / bw) + 1
        if bi == 1 then d.sub_idx = ((d.sub_idx - 2) % #SUBJECTS) + 1; d.tex_idx = 1
        elseif bi == 2 then d.sub_idx = (d.sub_idx % #SUBJECTS) + 1; d.tex_idx = 1
        elseif bi == 3 then d.tex_idx = (d.tex_idx % 8) + 1
        elseif bi == 4 then d.shade_idx = (d.shade_idx % #SHADE_MODES) + 1
        elseif bi == 5 then d.rings = not d.rings
        elseif bi == 6 then d.moon_eclipse = not d.moon_eclipse
        elseif bi == 7 then d.auto_spin = not d.auto_spin
        elseif bi == 8 then d.auto_light = not d.auto_light
        elseif bi == 9 then M.exit(state) end
        sfx.play_sfx(state, "ui_click")
    end
end

return M
