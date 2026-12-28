-- =============================================================================
-- Astra Unified Lighting & Shadow Module (Planets, Rings, Moons & 3D Meshes)
-- =============================================================================
local load_mod = _G._astra_load_mod or require
local math3d   = load_mod("core/math3d")

local M = {}

local floor, abs, min, max, sqrt = math.floor, math.abs, math.min, math.max, math.sqrt

local BAYER_OFFSETS = { -0.38, 0.12, 0.38, -0.12 }

function M.bayer_offset(idx)
    return BAYER_OFFSETS[(idx % 4) + 1]
end

-- Compute normalized world-space and camera-space star direction for a body at (bx, by, bz)
function M.star_dir(state, bx, by, bz)
    local st_x = (state.star and state.star.x) or 0
    local st_y = (state.star and state.star.y) or 0
    local st_z = (state.star and state.star.z) or 0
    local sdx, sdy, sdz = math3d.v_norm(st_x - bx, st_y - by, st_z - bz)
    local slx, sly, slz = math3d.dir_to_cam(state, sdx, sdy, sdz)
    return sdx, sdy, sdz, slx, sly, slz
end

-- Analytical spherical occluder (moon/planet eclipse) shadow factor in [0, 1] (0 = umbra, 1 = lit)
-- Point (px, py, pz) and occluders are in the same coordinate frame as light dir (lx, ly, lz)
function M.sphere_eclipse_factor(px, py, pz, lx, ly, lz, occluder_cx, occluder_cy, occluder_cz, occluder_r)
    local dx = occluder_cx - px
    local dy = occluder_cy - py
    local dz = occluder_cz - pz
    local proj = dx * lx + dy * ly + dz * lz
    if proj <= 0.0 then return 1.0 end
    local d2 = dx * dx + dy * dy + dz * dz
    local perp2 = d2 - proj * proj
    local r_out = occluder_r * 1.18
    if perp2 >= r_out * r_out then return 1.0 end
    local r_in = occluder_r * 0.82
    if perp2 <= r_in * r_in then return 0.15 end
    local p = sqrt(max(0.0, perp2))
    local t = (p - r_in) / max(1e-4, r_out - r_in)
    return 0.15 + t * 0.85
end

-- Analytical ring-on-planet shadow factor in [0, 1] (0.28 = in ring shadow, 1 = clear)
function M.ring_shadow_factor(px_l, py_l, pz_l, slx, sly, slz, rnx, rny, rnz, r_in2, r_out2)
    local denom = slx * rnx + sly * rny + slz * rnz
    if abs(denom) <= 0.04 then return 1.0 end
    local t_hit = -(px_l * rnx + py_l * rny + pz_l * rnz) / denom
    if t_hit <= 0.0 then return 1.0 end
    local hx = px_l + slx * t_hit
    local hy = py_l + sly * t_hit
    local hz = pz_l + slz * t_hit
    local r2 = hx * hx + hy * hy + hz * hz
    if r2 >= r_in2 and r2 <= r_out2 then
        -- Soft inner/outer edge and subtle Cassini-like mid-band translucency
        local frac = (r2 - r_in2) / max(1.0, r_out2 - r_in2)
        if frac > 0.56 and frac < 0.64 then return 0.72 end
        return 0.25
    end
    return 1.0
end

-- Per-vertex illumination u-coordinate in [0.02, 0.98] for shadow_grad.simg Bayer mask
function M.planet_vertex_u(vx_l, vy_l, vz_l, inv_rad, slx, sly, slz, has_ring, rnx, rny, rnz, r_in2, r_out2, occ_list, body_cx, body_cy, body_cz)
    local vnx, vny, vnz = vx_l * inv_rad, vy_l * inv_rad, vz_l * inv_rad
    local ndotl = vnx * slx + vny * sly + vnz * slz

    if has_ring and ndotl > -0.05 then
        local rf = M.ring_shadow_factor(vx_l, vy_l, vz_l, slx, sly, slz, rnx, rny, rnz, r_in2, r_out2)
        if rf < 1.0 then
            ndotl = min(ndotl, -0.35 + rf * 0.55)
        end
    end

    if occ_list and ndotl > -0.05 then
        local px = body_cx + vx_l
        local py = body_cy + vy_l
        local pz = body_cz + vz_l
        for i = 1, #occ_list do
            local o = occ_list[i]
            local ef = M.sphere_eclipse_factor(px, py, pz, slx, sly, slz, o.cx, o.cy, o.cz, o.rad)
            if ef < 1.0 then
                ndotl = min(ndotl, -0.35 + ef * 0.55)
            end
        end
    end

    return max(0.02, min(0.98, (ndotl + 0.35) / 0.90))
end

-- Screen-space Bayer shadow opacity (0 = no shadow, 14 = deep night) + base band for 3D planets
function M.planet_face_shade(vx_l, vy_l, vz_l, nnx, nny, nnz, slx, sly, slz, has_ring, rnx, rny, rnz, r_in2, r_out2, occ_list, body_cx, body_cy, body_cz, dither_idx)
    local ndotl = nnx * slx + nny * sly + nnz * slz

    if has_ring and ndotl > -0.05 then
        local rf = M.ring_shadow_factor(vx_l, vy_l, vz_l, slx, sly, slz, rnx, rny, rnz, r_in2, r_out2)
        if rf < 1.0 then
            ndotl = min(ndotl, -0.35 + rf * 0.55)
        end
    end

    if occ_list and ndotl > -0.05 then
        local px = body_cx + vx_l
        local py = body_cy + vy_l
        local pz = body_cz + vz_l
        for i = 1, #occ_list do
            local o = occ_list[i]
            local ef = M.sphere_eclipse_factor(px, py, pz, slx, sly, slz, o.cx, o.cy, o.cz, o.rad)
            if ef < 1.0 then
                ndotl = min(ndotl, -0.35 + ef * 0.55)
            end
        end
    end

    local dither = M.bayer_offset(dither_idx or 0)
    local base_band = 5
    -- Map ndotl in [-0.35 .. 0.45] -> shadow opacity [14 .. 0]
    if ndotl >= 0.45 then
        return base_band, 0
    end
    local dark_t = max(0.0, min(1.0, (0.45 - ndotl) / 0.80))
    local sh_op = floor(max(0, min(15, dark_t * 15.0 + dither * 0.8)) + 0.5)
    return base_band, sh_op
end

-- Analytical per-point spherical shadow opacity (0..15) with ring & moon eclipse shadows
function M.analytical_sphere_shadow(nx_c, ny_c, nz_c, rad, slx, sly, slz, has_ring, rnx, rny, rnz, r_in2, r_out2, occ_list, bcx, bcy, bcz)
    local ndotl = nx_c * slx + ny_c * sly + nz_c * slz
    local vx_l, vy_l, vz_l = nx_c * rad, ny_c * rad, nz_c * rad

    if has_ring and ndotl > -0.05 then
        local rf = M.ring_shadow_factor(vx_l, vy_l, vz_l, slx, sly, slz, rnx, rny, rnz, r_in2, r_out2)
        if rf < 1.0 then
            ndotl = min(ndotl, -0.35 + rf * 0.55)
        end
    end

    if occ_list and ndotl > -0.05 then
        local px = bcx + vx_l
        local py = bcy + vy_l
        local pz = bcz + vz_l
        for i = 1, #occ_list do
            local o = occ_list[i]
            local ef = M.sphere_eclipse_factor(px, py, pz, slx, sly, slz, o.cx, o.cy, o.cz, o.rad)
            if ef < 1.0 then
                ndotl = min(ndotl, -0.35 + ef * 0.55)
            end
        end
    end

    if ndotl >= 0.42 then return 0 end
    local dark_t = max(0.0, min(1.0, (0.42 - ndotl) / 0.72))
    if dark_t >= 0.92 then return 15 end
    local q = floor(dark_t * 7.0 + 0.5)
    if q <= 0 then return 0 end
    return min(14, q * 2)
end

-- Continuous planetary & lunar shadow coverage across a ring point in [0.0, 1.0]
-- (0.0 = fully illuminated, 1.0 = fully shadowed umbra)
function M.ring_shadow_coverage(mx, my, mz, sdx, sdy, sdz, planet_rad, occ_list, bx, by, bz)
    local cov = 0.0
    local proj = mx * sdx + my * sdy + mz * sdz
    local perp2 = (mx * mx + my * my + mz * mz) - proj * proj
    local r_in = planet_rad * 0.92
    local r_out = planet_rad * 1.12
    local r2_in = r_in * r_in
    local r2_out = r_out * r_out

    if proj < 0.0 and perp2 < r2_out then
        if perp2 <= r2_in then
            cov = 1.0
        else
            local perp = sqrt(max(0.0, perp2))
            cov = max(0.0, min(1.0, (r_out - perp) / max(1e-4, r_out - r_in)))
        end
    end

    if occ_list and cov < 1.0 then
        local wx, wy, wz = bx + mx, by + my, bz + mz
        for i = 1, #occ_list do
            local o = occ_list[i]
            local ef = M.sphere_eclipse_factor(wx, wy, wz, sdx, sdy, sdz, o.x, o.y, o.z, o.rad)
            if ef < 1.0 then
                local ecov = max(0.0, min(1.0, (1.0 - ef) / 0.85))
                if ecov > cov then cov = ecov end
            end
        end
    end

    return cov
end

-- Convert continuous shadow coverage [0.0, 1.0] to discrete SC-32 4x4 Bayer opacity [0..15]
function M.ring_shadow_dither_op(cov)
    if cov <= 0.0 then return 0 end
    if cov >= 1.0 then return 15 end
    return max(0, min(15, floor(cov * 15.0 + 0.5)))
end

-- Ring segment lighting + planet-on-ring shadow with continuous coverage for Bayer dithering
-- Returns: band (0..5), tri_op (always 15 so hardware plotter stays solid), shadow_op (0..15), coverage (0..1)
function M.ring_segment_light(mx, my, mz, r_mid, sdx, sdy, sdz, n_x, n_y, n_z, planet_rad, occ_list, bx, by, bz)
    local nl = abs(n_x * sdx + n_y * sdy + n_z * sdz)
    local proj = mx * sdx + my * sdy + mz * sdz
    local cov = M.ring_shadow_coverage(mx, my, mz, sdx, sdy, sdz, planet_rad, occ_list, bx, by, bz)
    local lit_band = (nl > 0.14 or (proj / max(1.0, r_mid)) > -0.35) and 5 or 3
    if cov >= 1.0 then
        return 0, 15, 15, 1.0
    end
    local shadow_op = M.ring_shadow_dither_op(cov)
    return lit_band, 15, shadow_op, cov
end

-- Unified Blinn-Phong + Fresnel rim lighting for 3D polygon meshes (ships, stations, rocks)
function M.mesh_face_band(nx, ny, nz, mx, my, mz, slx, sly, slz)
    local nl = sqrt(nx * nx + ny * ny + nz * nz)
    local inv_nl = (nl > 1e-5) and (1.0 / nl) or 0.0
    local nnx, nny, nnz = nx * inv_nl, ny * inv_nl, nz * inv_nl
    local ndotl = nnx * slx + nny * sly + nnz * slz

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

    return floor(max(0, min(8, 2.2 + max(0.0, ndotl + 0.15) * 4.2 + rim + spec)) + 0.5), ndotl
end

return M
