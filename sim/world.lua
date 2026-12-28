-- =============================================================================
-- Astra World Simulation: Orbits, Belts, System Entry, Hyperspace & Save/Load
-- =============================================================================
local load_mod = _G._astra_load_mod or require
local pal      = load_mod("data/palette.dat")
local ctrl     = load_mod("data/controls.dat")
local gdefs    = load_mod("data/galaxy_defs.dat")
local galaxy   = load_mod("core/galaxy")
local save     = load_mod("core/save")
local economy  = load_mod("core/economy")
local sfx      = load_mod("assets/audio")
local combat   = load_mod("sim/combat")

local M = {}

local MAX_SUB_SPEED = 60.0

function M.update_belt_stream(state)
    if state.supercruise then return end
    local r_sys = math.sqrt(state.px * state.px + state.pz * state.pz)
    local in_belt = (r_sys >= 8300 and r_sys <= 19800 and math.abs(state.py) < 280)
    if not in_belt then
        for _, pl in ipairs(state.planets or {}) do
            if pl.has_ring then
                local dx, dy, dz = state.px - pl.x, state.py - pl.y, state.pz - pl.z
                local d2 = dx * dx + dy * dy + dz * dz
                local r_in, r_out = pl.radius * 1.28, pl.radius * 2.12
                if d2 >= (r_in * r_in) and d2 <= (r_out * r_out) then
                    local plane_d = math.abs(dx * (pl.ring_nx or 0.15) + dy * (pl.ring_ny or 0.96) + dz * (pl.ring_nz or 0.22))
                    if plane_d < 48.0 then in_belt = true; break end
                end
            end
        end
    end
    if not in_belt then
        for _, nb in ipairs(state.nav_list or {}) do
            if nb.kind == "belt" or nb.kind == "ring" then
                local dx, dy, dz = nb.x - state.px, nb.y - state.py, nb.z - state.pz
                if (dx * dx + dy * dy + dz * dz) < (650 * 650) then in_belt = true; break end
            end
        end
    end
    if not in_belt then return end

    state.belt_rocks = state.belt_rocks or {}
    local rocks = state.belt_rocks
    local seed_base = (state.sys_id or 1) * 9973
    for i = 1, 18 do
        local a = rocks[i]
        local need_spawn = (a == nil)
        if a then
            local dx, dy, dz = a.x - state.px, a.y - state.py, a.z - state.pz
            if (dx * dx + dy * dy + dz * dz) > (240 * 240) then need_spawn = true end
        end
        if need_spawn then
            local h1 = ((seed_base + i * 7919) % 1000) / 1000.0
            local h2 = ((seed_base + i * 4871) % 1000) / 1000.0
            local ang = (h1 * 6.283185) + (state.time or 0) * 0.1
            local rad = 55.0 + h2 * 135.0
            rocks[i] = {
                x = state.px + math.cos(ang) * rad,
                y = state.py + (h1 - 0.5) * 70.0,
                z = state.pz + math.sin(ang) * rad,
                rx = h1 * 6.0, ry = h2 * 6.0,
                vrx = 0.25 + h1 * 0.3, vry = 0.35 + h2 * 0.3, hp = 30,
            }
        end
    end
end

function M.update_orbits(state, dt)
    local soi_body = nil
    local old_sx, old_sy, old_sz = 0, 0, 0

    if not state.supercruise then
        if state.near_station and (state.station_dist or 999999) < 320.0 then
            soi_body = state.near_station
        elseif state.near_planet and (state.planet_alt or 999999) < 25000.0 then
            soi_body = state.near_planet
        end
        if soi_body then
            old_sx, old_sy, old_sz = soi_body.x, soi_body.y, soi_body.z
            state.soi_name = soi_body.name
        else
            state.soi_name = nil
        end
    else
        state.soi_name = nil
    end

    for _, pl in ipairs(state.planets or {}) do
        if pl.orbit_r and pl.omega then
            pl.ang = (pl.ang + pl.omega * dt) % 6.2831853
            pl.x = math.cos(pl.ang) * pl.orbit_r
            pl.z = math.sin(pl.ang) * pl.orbit_r
            for _, pt in ipairs(pl.ports or {}) do
                pt.x = pl.x + pt.nx * pl.radius
                pt.y = pl.y + pt.ny * pl.radius
                pt.z = pl.z + pt.nz * pl.radius
            end
        end
    end

    for _, st in ipairs(state.stations or {}) do
        local pl = st.pl_idx and state.planets and state.planets[st.pl_idx]
        if pl and st.local_r and st.local_omega then
            st.local_ang = (st.local_ang + st.local_omega * dt) % 6.2831853
            st.x = pl.x + math.cos(st.local_ang) * st.local_r
            st.y = pl.y + (st.local_y or 15)
            st.z = pl.z + math.sin(st.local_ang) * st.local_r
        end
    end

    for _, a in ipairs(state.asteroids or {}) do
        if a.orbit_r and a.omega then
            a.ang = (a.ang + a.omega * dt) % 6.2831853
            a.x = math.cos(a.ang) * a.orbit_r
            a.z = math.sin(a.ang) * a.orbit_r
        end
        a.rx = a.rx + a.vrx * dt
        a.ry = a.ry + a.vry * dt
    end

    for _, nb in ipairs(state.nav_list or {}) do
        if nb.kind == "belt" and nb.orbit_r and nb.omega then
            nb.ang = (nb.ang + nb.omega * dt) % 6.2831853
            nb.x = math.cos(nb.ang) * nb.orbit_r
            nb.z = math.sin(nb.ang) * nb.orbit_r
        elseif nb.kind == "ring" and nb.pl_idx and state.planets and state.planets[nb.pl_idx] then
            local pl = state.planets[nb.pl_idx]
            nb.x = pl.x + math.cos(pl.ang + (nb.ang_off or 0.5)) * (nb.r_dist or pl.radius * 1.68)
            nb.y = pl.y
            nb.z = pl.z + math.sin(pl.ang + (nb.ang_off or 0.5)) * (nb.r_dist or pl.radius * 1.68)
        end
    end

    if soi_body then
        state.px = state.px + (soi_body.x - old_sx)
        state.py = state.py + (soi_body.y - old_sy)
        state.pz = state.pz + (soi_body.z - old_sz)
    end
end

function M.cycle_nav(state, dir)
    if not state.nav_list or #state.nav_list == 0 then return end
    local n = #state.nav_list
    local cur = state.nav_idx or 0
    if cur <= 0 then
        state.nav_idx = ((dir or 1) >= 0) and 1 or n
    else
        state.nav_idx = ((cur - 1 + (dir or 1)) % n) + 1
    end
    local tgt = state.nav_list[state.nav_idx]
    if tgt then
        state.msg = "NAV LOCK: " .. tgt.name:upper()
        state.msg_t = 1.6
        sfx.play_sfx(state, "nav_lock")
    end
end

function M.lock_reticle_target(state)
    local list = state.nav_list
    if not list or #list == 0 then return end
    local best_idx, best_dot = nil, -2.0
    for i, b in ipairs(list) do
        local dx, dy, dz = b.x - state.px, b.y - state.py, b.z - state.pz
        local d = math.sqrt(dx * dx + dy * dy + dz * dz)
        if d > 1.0 then
            local dot = (dx * state.fx + dy * state.fy + dz * state.fz) / d
            if dot > best_dot then
                best_dot = dot
                best_idx = i
            end
        end
    end
    if best_idx and best_dot > 0.86 then
        if state.nav_idx == best_idx then
            M.cycle_nav(state, 1)
        else
            state.nav_idx = best_idx
            state.msg = "TARGET LOCK: " .. list[best_idx].name:upper()
            state.msg_t = 1.6
            sfx.play_sfx(state, "nav_lock")
        end
    else
        M.cycle_nav(state, 1)
    end
end

function M.clear_nav_target(state)
    state.nav_idx = 0
    state.cruise_assist = false
    state.msg = "TARGET UNLOCKED"
    state.msg_t = 1.2
    sfx.play_sfx(state, "ui_click")
end

function M.enter_system(state, sys_id)
    if not state.stars or #state.stars == 0 then
        state.stars = {}
        for i = 1, 40 do
            state.stars[i] = {
                x = (math.random() - 0.5) * 48,
                y = (math.random() - 0.5) * 48,
                z = (math.random() - 0.5) * 48,
                col = pal.COL_SILVER,
            }
        end
    end
    if not state.sky_stars or #state.sky_stars == 0 then
        state.sky_stars = {}
        local cols = gdefs.STAR_COLORS
        for i = 1, 76 do
            local th = math.random() * 6.283185
            local ph = math.acos(2.0 * math.random() - 1.0)
            local sp = math.sin(ph)
            state.sky_stars[i] = {
                dx = sp * math.cos(th),
                dy = math.cos(ph),
                dz = sp * math.sin(th),
                col = cols[(i % #cols) + 1],
                bright = (i % 3 == 0),
            }
        end
    end
    state.sys_id = sys_id
    local sys_info = state.galaxy[sys_id]
    local layout = galaxy.generate_system_layout(sys_info)

    state.star = layout.star
    state.planets = layout.planets
    state.stations = layout.stations
    state.asteroids = layout.asteroids
    state.nav_list = layout.nav_bodies or {}
    state.nav_idx = 1
    for idx, b in ipairs(state.nav_list) do
        if b.kind == "planet" and idx > 2 then state.nav_idx = idx; break
        elseif b.kind == "citadel" then state.nav_idx = idx end
    end

    state.enemies, state.bolts, state.shards, state.belt_rocks = {}, {}, {}, {}
    state.near_planet, state.planet_alt = nil, 0
    state.near_station, state.station_dist = nil, 99999
    state.heat, state.supercruise = 0, false
    state.flight_assist = (state.flight_assist ~= false)
    state.cur_speed = 8.0
    state.throttle = 8.0 / MAX_SUB_SPEED
    state.sc_throttle = 0.85
    state.sc_overshoot, state.stop_dist, state.accel_rate = false, 0, 0
    state.soi_name = nil

    local st1 = state.stations[1]
    if st1 then
        local pl = st1.pl_idx and state.planets and state.planets[st1.pl_idx]
        local nx, nz = 0, 1
        if pl then
            local dx, dz = st1.x - pl.x, st1.z - pl.z
            local dl = math.sqrt(dx * dx + dz * dz)
            if dl > 1.0 then nx, nz = dx / dl, dz / dl end
        end
        local tx, tz = -nz, nx
        local spawn_d = 90.0
        state.px = st1.x + nx * 48.0 + tx * 76.0
        state.py = st1.y
        state.pz = st1.z + nz * 48.0 + tz * 76.0
        local fdx, fdy, fdz = st1.x - state.px, st1.y - state.py, st1.z - state.pz
        local fl = math.sqrt(fdx * fdx + fdy * fdy + fdz * fdz)
        if fl > 1e-4 then
            state.fx, state.fy, state.fz = fdx / fl, fdy / fl, fdz / fl
        else
            state.fx, state.fy, state.fz = 0, 0, 1
        end
        state.ux, state.uy, state.uz = 0, 1, 0
        state.rx = state.uy * state.fz - state.uz * state.fy
        state.ry = state.uz * state.fx - state.ux * state.fz
        state.rz = state.ux * state.fy - state.uy * state.fx
        local rl = math.sqrt(state.rx * state.rx + state.ry * state.ry + state.rz * state.rz)
        if rl > 1e-4 then state.rx, state.ry, state.rz = state.rx / rl, state.ry / rl, state.rz / rl end
        state.near_station, state.station_dist = st1, spawn_d
    else
        state.px, state.py, state.pz = 0, 0, -250000
        state.rx, state.ry, state.rz = 1, 0, 0
        state.ux, state.uy, state.uz = 0, 1, 0
        state.fx, state.fy, state.fz = 0, 0, 1
    end
    state.vx, state.vy, state.vz = state.fx * 8.0, state.fy * 8.0, state.fz * 8.0
    state.vel_x, state.vel_y, state.vel_z = state.vx, state.vy, state.vz
    state.speed = 8.0

    combat.spawn_wave(state, 1)
    state.msg = "ARRIVED: " .. sys_info.name:upper()
    state.msg_t = 2.6
end

function M.reset_game(state)
    state.phase = "PLAY"
    state.galaxy_seed = galaxy.DEFAULT_SEED
    state.galaxy = galaxy.build_galaxy(state.galaxy_seed)
    state.target_sys_id = 2
    state.map_open, state.help_open = false, false
    state.autodock, state.dock_tab, state.dock_cursor = nil, 1, 1
    state.warp_t = 0
    state.ship_id = "talon"
    state.upgrades = {}
    state.max_fuel = economy.get_max_fuel(state)
    state.fuel = state.max_fuel
    state.credits = 250
    state.hull = economy.get_max_hull(state)
    state.shield = economy.get_max_shield(state)
    state.energy, state.score = 100, 0
    state.cargo, state.missions, state.discovered, state.bounties, state.reputation = {}, {}, {}, {}, {}
    state.fire_cd, state.laser_flash, state.hurt_flash = 0, 0, 0

    M.enter_system(state, 1)
    save.save_game(state)
end

function M.continue_game(state)
    local snap = save.load_snapshot()
    if not snap then M.reset_game(state); return end
    state.phase = "PLAY"
    state.galaxy_seed = snap.galaxy_seed or galaxy.DEFAULT_SEED
    state.galaxy = galaxy.build_galaxy(state.galaxy_seed)
    state.sys_id = math.max(1, math.min(#state.galaxy, snap.sys_id or 1))
    state.target_sys_id = math.max(1, math.min(#state.galaxy, snap.target_sys_id or 2))
    state.map_open, state.help_open = false, false
    state.autodock, state.dock_tab, state.dock_cursor = nil, 1, 1
    state.warp_t = 0
    state.credits = snap.credits or 250
    state.ship_id = snap.ship_id or "talon"
    state.upgrades = snap.upgrades or {}
    state.max_fuel = economy.get_max_fuel(state)
    state.fuel = math.min(state.max_fuel, snap.fuel or state.max_fuel)
    state.score = snap.score or 0
    state.wave = snap.wave or 1
    state.hull = math.min(economy.get_max_hull(state), snap.hull or economy.get_max_hull(state))
    state.shield = math.min(economy.get_max_shield(state), snap.shield or economy.get_max_shield(state))
    state.energy = 100
    state.cargo = snap.cargo or {}
    state.missions = snap.missions or {}
    state.discovered = snap.discovered or {}
    state.bounties = snap.bounties or {}
    state.reputation = snap.reputation or {}
    if snap.settings then
        state.settings = state.settings or {}
        local mode = snap.settings.control_mode
        if mode ~= "MOUSE" and mode ~= "GAMEPAD" then
            mode = (snap.settings.gamepad == true) and "GAMEPAD" or "MOUSE"
        end
        state.settings.control_mode = mode
        state.settings.mouse_sens = snap.settings.mouse_sens or 1.0
        state.settings.invert_pitch = snap.settings.invert_pitch == true
        state.settings.deadzone = snap.settings.deadzone or 0.08
        state.settings.gamepad = (mode == "GAMEPAD")
        state.muted = snap.settings.muted == true
        state.show_perf = snap.settings.show_perf ~= false
        state.mouse_flight = (mode == "MOUSE") and (snap.settings.mouse_flight ~= false)
        state.orbital_lines = snap.settings.orbital_lines ~= false
        state.settings.binds = ctrl.clone_binds(snap.settings.binds)
    end

    M.enter_system(state, state.sys_id)
    if snap.docked then
        local st = state.stations[1]
        if snap.docked_station_name then
            for _, s in ipairs(state.stations or {}) do
                if s.name == snap.docked_station_name then st = s; break end
            end
        end
        if st then
            state.phase = "DOCKED"
            state.docked_station, state.near_station = st, st
            state.px, state.py, state.pz = st.x, st.y, st.z - 42
            state.speed, state.cur_speed = 0, 0
        end
    end
    state.msg = "COMMANDER LOG RESTORED"
    state.msg_t = 2.0
end

function M.try_warp_jump(state)
    if state.phase ~= "PLAY" then return end
    if not state.target_sys_id or state.target_sys_id == state.sys_id then
        state.msg = "SELECT TARGET ON MAP [G]"
        state.msg_t = 1.5
        return
    end
    local cur = state.galaxy[state.sys_id]
    local dst = state.galaxy[state.target_sys_id]
    if not cur or not dst then return end
    local jump_id = state.target_sys_id
    local d_ly = galaxy.dist_ly(cur, dst)
    if d_ly > state.fuel then
        local route, _, reachable = galaxy.find_route(state.galaxy, state.sys_id, state.target_sys_id, state.max_fuel or 14.0)
        if reachable and route and #route >= 2 then
            local hop = state.galaxy[route[2]]
            local hop_d = galaxy.dist_ly(cur, hop)
            if hop_d <= state.fuel then
                jump_id, dst, d_ly = route[2], hop, hop_d
            end
        end
    end
    if d_ly > state.fuel then
        state.msg = string.format("INSUFFICIENT FUEL (%.1f LY)", d_ly)
        state.msg_t = 1.6
        return
    end
    state.fuel = math.max(0, state.fuel - d_ly)
    state.target_sys_id = jump_id
    state.map_open, state.autodock = false, nil
    state.warp_t, state.supercruise = 1.35, false
    sfx.play_sfx(state, "warp")
    if _G.vdp and _G.vdp.shake_screen then pcall(_G.vdp.shake_screen, 3, 280) end
    state.msg = "HYPERSPACE JUMP -> " .. dst.name:upper()
    state.msg_t = 1.4
end

return M
