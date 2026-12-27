-- =============================================================================
-- Astra 3D Meshes (Outward-Wound Faces for Backface Culling + Wireframe)
-- Local space: +Z = forward, +Y = up, +X = right
-- Outward faces use CCW winding when viewed from outside (cross(v2-v1, v3-v1) points outward).
-- =============================================================================
local load_mod = _G._astra_load_mod or require
local cfg      = load_mod("config")

local M = {}

local function make_talon()
    local v = {
        { 0.0,  0.0,  2.2}, -- 1 nose
        { 0.0,  0.48,-1.1}, -- 2 top spine
        {-2.1, -0.18,-1.3}, -- 3 left wingtip
        { 2.1, -0.18,-1.3}, -- 4 right wingtip
        { 0.0, -0.25,-1.4}, -- 5 bottom keel
    }
    -- Outward faces (CCW from outside)
    local f = {
        {1, 3, 2}, -- top-left hull
        {1, 2, 4}, -- top-right hull
        {1, 5, 3}, -- bottom-left hull
        {1, 4, 5}, -- bottom-right hull
        {2, 3, 5}, -- rear-left engine
        {2, 5, 4}, -- rear-right engine
    }
    return { v = v, f = f, col = cfg.COL_CRIMSON_2, edge = cfg.COL_CRIMSON_3 }
end

local function make_aegis()
    local v = {
        { 0.0,  0.0,  2.5}, -- 1 nose
        { 0.0,  0.38,-1.3}, -- 2 top spine
        {-1.6, -0.12,-1.4}, -- 3 left wing
        { 1.6, -0.12,-1.4}, -- 4 right wing
        { 0.0, -0.20,-1.4}, -- 5 bottom
    }
    local f = {
        {1, 3, 2},
        {1, 2, 4},
        {1, 5, 3},
        {1, 4, 5},
        {2, 3, 5},
        {2, 5, 4},
    }
    return { v = v, f = f, col = cfg.COL_AZURE_2, edge = cfg.COL_CYAN }
end

local function make_station(s)
    local v = {
        {-s,-s,-s}, { s,-s,-s}, { s, s,-s}, {-s, s,-s}, -- 1..4 back (-Z)
        {-s,-s, s}, { s,-s, s}, { s, s, s}, {-s, s, s}, -- 5..8 front (+Z)
    }
    local f = {
        {1, 3, 2}, {1, 4, 3}, -- back (-Z)
        {5, 6, 7}, {5, 7, 8}, -- front (+Z)
        {1, 2, 6}, {1, 6, 5}, -- bottom (-Y)
        {4, 8, 7}, {4, 7, 3}, -- top (+Y)
        {1, 5, 8}, {1, 8, 4}, -- left (-X)
        {2, 3, 7}, {2, 7, 6}, -- right (+X)
    }
    return { v = v, f = f, col = cfg.COL_SLATE_2, edge = cfg.COL_CYAN }
end

local function make_asteroid(s)
    local v = {
        { 0,  s*1.05, 0},     -- 1 top (+Y)
        { 0, -s*1.05, 0},     -- 2 bottom (-Y)
        {-s,  0.1,  0.1},     -- 3 left (-X)
        { s, -0.1, -0.1},     -- 4 right (+X)
        { 0.1, 0.1,  s},      -- 5 front (+Z)
        {-0.1,-0.1, -s},      -- 6 back (-Z)
    }
    local f = {
        {1, 3, 5}, {1, 5, 4}, {1, 4, 6}, {1, 6, 3},
        {2, 5, 3}, {2, 4, 5}, {2, 6, 4}, {2, 3, 6},
    }
    return { v = v, f = f, col = cfg.COL_EARTH_2 or cfg.COL_AMBER_2, edge = cfg.COL_GOLD }
end

-- Subdivided 1x Geodesic Icosphere (42 vertices, 80 uniform triangular faces)
local function make_planet(r)
    local t = (1.0 + math.sqrt(5.0)) * 0.5
    local v = {}
    local function add_norm(x, y, z)
        local l = math.sqrt(x * x + y * y + z * z)
        v[#v + 1] = { x / l, y / l, z / l }
        return #v
    end

    add_norm(-1, t, 0); add_norm( 1, t, 0); add_norm(-1,-t, 0); add_norm( 1,-t, 0)
    add_norm( 0,-1, t); add_norm( 0, 1, t); add_norm( 0,-1,-t); add_norm( 0, 1,-t)
    add_norm( t, 0,-1); add_norm( t, 0, 1); add_norm(-t, 0,-1); add_norm(-t, 0, 1)

    local base_f = {
        {1, 12, 6}, {1, 6, 2}, {1, 2, 8}, {1, 8, 11}, {1, 11, 12},
        {2, 6, 10}, {6, 12, 5}, {12, 11, 3}, {11, 8, 7}, {8, 2, 9},
        {4, 10, 5}, {4, 5, 3}, {4, 3, 7}, {4, 7, 9}, {4, 9, 10},
        {5, 10, 6}, {3, 5, 12}, {7, 3, 11}, {9, 7, 8}, {10, 9, 2},
    }

    local mid_cache = {}
    local function mid(i1, i2)
        local a, b = math.min(i1, i2), math.max(i1, i2)
        local key = a * 1000 + b
        if mid_cache[key] then return mid_cache[key] end
        local p1, p2 = v[i1], v[i2]
        local idx = add_norm((p1[1] + p2[1]) * 0.5, (p1[2] + p2[2]) * 0.5, (p1[3] + p2[3]) * 0.5)
        mid_cache[key] = idx
        return idx
    end

    local f = {}
    for i = 1, #base_f do
        local a, b, c = base_f[i][1], base_f[i][2], base_f[i][3]
        local ab = mid(a, b)
        local bc = mid(b, c)
        local ca = mid(c, a)
        f[#f + 1] = { a, ab, ca }
        f[#f + 1] = { b, bc, ab }
        f[#f + 1] = { c, ca, bc }
        f[#f + 1] = { ab, bc, ca }
    end

    for i = 1, #v do
        v[i][1] = v[i][1] * r
        v[i][2] = v[i][2] * r
        v[i][3] = v[i][3] * r
    end

    return { v = v, f = f, col = cfg.COL_AZURE_1, edge = cfg.COL_CYAN }
end

-- Low-poly 20-face icosahedron for mid-range LOD worlds
local function make_ico_low(r)
    local t = (1.0 + math.sqrt(5.0)) * 0.5
    local raw = {
        {-1, t, 0}, { 1, t, 0}, {-1,-t, 0}, { 1,-t, 0},
        { 0,-1, t}, { 0, 1, t}, { 0,-1,-t}, { 0, 1,-t},
        { t, 0,-1}, { t, 0, 1}, {-t, 0,-1}, {-t, 0, 1},
    }
    local v = {}
    for i = 1, #raw do
        local x, y, z = raw[i][1], raw[i][2], raw[i][3]
        local l = math.sqrt(x * x + y * y + z * z)
        v[i] = { (x / l) * r, (y / l) * r, (z / l) * r }
    end
    local f = {
        {1, 12, 6}, {1, 6, 2}, {1, 2, 8}, {1, 8, 11}, {1, 11, 12},
        {2, 6, 10}, {6, 12, 5}, {12, 11, 3}, {11, 8, 7}, {8, 2, 9},
        {4, 10, 5}, {4, 5, 3}, {4, 3, 7}, {4, 7, 9}, {4, 9, 10},
        {5, 10, 6}, {3, 5, 12}, {7, 3, 11}, {9, 7, 8}, {10, 9, 2},
    }
    return { v = v, f = f, col = cfg.COL_AZURE_1, edge = cfg.COL_CYAN }
end

-- Planetary Ring (16-segment double-sided thin annulus)
local function make_ring(r_in, r_out, segs)
    local v = {}
    local f = {}
    for i = 0, segs - 1 do
        local a = (i / segs) * 6.283185
        local ca, sa = math.cos(a), math.sin(a)
        v[#v + 1] = { ca * r_in,  0, sa * r_in }
        v[#v + 1] = { ca * r_out, 0, sa * r_out }
    end
    for i = 0, segs - 1 do
        local ni = (i + 1) % segs
        local i0 = i * 2 + 1
        local o0 = i * 2 + 2
        local i1 = ni * 2 + 1
        local o1 = ni * 2 + 2
        -- Top and bottom winding so ring is visible from both sides
        f[#f + 1] = { i0, o0, o1 }
        f[#f + 1] = { i0, o1, i1 }
        f[#f + 1] = { i0, o1, o0 }
        f[#f + 1] = { i0, i1, o1 }
    end
    return { v = v, f = f, col = cfg.COL_SLATE_2, edge = cfg.COL_GOLD }
end

M.TALON   = make_talon()
M.AEGIS   = make_aegis()
M.STATION = make_station(7.5)
M.ROCK    = make_asteroid(1.9)
M.PLANET  = make_planet(18.0)
M.ICO_LOW = make_ico_low(18.0)
M.RING    = make_ring(24.0, 38.0, 14)

return M
