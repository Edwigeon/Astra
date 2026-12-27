-- =============================================================================
-- Astra Procedural Galaxy Generator, Keplerian Layout & Route Planner
-- =============================================================================
local load_mod = _G._astra_load_mod or require
local gdefs    = load_mod("data/galaxy_defs.dat")

local M = {}

M.NUM_SYSTEMS  = gdefs.NUM_SYSTEMS
M.DEFAULT_SEED = gdefs.DEFAULT_SEED

local function lcg_next(s)
    return (s * 1103515245 + 12345) % 2147483648
end

function M.build_galaxy(seed)
    local s = math.floor(seed or M.DEFAULT_SEED) % 2147483648
    local systems = {}
    local SA, SB, SC = gdefs.SYL_A, gdefs.SYL_B, gdefs.SYL_C
    local EC, GV, ST = gdefs.ECONOMIES, gdefs.GOVS, gdefs.STAR_COLS

    for i = 1, M.NUM_SYSTEMS do
        s = lcg_next(s); local a = (s % #SA) + 1
        s = lcg_next(s); local b = (s % #SB) + 1
        s = lcg_next(s); local c = (s % #SC) + 1
        local raw = SA[a] .. SB[b] .. SC[c]
        local name = raw:sub(1, 1):upper() .. raw:sub(2)

        s = lcg_next(s); local gx = 6 + (s % 89)
        s = lcg_next(s); local gy = 6 + (s % 89)
        s = lcg_next(s); local econ_idx = (s % #EC) + 1
        s = lcg_next(s); local gov_idx = (s % #GV) + 1
        s = lcg_next(s); local star_idx = (s % #ST) + 1
        s = lcg_next(s); local p_count = 2 + (s % 3)

        systems[i] = {
            id = i, seed = s, name = name, gx = gx, gy = gy,
            economy = EC[econ_idx], gov = GV[gov_idx],
            star_col = ST[star_idx], planet_count = p_count,
        }
    end
    return systems
end

function M.dist_ly(sys_a, sys_b)
    local dx = sys_a.gx - sys_b.gx
    local dy = sys_a.gy - sys_b.gy
    return math.sqrt(dx * dx + dy * dy) * 0.25
end

function M.generate_system_layout(sys_info)
    local s = sys_info.seed
    local planets, stations, belts, nav_bodies = {}, {}, {}, {}

    local star = {
        name = sys_info.name .. " STAR",
        x = 0, y = 0, z = 0, radius = 1000,
        col = sys_info.star_col, kind = "star",
    }
    nav_bodies[#nav_bodies + 1] = star

    local ORBITS = { 6000, 14000, 26000, 44000 }
    local KEPLER_K = 1400.0
    local PPAL = gdefs.PLANET_PAL

    for p = 1, sys_info.planet_count do
        s = lcg_next(s); local ang = ((s % 360) / 180.0) * math.pi
        local orbit_r = ORBITS[p] or (6000 + (p - 1) * 12000)
        local omega = KEPLER_K / (orbit_r * math.sqrt(orbit_r))
        s = lcg_next(s); local py = ((s % 500) - 250)
        s = lcg_next(s); local pal_i = (s % #PPAL) + 1
        local is_giant = (p >= 3)
        local rad = is_giant and (380 + (s % 140)) or (200 + (s % 80))
        s = lcg_next(s); local has_ring = is_giant and ((s % 2) == 0)
        s = lcg_next(s); local has_port = (p == 1) or ((s % 2) == 0)

        local px = math.cos(ang) * orbit_r
        local pz = math.sin(ang) * orbit_r
        local pl = {
            name = sys_info.name .. " " .. tostring(p),
            x = px, y = py, z = pz,
            orbit_r = orbit_r, ang = ang, omega = omega, radius = rad,
            col = PPAL[pal_i][1], edge = PPAL[pal_i][2],
            has_ring = has_ring, has_port = has_port, kind = "planet",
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
                host_planet = pl.name, pl_idx = p,
                local_r = local_r, local_ang = local_ang, local_y = local_y,
                local_omega = local_omega, orbit_r = orbit_r,
                kind = is_citadel and "citadel" or "outpost",
            }
            stations[#stations + 1] = st
            nav_bodies[#nav_bodies + 1] = st
        end
    end

    for b = 1, 16 do
        s = lcg_next(s); local ang = ((s % 360) / 180.0) * math.pi
        s = lcg_next(s); local r = 8500 + (s % 11000)
        s = lcg_next(s); local ay = ((s % 300) - 150)
        local a_omega = KEPLER_K / (r * math.sqrt(r))
        belts[b] = {
            x = math.cos(ang) * r, y = ay, z = math.sin(ang) * r,
            orbit_r = r, ang = ang, omega = a_omega,
            rx = (s % 6), ry = ((s * 3) % 6),
            vrx = 0.25, vry = 0.35, hp = 30,
        }
    end
    if belts[1] then
        nav_bodies[#nav_bodies + 1] = {
            name = sys_info.name .. " BELT",
            x = belts[1].x, y = belts[1].y, z = belts[1].z,
            orbit_r = belts[1].orbit_r, ang = belts[1].ang,
            omega = belts[1].omega, kind = "belt",
        }
    end

    return {
        star = star, planets = planets, stations = stations,
        asteroids = belts, nav_bodies = nav_bodies,
    }
end

function M.find_route(systems, start_id, goal_id, max_jump_ly)
    if not systems or not start_id or not goal_id or start_id == goal_id then
        return { start_id }, 0, true
    end
    local n = #systems
    local max_r = math.max(1.0, max_jump_ly or 14.0)
    local dist, prev, visited = {}, {}, {}
    for i = 1, n do dist[i] = 1e9 end
    dist[start_id] = 0

    for _ = 1, n do
        local u, best = nil, 1e9
        for i = 1, n do
            if not visited[i] and dist[i] < best then best = dist[i]; u = i end
        end
        if not u or u == goal_id then break end
        visited[u] = true
        local su = systems[u]
        for v = 1, n do
            if not visited[v] then
                local d = M.dist_ly(su, systems[v])
                if d <= max_r then
                    local alt = dist[u] + d
                    if alt < dist[v] then dist[v] = alt; prev[v] = u end
                end
            end
        end
    end

    if dist[goal_id] >= 1e8 then return nil, 0, false end

    local path = {}
    local cur = goal_id
    while cur do
        table.insert(path, 1, cur)
        cur = prev[cur]
    end
    return path, dist[goal_id], true
end

return M
