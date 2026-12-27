-- =============================================================================
-- Astra-32 Procedural Galaxy Generator (64 Seeded Star Systems)
-- =============================================================================
local load_mod = _G._astra_load_mod or require
local cfg      = load_mod("config")

local M = {}

M.NUM_SYSTEMS = 64
M.DEFAULT_SEED = 513429

local SYL_A = { "la","za","di","ri","ka","ve","th","or","ae","cy","xe","so","va","ny","ko","el" }
local SYL_B = { "on","ve","ed","ra","lo","is","ar","os","en","ul","ir","an","ex","or","ia","us" }
local SYL_C = { "","","","ce","a","s","n","x"," Prime"," IV"," IX","" }

local ECONOMIES = { "Agricultural", "Industrial", "Mining", "High-Tech" }
local GOVS      = { "Corporate", "Democracy", "Anarchy" }
local STAR_COLS = { cfg.COL_GOLD, cfg.COL_CYAN, cfg.COL_CRIMSON_3, cfg.COL_WHITE }
local PLANET_PAL = {
    { cfg.COL_AZURE_1,   cfg.COL_CYAN },
    { cfg.COL_VERDANT_2, cfg.COL_VERDANT_3 },
    { cfg.COL_CRIMSON_2, cfg.COL_GOLD },
    { cfg.COL_ARCANE_3,  cfg.COL_WHITE },
    { cfg.COL_AMBER_2,   cfg.COL_GOLD },
}

local function lcg_next(s)
    -- 31-bit deterministic LCG (pure Lua integer-safe)
    return (s * 1103515245 + 12345) % 2147483648
end

function M.build_galaxy(seed)
    local s = math.floor(seed or M.DEFAULT_SEED) % 2147483648
    local systems = {}
    for i = 1, M.NUM_SYSTEMS do
        s = lcg_next(s); local a = (s % #SYL_A) + 1
        s = lcg_next(s); local b = (s % #SYL_B) + 1
        s = lcg_next(s); local c = (s % #SYL_C) + 1
        local raw = SYL_A[a] .. SYL_B[b] .. SYL_C[c]
        local name = raw:sub(1, 1):upper() .. raw:sub(2)

        s = lcg_next(s); local gx = 6 + (s % 89)
        s = lcg_next(s); local gy = 6 + (s % 89)
        s = lcg_next(s); local econ_idx = (s % #ECONOMIES) + 1
        s = lcg_next(s); local gov_idx = (s % #GOVS) + 1
        s = lcg_next(s); local star_idx = (s % #STAR_COLS) + 1
        s = lcg_next(s); local p_count = 2 + (s % 3) -- 2..4 planets

        systems[i] = {
            id = i,
            seed = s,
            name = name,
            gx = gx,
            gy = gy,
            economy = ECONOMIES[econ_idx],
            gov = GOVS[gov_idx],
            star_col = STAR_COLS[star_idx],
            planet_count = p_count,
        }
    end
    return systems
end

function M.dist_ly(sys_a, sys_b)
    local dx = sys_a.gx - sys_b.gx
    local dy = sys_a.gy - sys_b.gy
    return math.sqrt(dx * dx + dy * dy) * 0.25 -- max ~35 LY across map
end

-- Deterministically populate a star system's 3D planets, stations, asteroid belts & nav targets
function M.generate_system_layout(sys_info)
    local s = sys_info.seed
    local planets = {}
    local stations = {}
    local belts = {}
    local nav_bodies = {}

    local star = {
        name = sys_info.name .. " STAR",
        x = 0, y = 0, z = 0,
        radius = 1000,
        col = sys_info.star_col,
        kind = "star",
    }
    nav_bodies[#nav_bodies + 1] = star

    local ORBITS = { 6000, 14000, 26000, 44000 }
    local KEPLER_K = 1400.0 -- Kepler 3rd Law constant: omega = K / r^1.5

    for p = 1, sys_info.planet_count do
        s = lcg_next(s); local ang = ((s % 360) / 180.0) * math.pi
        local orbit_r = ORBITS[p] or (6000 + (p - 1) * 12000)
        local omega = KEPLER_K / (orbit_r * math.sqrt(orbit_r))
        s = lcg_next(s); local py = ((s % 500) - 250)
        s = lcg_next(s); local pal_i = (s % #PLANET_PAL) + 1
        s = lcg_next(s); local is_giant = (p >= 3)
        local rad = is_giant and (380 + (s % 140)) or (200 + (s % 80))
        s = lcg_next(s); local has_ring = is_giant and ((s % 2) == 0)
        s = lcg_next(s); local has_port = (p == 1) or ((s % 2) == 0)

        local px = math.cos(ang) * orbit_r
        local pz = math.sin(ang) * orbit_r
        local pl = {
            name = sys_info.name .. " " .. tostring(p),
            x = px, y = py, z = pz,
            orbit_r = orbit_r,
            ang = ang,
            omega = omega,
            radius = rad,
            col = PLANET_PAL[pal_i][1],
            edge = PLANET_PAL[pal_i][2],
            has_ring = has_ring,
            has_port = has_port,
            kind = "planet",
        }
        planets[p] = pl
        nav_bodies[#nav_bodies + 1] = pl

        if p == 1 or has_port then
            local is_citadel = (p == 1)
            local local_r = rad + (is_citadel and 180 or 165)
            local local_ang = ((s % 628) / 100.0)
            local local_y = is_citadel and 15 or 18
            local local_omega = is_citadel and 0.016 or 0.020
            local st = {
                name = is_citadel and (sys_info.name .. " CITADEL") or (sys_info.name .. " " .. tostring(p) .. " OUTPOST"),
                x = px + math.cos(local_ang) * local_r,
                y = py + local_y,
                z = pz + math.sin(local_ang) * local_r,
                host_planet = pl.name,
                pl_idx = p,
                local_r = local_r,
                local_ang = local_ang,
                local_y = local_y,
                local_omega = local_omega,
                orbit_r = orbit_r,
                kind = is_citadel and "citadel" or "outpost",
            }
            stations[#stations + 1] = st
            nav_bodies[#nav_bodies + 1] = st
        end
    end

    -- Asteroid belt clusters orbiting in mid-system
    for b = 1, 16 do
        s = lcg_next(s); local ang = ((s % 360) / 180.0) * math.pi
        s = lcg_next(s); local r = 8500 + (s % 11000)
        s = lcg_next(s); local ay = ((s % 300) - 150)
        local a_omega = KEPLER_K / (r * math.sqrt(r))
        belts[b] = {
            x = math.cos(ang) * r,
            y = ay,
            z = math.sin(ang) * r,
            orbit_r = r,
            ang = ang,
            omega = a_omega,
            rx = (s % 6), ry = ((s * 3) % 6),
            vrx = 0.25, vry = 0.35,
            hp = 30,
        }
    end
    if belts[1] then
        nav_bodies[#nav_bodies + 1] = {
            name = sys_info.name .. " BELT",
            x = belts[1].x, y = belts[1].y, z = belts[1].z,
            orbit_r = belts[1].orbit_r,
            ang = belts[1].ang,
            omega = belts[1].omega,
            kind = "belt",
        }
    end

    return {
        star = star,
        planets = planets,
        stations = stations,
        asteroids = belts,
        nav_bodies = nav_bodies,
    }
end

return M
