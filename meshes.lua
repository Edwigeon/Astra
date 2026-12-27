-- =============================================================================
-- Astra 3D Meshes (Outward-Wound Faces for Backface Culling + Wireframe)
-- Local space: +Z = forward, +Y = up, +X = right
-- =============================================================================
local load_mod = _G._astra_load_mod or require
local cfg      = load_mod("config")

local M = {}

local function make_talon()
    local v = {
        { 0.0,  0.0,  2.2},
        { 0.0,  0.48,-1.1},
        {-2.1, -0.18,-1.3},
        { 2.1, -0.18,-1.3},
        { 0.0, -0.25,-1.4},
    }
    local f = {
        {1, 3, 2}, {1, 2, 4},
        {1, 5, 3}, {1, 4, 5},
        {2, 3, 5}, {2, 5, 4},
    }
    return { v = v, f = f, col = cfg.COL_CRIMSON_2, edge = cfg.COL_CRIMSON_3 }
end

local function make_aegis()
    local v = {
        { 0.0,  0.0,  2.5},
        { 0.0,  0.38,-1.3},
        {-1.8, -0.12,-1.4},
        { 1.8, -0.12,-1.4},
        { 0.0, -0.22,-1.4},
    }
    local f = {
        {1, 3, 2}, {1, 2, 4},
        {1, 5, 3}, {1, 4, 5},
        {2, 3, 5}, {2, 5, 4},
    }
    return { v = v, f = f, col = cfg.COL_AZURE_2, edge = cfg.COL_CYAN }
end

local function make_atlas()
    local v = {
        {-1.1, -0.7,  2.4}, { 1.1, -0.7,  2.4}, { 1.1,  0.7,  2.4}, {-1.1,  0.7,  2.4},
        {-1.5, -0.9, -2.4}, { 1.5, -0.9, -2.4}, { 1.5,  0.9, -2.4}, {-1.5,  0.9, -2.4},
    }
    local f = {
        {1, 2, 3}, {1, 3, 4},
        {5, 7, 6}, {5, 8, 7},
        {1, 5, 6}, {1, 6, 2},
        {4, 3, 7}, {4, 7, 8},
        {1, 4, 8}, {1, 8, 5},
        {2, 6, 7}, {2, 7, 3},
    }
    return { v = v, f = f, col = cfg.COL_AMBER_2, edge = cfg.COL_GOLD }
end

local function make_valkyrie()
    local v = {
        { 0.0,  0.0,  2.8},
        { 0.0,  0.55,-0.9},
        {-2.4, -0.05,-1.2},
        { 2.4, -0.05,-1.2},
        { 0.0, -0.35,-1.5},
        {-0.9,  0.25,-1.8},
        { 0.9,  0.25,-1.8},
    }
    local f = {
        {1, 3, 2}, {1, 2, 4},
        {1, 5, 3}, {1, 4, 5},
        {2, 3, 6}, {2, 6, 5},
        {2, 7, 4}, {2, 5, 7},
        {5, 6, 7},
    }
    return { v = v, f = f, col = cfg.COL_CRIMSON_3, edge = cfg.COL_CYAN }
end

-- Octagonal Coriolis Starport with recessed docking slot on -Z / +Z
local function make_coriolis(r)
    local h = r * 0.78
    local d = r * 0.92
    local v = {}
    local segs = 8
    -- Front ring (1..8) at -d (facing approaching player at -Z)
    for i = 0, segs - 1 do
        local a = (i / segs) * 6.283185 + 0.392699
        v[#v + 1] = { math.cos(a) * r, math.sin(a) * r, -d * 0.55 }
    end
    -- Mid-front bevel (9..16)
    for i = 0, segs - 1 do
        local a = (i / segs) * 6.283185 + 0.392699
        v[#v + 1] = { math.cos(a) * (r * 1.18), math.sin(a) * (r * 1.18), 0 }
    end
    -- Rear ring (17..24)
    for i = 0, segs - 1 do
        local a = (i / segs) * 6.283185 + 0.392699
        v[#v + 1] = { math.cos(a) * r, math.sin(a) * r, d * 0.55 }
    end
    -- 25: front center, 26: rear center
    v[25] = { 0, 0, -d * 0.65 }
    v[26] = { 0, 0,  d * 0.65 }

    local f = {}
    for i = 1, segs do
        local ni = (i % segs) + 1
        -- Front cap (facing -Z)
        f[#f + 1] = { 25, ni, i }
        -- Front-to-mid belt
        f[#f + 1] = { i, ni, 8 + ni }
        f[#f + 1] = { i, 8 + ni, 8 + i }
        -- Mid-to-rear belt
        f[#f + 1] = { 8 + i, 8 + ni, 16 + ni }
        f[#f + 1] = { 8 + i, 16 + ni, 16 + i }
        -- Rear cap (facing +Z)
        f[#f + 1] = { 26, 16 + i, 16 + ni }
    end
    return { v = v, f = f, col = cfg.COL_SLATE_2, edge = cfg.COL_CYAN }
end

-- Compact Orbital Outpost (octahedral core + twin solar/docking wings)
local function make_outpost(s)
    local v = {
        { 0,  s,  0}, { 0, -s,  0},
        {-s,  0,  s}, { s,  0,  s},
        { s,  0, -s}, {-s,  0, -s},
        {-s * 2.2, 0, 0}, { s * 2.2, 0, 0},
    }
    local f = {
        {1, 3, 4}, {1, 4, 5}, {1, 5, 6}, {1, 6, 3},
        {2, 4, 3}, {2, 5, 4}, {2, 6, 5}, {2, 3, 6},
        {1, 6, 7}, {2, 7, 3}, {1, 4, 8}, {2, 8, 5},
    }
    return { v = v, f = f, col = cfg.COL_SLATE_3, edge = cfg.COL_GOLD }
end

local function make_station_low(s)
    local v = {
        {-s,-s,-s}, { s,-s,-s}, { s, s,-s}, {-s, s,-s},
        {-s,-s, s}, { s,-s, s}, { s, s, s}, {-s, s, s},
    }
    local f = {
        {1, 3, 2}, {1, 4, 3},
        {5, 6, 7}, {5, 7, 8},
        {1, 2, 6}, {1, 6, 5},
        {4, 8, 7}, {4, 7, 3},
        {1, 5, 8}, {1, 8, 4},
        {2, 3, 7}, {2, 7, 6},
    }
    return { v = v, f = f, col = cfg.COL_SLATE_2, edge = cfg.COL_CYAN }
end

local function make_asteroid(s)
    local v = {
        { 0.1,  s*1.12, -0.1},
        {-0.1, -s*1.02,  0.1},
        {-s*1.05,  0.22,  0.15},
        { s*0.98, -0.18, -0.22},
        { 0.18, 0.14,  s*1.08},
        {-0.22,-0.16, -s*0.95},
    }
    local f = {
        {1, 3, 5}, {1, 5, 4}, {1, 4, 6}, {1, 6, 3},
        {2, 5, 3}, {2, 4, 5}, {2, 6, 4}, {2, 3, 6},
    }
    return { v = v, f = f, col = cfg.COL_EARTH_2 or cfg.COL_AMBER_2, edge = cfg.COL_GOLD }
end

local function make_canister(s)
    local v = {
        {-s*0.5, -s*0.5, -s}, { s*0.5, -s*0.5, -s}, { s*0.5,  s*0.5, -s}, {-s*0.5,  s*0.5, -s},
        {-s*0.5, -s*0.5,  s}, { s*0.5, -s*0.5,  s}, { s*0.5,  s*0.5,  s}, {-s*0.5,  s*0.5,  s},
    }
    local f = {
        {1, 3, 2}, {1, 4, 3}, {5, 6, 7}, {5, 7, 8},
        {1, 2, 6}, {1, 6, 5}, {4, 8, 7}, {4, 7, 3},
        {1, 5, 8}, {1, 8, 4}, {2, 3, 7}, {2, 7, 6},
    }
    return { v = v, f = f, col = cfg.COL_VERDANT_2, edge = cfg.COL_VERDANT_3 }
end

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
        local ab, bc, ca = mid(a, b), mid(b, c), mid(c, a)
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

local function make_ring(r_in, r_out, segs)
    local v, f = {}, {}
    for i = 0, segs - 1 do
        local a = (i / segs) * 6.283185
        local ca, sa = math.cos(a), math.sin(a)
        v[#v + 1] = { ca * r_in,  0, sa * r_in }
        v[#v + 1] = { ca * r_out, 0, sa * r_out }
    end
    for i = 0, segs - 1 do
        local ni = (i + 1) % segs
        local i0, o0 = i * 2 + 1, i * 2 + 2
        local i1, o1 = ni * 2 + 1, ni * 2 + 2
        f[#f + 1] = { i0, o0, o1 }
        f[#f + 1] = { i0, o1, i1 }
        f[#f + 1] = { i0, o1, o0 }
        f[#f + 1] = { i0, i1, o1 }
    end
    return { v = v, f = f, col = cfg.COL_SLATE_2, edge = cfg.COL_GOLD }
end

M.TALON       = make_talon()
M.AEGIS       = make_aegis()
M.ATLAS       = make_atlas()
M.VALKYRIE    = make_valkyrie()
M.CORIOLIS    = make_coriolis(9.0)
M.OUTPOST     = make_outpost(7.0)
M.STATION     = M.CORIOLIS
M.STATION_LOW = make_station_low(7.5)
M.ROCK        = make_asteroid(2.1)
M.CANISTER    = make_canister(1.1)
M.PLANET      = make_planet(18.0)
M.RING        = make_ring(24.0, 38.0, 14)

M.BY_SHIP = {
    talon    = M.TALON,
    aegis    = M.AEGIS,
    atlas    = M.ATLAS,
    valkyrie = M.VALKYRIE,
}

return M
