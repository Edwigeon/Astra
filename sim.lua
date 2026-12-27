-- =============================================================================
-- Astra 6-DOF Flight, Supercruise, Planetary Approach, Warp & Combat Sim
-- =============================================================================
local load_mod = _G._astra_load_mod or require
local cfg      = load_mod("config")
local math3d   = load_mod("math3d")
local sfx      = load_mod("audio")
local galaxy   = load_mod("galaxy")
local save     = load_mod("save")

local M = {}

local ENEMIES_ENABLED = false

-- Physical scale: 1 world unit = 10 meters
local MAX_SUB_SPEED    = 60.0    -- 600 m/s base
local SUB_MAIN_ACCEL   = 26.0    -- 260 m/s^2 main/retro thrust
local SUB_ASSIST_ACCEL = 22.0    -- 220 m/s^2 Flight Assist damping
local SUB_STRAFE_ACCEL = 18.0    -- 180 m/s^2 lateral RCS thrust
local SC_MAX_SPEED     = 12000.0 -- 120.0 km/s Supercruise peak

local function update_belt_stream(state)
    if state.supercruise then return end
    local r_sys = math.sqrt(state.px * state.px + state.pz * state.pz)
    local in_belt = (r_sys >= 8300 and r_sys <= 19800 and math.abs(state.py) < 280)
    if not in_belt then
        for _, nb in ipairs(state.nav_list or {}) do
            if nb.kind == "belt" then
                local dx, dy, dz = nb.x - state.px, nb.y - state.py, nb.z - state.pz
                if (dx * dx + dy * dy + dz * dz) < (650 * 650) then
                    in_belt = true
                    break
                end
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
            if (dx * dx + dy * dy + dz * dz) > (240 * 240) then
                need_spawn = true
            end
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
                vrx = 0.25 + h1 * 0.3, vry = 0.35 + h2 * 0.3,
                hp = 30,
            }
        end
    end
end

local function update_orbits(state, dt)
    local soi_body = nil
    local old_sx, old_sy, old_sz = 0, 0, 0

    -- Identify Sphere-of-Influence lock body in sublight BEFORE advancing orbits
    if not state.supercruise then
        if state.near_station and (state.station_dist or 999999) < 280.0 then
            soi_body = state.near_station
        elseif state.near_planet and (state.planet_alt or 999999) < 1400.0 then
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
        end
    end

    if soi_body then
        state.px = state.px + (soi_body.x - old_sx)
        state.py = state.py + (soi_body.y - old_sy)
        state.pz = state.pz + (soi_body.z - old_sz)
    end
end

function M.toggle_supercruise(state)
    if state.phase ~= "PLAY" or state.map_open then return end
    state.supercruise = not state.supercruise
    if state.supercruise then
        state.sc_throttle = math.max(0.50, state.sc_throttle or 0.85)
        state.cur_speed = math.max(MAX_SUB_SPEED, state.cur_speed or MAX_SUB_SPEED)
        state.msg = "FRAMESHIFT SUPERCRUISE ENGAGED"
        sfx.play_sfx(state, "supercruise")
    else
        local drop_spd = math.min(MAX_SUB_SPEED * 0.65, math.max(12.0, state.cur_speed or 25.0))
        state.vx = state.fx * drop_spd
        state.vy = state.fy * drop_spd
        state.vz = state.fz * drop_spd
        state.vel_x, state.vel_y, state.vel_z = state.vx, state.vy, state.vz
        state.cur_speed = drop_spd
        state.speed = drop_spd
        state.throttle = drop_spd / MAX_SUB_SPEED
        state.sc_overshoot = false
        state.stop_dist = 0
        state.msg = "DROPPED TO SUBLIGHT"
        sfx.play_sfx(state, "supercruise")
        if _G.vdp and _G.vdp.shake_screen then pcall(_G.vdp.shake_screen, 2, 120) end
    end
    state.msg_t = 1.4
end

function M.spawn_wave(state, w_num)
    if not ENEMIES_ENABLED then return end
    state.wave = w_num
    local sys_info = state.galaxy[state.sys_id]
    local base_c = (sys_info and sys_info.gov == "Anarchy") and 4 or 2
    local count = base_c + w_num
    for i = 1, count do
        local a = (i / count) * 6.283
        local d = 38.0 + math.random() * 26.0
        state.enemies[#state.enemies + 1] = {
            x = state.px + math.cos(a) * d,
            y = state.py + (math.random() - 0.5) * 18.0,
            z = state.pz + math.sin(a) * d,
            vx = 0, vy = 0, vz = 0,
            yaw = a + 3.14,
            pitch = 0,
            roll = 0,
            hp = 35 + w_num * 10,
            atk_cd = 1.6 + math.random() * 2.0,
            flash = 0,
        }
    end
end

function M.cycle_nav(state, dir)
    if not state.nav_list or #state.nav_list == 0 then return end
    local n = #state.nav_list
    state.nav_idx = ((state.nav_idx - 1 + (dir or 1)) % n) + 1
    local tgt = state.nav_list[state.nav_idx]
    if tgt then
        state.msg = "NAV LOCK: " .. tgt.name:upper()
        state.msg_t = 1.6
        sfx.play_sfx(state, "nav_lock")
    end
end

function M.enter_system(state, sys_id)
    state.sys_id = sys_id
    local sys_info = state.galaxy[sys_id]
    local layout = galaxy.generate_system_layout(sys_info)

    state.star = layout.star
    state.planets = layout.planets
    state.stations = layout.stations
    state.asteroids = layout.asteroids
    state.nav_list = layout.nav_bodies or {}
    state.nav_idx = 1
    -- Default nav lock to Planet 2 or Citadel so player sees an immediate destination
    for idx, b in ipairs(state.nav_list) do
        if b.kind == "planet" and idx > 2 then
            state.nav_idx = idx
            break
        elseif b.kind == "citadel" then
            state.nav_idx = idx
        end
    end

    state.enemies = {}
    state.bolts = {}
    state.shards = {}
    state.belt_rocks = {}
    state.near_planet = nil
    state.planet_alt = 0
    state.near_station = nil
    state.station_dist = 99999
    state.heat = 0
    state.supercruise = false
    state.flight_assist = (state.flight_assist ~= false)
    state.cur_speed = 8.0
    state.throttle = 8.0 / MAX_SUB_SPEED
    state.sc_throttle = 0.85
    state.sc_overshoot = false
    state.stop_dist = 0
    state.accel_rate = 0
    state.soi_name = nil

    local st1 = state.stations[1]
    if st1 then
        state.px = st1.x
        state.py = st1.y
        state.pz = st1.z - 62
        state.near_station = st1
        state.station_dist = 62.0
    else
        state.px, state.py, state.pz = 0, 0, -1400
    end
    state.rx, state.ry, state.rz = 1, 0, 0
    state.ux, state.uy, state.uz = 0, 1, 0
    state.fx, state.fy, state.fz = 0, 0, 1
    state.vx, state.vy, state.vz = 0, 0, 8.0
    state.vel_x, state.vel_y, state.vel_z = 0, 0, 8.0
    state.speed = 8.0

    M.spawn_wave(state, 1)
    state.msg = "ARRIVED: " .. sys_info.name:upper()
    state.msg_t = 2.6
end

function M.adjust_throttle(state, delta)
    if state.phase ~= "PLAY" or state.map_open or state.help_open then return end
    if state.supercruise then
        state.sc_throttle = math.max(0.10, math.min(1.0, (state.sc_throttle or 0.85) + delta))
    else
        state.throttle = math.max(-0.35, math.min(1.0, (state.throttle or 0.0) + delta))
    end
end

function M.reset_game(state)
    state.phase = "PLAY"
    state.galaxy_seed = galaxy.DEFAULT_SEED
    state.galaxy = galaxy.build_galaxy(state.galaxy_seed)
    state.target_sys_id = 2
    state.map_open = false
    state.help_open = false
    state.warp_t = 0
    state.fuel = 14.0
    state.max_fuel = 14.0
    state.credits = 250
    state.ship_id = "talon"
    state.hull = 100
    state.shield = 100
    state.energy = 100
    state.score = 0
    state.upgrades = {}
    state.cargo = {}
    state.missions = {}
    state.discovered = {}
    state.bounties = {}
    state.reputation = {}
    state.fire_cd = 0
    state.laser_flash = 0
    state.hurt_flash = 0

    M.enter_system(state, 1)
    save.save_game(state)
end

function M.continue_game(state)
    local snap = save.load_snapshot()
    if not snap then
        M.reset_game(state)
        return
    end
    state.phase = "PLAY"
    state.galaxy_seed = snap.galaxy_seed or galaxy.DEFAULT_SEED
    state.galaxy = galaxy.build_galaxy(state.galaxy_seed)
    state.sys_id = math.max(1, math.min(#state.galaxy, snap.sys_id or 1))
    state.target_sys_id = math.max(1, math.min(#state.galaxy, snap.target_sys_id or 2))
    state.map_open = false
    state.help_open = false
    state.warp_t = 0
    state.credits = snap.credits or 250
    state.max_fuel = snap.max_fuel or 14.0
    state.fuel = math.min(state.max_fuel, snap.fuel or state.max_fuel)
    state.score = snap.score or 0
    state.wave = snap.wave or 1
    state.ship_id = snap.ship_id or "talon"
    state.hull = snap.hull or 100
    state.shield = snap.shield or 100
    state.energy = 100
    state.upgrades = snap.upgrades or {}
    state.cargo = snap.cargo or {}
    state.missions = snap.missions or {}
    state.discovered = snap.discovered or {}
    state.bounties = snap.bounties or {}
    state.reputation = snap.reputation or {}
    if snap.settings then
        state.settings = state.settings or {}
        state.settings.mouse_sens = snap.settings.mouse_sens or 1.0
        state.settings.invert_pitch = snap.settings.invert_pitch == true
        state.settings.deadzone = snap.settings.deadzone or 0.08
        state.muted = snap.settings.muted == true
        state.show_perf = snap.settings.show_perf ~= false
        state.mouse_flight = snap.settings.mouse_flight ~= false
        state.orbital_lines = snap.settings.orbital_lines ~= false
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
            state.docked_station = st
            state.near_station = st
            state.px, state.py, state.pz = st.x, st.y, st.z - 42
            state.speed = 0
            state.cur_speed = 0
        end
    end
    state.msg = "COMMANDER LOG RESTORED"
    state.msg_t = 2.0
end

function M.try_dock(state)
    if state.phase ~= "PLAY" then return end
    if state.near_station and state.station_dist <= 65.0 then
        if state.speed <= 18.0 and not state.supercruise then
            state.phase = "DOCKED"
            state.docked_station = state.near_station
            state.shield = 100
            state.energy = 100
            state.fuel = state.max_fuel
            state.speed = 0
            sfx.play_sfx(state, "dock")
            save.save_game(state)
        else
            state.msg = "SLOW DOWN TO DOCK (<180m/s)"
            state.msg_t = 1.4
        end
    end
end

function M.undock(state)
    if state.phase ~= "DOCKED" then return end
    local st = state.docked_station or state.stations[1]
    if st then
        state.px = st.x
        state.py = st.y
        state.pz = st.z - 42
    end
    state.rx, state.ry, state.rz = 1, 0, 0
    state.ux, state.uy, state.uz = 0, 1, 0
    state.fx, state.fy, state.fz = 0, 0, 1
    state.vx, state.vy, state.vz = 0, 0, 10.0
    state.vel_x, state.vel_y, state.vel_z = 0, 0, 10.0
    state.speed = 10.0
    state.cur_speed = 10.0
    state.throttle = 10.0 / MAX_SUB_SPEED
    state.phase = "PLAY"
    state.msg = "UNDOCKED - CLEAR OF BAY"
    state.msg_t = 1.8
    save.save_game(state)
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
    local d_ly = galaxy.dist_ly(cur, dst)
    if d_ly > state.fuel then
        state.msg = string.format("INSUFFICIENT FUEL (%.1f LY)", d_ly)
        state.msg_t = 1.6
        return
    end
    state.fuel = math.max(0, state.fuel - d_ly)
    state.map_open = false
    state.warp_t = 1.35
    state.supercruise = false
    sfx.play_sfx(state, "warp")
    if _G.vdp and _G.vdp.shake_screen then pcall(_G.vdp.shake_screen, 3, 280) end
    state.msg = "HYPERSPACE JUMP -> " .. dst.name:upper()
    state.msg_t = 1.4
end

local function spawn_explosion(state, x, y, z, col)
    for _ = 1, 10 do
        state.shards[#state.shards + 1] = {
            x = x, y = y, z = z,
            vx = (math.random() - 0.5) * 16,
            vy = (math.random() - 0.5) * 16,
            vz = (math.random() - 0.5) * 16,
            dx = (math.random() - 0.5) * 1.8,
            dy = (math.random() - 0.5) * 1.8,
            dz = (math.random() - 0.5) * 1.8,
            col = col,
            life = 0.7 + math.random() * 0.5,
        }
    end
end

function M.fire_lasers(state)
    if state.phase ~= "PLAY" or state.map_open or state.warp_t > 0 or state.supercruise then return end
    if state.fire_cd > 0 or state.energy < 8 then return end
    state.energy = state.energy - 8
    state.fire_cd = 0.16
    state.laser_flash = 0.09
    sfx.play_sfx(state, "laser")

    local target_x = state.px + state.fx * 60.0
    local target_y = state.py + state.fy * 60.0
    local target_z = state.pz + state.fz * 60.0

    for _, side_s in ipairs({ -1.2, 1.2 }) do
        local ox = state.px + state.rx * side_s - state.ux * 0.8 + state.fx * 1.0
        local oy = state.py + state.ry * side_s - state.uy * 0.8 + state.fy * 1.0
        local oz = state.pz + state.rz * side_s - state.uz * 0.8 + state.fz * 1.0
        local dx, dy, dz = math3d.v_norm(target_x - ox, target_y - oy, target_z - oz)
        local bspd = state.speed + 78.0
        state.bolts[#state.bolts + 1] = {
            x = ox, y = oy, z = oz,
            vx = dx * bspd, vy = dy * bspd, vz = dz * bspd,
            from_player = true,
            col = cfg.COL_CYAN,
            life = 1.2,
        }
    end
end

function M.step_sim(state, dt)
    state.time = state.time + dt
    if state.msg_t > 0 then state.msg_t = math.max(0, state.msg_t - dt) end
    if state.phase ~= "PLAY" then return end

    if state.warp_t > 0 then
        state.warp_t = state.warp_t - dt
        if state.warp_t <= 0 then
            state.warp_t = 0
            M.enter_system(state, state.target_sys_id)
            save.save_game(state)
        end
        return
    end

    if state.fire_cd > 0 then state.fire_cd = math.max(0, state.fire_cd - dt) end
    if state.laser_flash > 0 then state.laser_flash = math.max(0, state.laser_flash - dt) end
    if state.hurt_flash > 0 then state.hurt_flash = math.max(0, state.hurt_flash - dt) end
    state.energy = math.min(100, state.energy + 18.0 * dt)

    update_orbits(state, dt)

    local dpitch, dyaw, droll, dthrot, dstrafe = 0, 0, 0, 0, 0
    if state.k_pu > 0 then dpitch = dpitch - 1; state.k_pu = math.max(0, state.k_pu - dt) end
    if state.k_pd > 0 then dpitch = dpitch + 1; state.k_pd = math.max(0, state.k_pd - dt) end
    if state.k_yl > 0 then dyaw = dyaw - 1;     state.k_yl = math.max(0, state.k_yl - dt) end
    if state.k_yr > 0 then dyaw = dyaw + 1;     state.k_yr = math.max(0, state.k_yr - dt) end
    if state.k_rl > 0 then droll = droll - 1;   state.k_rl = math.max(0, state.k_rl - dt) end
    if state.k_rr > 0 then droll = droll + 1;   state.k_rr = math.max(0, state.k_rr - dt) end
    if state.k_tu > 0 then dthrot = dthrot + 1; state.k_tu = math.max(0, state.k_tu - dt) end
    if state.k_td > 0 then dthrot = dthrot - 1; state.k_td = math.max(0, state.k_td - dt) end
    if state.k_sl > 0 then dstrafe = dstrafe - 1; state.k_sl = math.max(0, state.k_sl - dt) end
    if state.k_sr > 0 then dstrafe = dstrafe + 1; state.k_sr = math.max(0, state.k_sr - dt) end
    if state.mouse_flight and not state.map_open then
        dyaw = dyaw + (state.mouse_yaw or 0)
        dpitch = dpitch + (state.mouse_pitch or 0)
    end
    -- Optional Cruise Assist gently steers toward locked Nav Target when no manual turn is held
    local nav_tgt = state.nav_list and state.nav_list[state.nav_idx]
    if state.cruise_assist and state.supercruise and nav_tgt and dyaw == 0 and dpitch == 0 then
        local tx, ty, tz = math3d.world_to_cam(state, nav_tgt.x, nav_tgt.y, nav_tgt.z)
        local td = math.sqrt(tx * tx + ty * ty + tz * tz)
        if td > 1.0 then
            dyaw = math.max(-0.85, math.min(0.85, (tx / td) * 2.2))
            dpitch = math.max(-0.85, math.min(0.85, (ty / td) * 2.2))
        end
    end
    if state.k_fire > 0 then
        M.fire_lasers(state)
        state.k_fire = math.max(0, state.k_fire - dt)
    end

    local ship = cfg.get_ship(state.ship_id)
    local ship_max_sub = ship.max_speed or MAX_SUB_SPEED
    local ship_turn = ship.turn_rate or 1.0
    state.max_speed = ship_max_sub
    state.max_fuel = ship.max_fuel or 14.0

    if dpitch ~= 0 then
        state.fx, state.fy, state.fz, state.ux, state.uy, state.uz =
            math3d.rot_pair(state.fx, state.fy, state.fz, state.ux, state.uy, state.uz, dpitch * 1.65 * ship_turn * dt)
    end
    if dyaw ~= 0 then
        state.fx, state.fy, state.fz, state.rx, state.ry, state.rz =
            math3d.rot_pair(state.fx, state.fy, state.fz, state.rx, state.ry, state.rz, dyaw * 1.55 * ship_turn * dt)
    end
    if droll ~= 0 then
        state.rx, state.ry, state.rz, state.ux, state.uy, state.uz =
            math3d.rot_pair(state.rx, state.ry, state.rz, state.ux, state.uy, state.uz, droll * 2.1 * ship_turn * dt)
    end

    state.fx, state.fy, state.fz = math3d.v_norm(state.fx, state.fy, state.fz)
    state.rx, state.ry, state.rz = math3d.v_cross(state.ux, state.uy, state.uz, state.fx, state.fy, state.fz)
    state.rx, state.ry, state.rz = math3d.v_norm(state.rx, state.ry, state.rz)
    state.ux, state.uy, state.uz = math3d.v_cross(state.fx, state.fy, state.fz, state.rx, state.ry, state.rz)

    local cur_spd = state.cur_speed or 0
    state.sc_overshoot = false
    state.stop_dist = 0
    state.accel_rate = 0

    if state.supercruise then
        state.sc_throttle = math.max(0.10, math.min(1.0, (state.sc_throttle or 0.85) + dthrot * 0.55 * dt))

        -- Gravity-well speed ceiling near massive bodies (Star / Planets)
        local grav_cap = SC_MAX_SPEED
        if state.star then
            local sd = math.sqrt(state.px * state.px + state.py * state.py + state.pz * state.pz)
            grav_cap = math.min(grav_cap, math.max(90.0, (sd - state.star.radius) * 1.85))
        end
        for _, pl in ipairs(state.planets or {}) do
            local pdx, pdy, pdz = state.px - pl.x, state.py - pl.y, state.pz - pl.z
            local palt = math.sqrt(pdx * pdx + pdy * pdy + pdz * pdz) - pl.radius
            if palt < 6500.0 then
                grav_cap = math.min(grav_cap, math.max(55.0, palt * 1.85))
            end
        end

        local stop_d = (cur_spd * cur_spd) / (2.0 * (220.0 + cur_spd * 0.85))
        state.stop_dist = stop_d

        if nav_tgt then
            local dx, dy, dz = nav_tgt.x - state.px, nav_tgt.y - state.py, nav_tgt.z - state.pz
            local nd = math.sqrt(dx * dx + dy * dy + dz * dz)
            local rad = nav_tgt.radius or 35.0
            local clear_d = math.max(0, nd - rad)

            if state.cruise_assist then
                if clear_d < 160.0 then
                    M.toggle_supercruise(state)
                    state.msg = "CRUISE ASSIST: TARGET DROP"
                    state.msg_t = 1.6
                    return
                elseif clear_d <= stop_d * 1.45 then
                    local safe_thr = math.max(0.10, math.min(0.45, clear_d / math.max(1.0, stop_d * 2.2)))
                    state.sc_throttle = math.min(state.sc_throttle, safe_thr)
                end
            end

            if clear_d < stop_d * 1.15 and cur_spd > 120.0 and state.sc_throttle > 0.35 then
                state.sc_overshoot = true
            end
        end

        local target_sc = grav_cap * state.sc_throttle
        local new_spd
        if target_sc >= cur_spd then
            local accel = 120.0 + cur_spd * 1.35
            new_spd = math.min(target_sc, cur_spd + accel * dt)
        else
            local decel = 220.0 + cur_spd * 1.60
            new_spd = math.max(target_sc, cur_spd - decel * dt)
        end
        state.accel_rate = (new_spd - cur_spd) / dt
        state.cur_speed = new_spd
        cur_spd = new_spd
        state.vx = state.fx * cur_spd + state.rx * (dstrafe * 12.0)
        state.vy = state.fy * cur_spd + state.ry * (dstrafe * 12.0)
        state.vz = state.fz * cur_spd + state.rz * (dstrafe * 12.0)
    else
        -- Sublight 6-DOF Newtonian Kinematics + Optional Flight Assist
        state.throttle = math.max(-0.35, math.min(1.0, (state.throttle or 0.0) + dthrot * 0.75 * dt))
        local vx, vy, vz = state.vx or 0, state.vy or 0, state.vz or 0

        if state.flight_assist ~= false then
            local desired_fwd = state.throttle * ship_max_sub
            local tx_v = state.fx * desired_fwd + state.rx * (dstrafe * 18.0)
            local ty_v = state.fy * desired_fwd + state.ry * (dstrafe * 18.0)
            local tz_v = state.fz * desired_fwd + state.rz * (dstrafe * 18.0)
            local dvx, dvy, dvz = tx_v - vx, ty_v - vy, tz_v - vz
            local dv_len = math.sqrt(dvx * dvx + dvy * dvy + dvz * dvz)
            local max_dv = ((dthrot ~= 0) and SUB_MAIN_ACCEL or SUB_ASSIST_ACCEL) * dt
            if dv_len > max_dv and dv_len > 1e-5 then
                local sc = max_dv / dv_len
                dvx, dvy, dvz = dvx * sc, dvy * sc, dvz * sc
            end
            vx, vy, vz = vx + dvx, vy + dvy, vz + dvz
            state.accel_rate = (dvx * state.fx + dvy * state.fy + dvz * state.fz) / dt
        else
            -- Pure Newtonian (Flight Assist OFF): thrusters apply delta-V along orientation
            local ax = (state.fx * (dthrot * SUB_MAIN_ACCEL) + state.rx * (dstrafe * SUB_STRAFE_ACCEL))
            local ay = (state.fy * (dthrot * SUB_MAIN_ACCEL) + state.ry * (dstrafe * SUB_STRAFE_ACCEL))
            local az = (state.fz * (dthrot * SUB_MAIN_ACCEL) + state.rz * (dstrafe * SUB_STRAFE_ACCEL))
            vx = vx + ax * dt
            vy = vy + ay * dt
            vz = vz + az * dt
            local nspd = math.sqrt(vx * vx + vy * vy + vz * vz)
            local cap = ship_max_sub * 1.5
            if nspd > cap then
                local sc = cap / nspd
                vx, vy, vz = vx * sc, vy * sc, vz * sc
            end
            state.accel_rate = dthrot * SUB_MAIN_ACCEL
        end

        state.vx, state.vy, state.vz = vx, vy, vz
        cur_spd = math.sqrt(vx * vx + vy * vy + vz * vz)
        state.cur_speed = cur_spd
        state.speed = cur_spd
    end

    state.vel_x, state.vel_y, state.vel_z = state.vx, state.vy, state.vz
    state.px = state.px + state.vx * dt
    state.py = state.py + state.vy * dt
    state.pz = state.pz + state.vz * dt

    -- Stream local dense asteroid belt cluster when near belt
    update_belt_stream(state)
    for _, a in ipairs(state.belt_rocks or {}) do
        a.rx = a.rx + a.vrx * dt
        a.ry = a.ry + a.vry * dt
    end

    -- Wrap local speed-dust bubble around player (sky_stars stay infinite & rotation-only)
    for i = 1, #state.stars do
        local s = state.stars[i]
        if s.x - state.px > 24 then s.x = s.x - 48 elseif s.x - state.px < -24 then s.x = s.x + 48 end
        if s.y - state.py > 24 then s.y = s.y - 48 elseif s.y - state.py < -24 then s.y = s.y + 48 end
        if s.z - state.pz > 24 then s.z = s.z - 48 elseif s.z - state.pz < -24 then s.z = s.z + 48 end
    end

    -- Star & Planetary Approach + Atmosphere Skim Pushback
    state.near_planet = nil
    state.heat = math.max(0, (state.heat or 0) - 25.0 * dt)
    if state.star then
        local sd = math.sqrt(state.px * state.px + state.py * state.py + state.pz * state.pz)
        local salt = sd - state.star.radius
        if salt < 1200.0 then
            state.heat = math.min(100, state.heat + (1.0 - math.max(0, salt) / 1200.0) * 55.0 * dt)
        end
        if salt < 120.0 then
            if state.supercruise then M.toggle_supercruise(state) end
            local nx, ny, nz = math3d.v_norm(state.px, state.py, state.pz)
            local push = state.star.radius + 120.0
            state.px, state.py, state.pz = nx * push, ny * push, nz * push
            local vdot = (state.vx or 0) * nx + (state.vy or 0) * ny + (state.vz or 0) * nz
            if vdot < 0 then
                state.vx = state.vx - nx * vdot
                state.vy = state.vy - ny * vdot
                state.vz = state.vz - nz * vdot
            end
        end
    end

    for _, pl in ipairs(state.planets or {}) do
        local dx = state.px - pl.x
        local dy = state.py - pl.y
        local dz = state.pz - pl.z
        local d = math.sqrt(dx * dx + dy * dy + dz * dz)
        local alt = d - pl.radius
        if alt < 1400.0 then
            state.near_planet = pl
            state.planet_alt = math.max(0, math.floor(alt))
            if alt < 28.0 then
                if state.supercruise then M.toggle_supercruise(state) end
                state.heat = math.min(100, state.heat + 45.0 * dt)
                local nx, ny, nz = math3d.v_norm(dx, dy, dz)
                local push = pl.radius + 28.0
                state.px = pl.x + nx * push
                state.py = pl.y + ny * push
                state.pz = pl.z + nz * push
                local vdot = (state.vx or 0) * nx + (state.vy or 0) * ny + (state.vz or 0) * nz
                if vdot < 0 then
                    state.vx = state.vx - nx * vdot
                    state.vy = state.vy - ny * vdot
                    state.vz = state.vz - nz * vdot
                end
            end
        end
    end

    -- Nearest Station Check
    state.near_station = nil
    state.station_dist = 999999
    for _, st in ipairs(state.stations or {}) do
        local dx = state.px - st.x
        local dy = state.py - st.y
        local dz = state.pz - st.z
        local d = math.sqrt(dx * dx + dy * dy + dz * dz)
        if d < state.station_dist then
            state.station_dist = d
            state.near_station = st
        end
    end
    if state.near_station and state.station_dist < 14.0 and state.speed < 12.0 and not state.supercruise then
        M.try_dock(state)
        return
    end

    -- Update Enemies (skip combat if supercruising far away)
    for i = #state.enemies, 1, -1 do
        local e = state.enemies[i]
        if e.flash > 0 then e.flash = math.max(0, e.flash - dt) end
        local dx = state.px - e.x
        local dy = state.py - e.y
        local dz = state.pz - e.z
        local dist = math.sqrt(dx * dx + dy * dy + dz * dz)
        local ndx, ndy, ndz = math3d.v_norm(dx, dy, dz)

        if dist < 110.0 and not state.supercruise then
            local desired_vx, desired_vy, desired_vz
            if dist > 16.0 then
                desired_vx, desired_vy, desired_vz = ndx * 13.0, ndy * 13.0, ndz * 13.0
            else
                local tx, ty, tz = math3d.v_cross(ndx, ndy, ndz, 0, 1, 0)
                desired_vx, desired_vy, desired_vz = tx * 12.0 - ndx * 3.0, ty * 12.0 + math.sin(state.time + i) * 4.0, tz * 12.0 - ndz * 3.0
            end
            e.vx = e.vx + (desired_vx - e.vx) * math.min(1, dt * 2.2)
            e.vy = e.vy + (desired_vy - e.vy) * math.min(1, dt * 2.2)
            e.vz = e.vz + (desired_vz - e.vz) * math.min(1, dt * 2.2)
            e.x = e.x + e.vx * dt
            e.y = e.y + e.vy * dt
            e.z = e.z + e.vz * dt
            e.yaw = math.atan2(e.vx, e.vz)
            e.roll = math.sin(state.time * 2.0 + i) * 0.45

            e.atk_cd = e.atk_cd - dt
            if e.atk_cd <= 0 and dist < 48.0 then
                e.atk_cd = math.max(0.9, 2.5 - state.wave * 0.15)
                local bspd = 42.0
                state.bolts[#state.bolts + 1] = {
                    x = e.x, y = e.y, z = e.z,
                    vx = ndx * bspd, vy = ndy * bspd, vz = ndz * bspd,
                    from_player = false,
                    col = cfg.COL_GOLD,
                    life = 1.6,
                }
            end
        end
    end

    for i = #state.bolts, 1, -1 do
        local b = state.bolts[i]
        b.life = b.life - dt
        b.x = b.x + b.vx * dt
        b.y = b.y + b.vy * dt
        b.z = b.z + b.vz * dt
        local alive = (b.life > 0)

        if alive and b.from_player then
            for ei = #state.enemies, 1, -1 do
                local e = state.enemies[ei]
                local dx, dy, dz = b.x - e.x, b.y - e.y, b.z - e.z
                if (dx * dx + dy * dy + dz * dz) < 5.5 then
                    e.hp = e.hp - 18
                    e.flash = 0.12
                    alive = false
                    if e.hp <= 0 then
                        spawn_explosion(state, e.x, e.y, e.z, cfg.COL_CRIMSON_3)
                        sfx.play_sfx(state, "boom")
                        state.score = state.score + 100
                        state.credits = (state.credits or 0) + 25
                        table.remove(state.enemies, ei)
                    else
                        sfx.play_sfx(state, "hit")
                    end
                    break
                end
            end
            if alive then
                for ai = #state.asteroids, 1, -1 do
                    local a = state.asteroids[ai]
                    local dx, dy, dz = b.x - a.x, b.y - a.y, b.z - a.z
                    if (dx * dx + dy * dy + dz * dz) < 5.0 then
                        a.hp = a.hp - 15
                        alive = false
                        if a.hp <= 0 then
                            spawn_explosion(state, a.x, a.y, a.z, cfg.COL_AMBER_2)
                            sfx.play_sfx(state, "boom")
                            state.score = state.score + 25
                            table.remove(state.asteroids, ai)
                        else
                            sfx.play_sfx(state, "hit")
                        end
                        break
                    end
                end
            end
        elseif alive and not b.from_player then
            local dx, dy, dz = b.x - state.px, b.y - state.py, b.z - state.pz
            if (dx * dx + dy * dy + dz * dz) < 3.6 then
                alive = false
                state.shield = state.shield - 10
                state.hurt_flash = 0.22
                sfx.play_sfx(state, "hurt")
                if _G.vdp and _G.vdp.shake_screen then pcall(_G.vdp.shake_screen, 4, 150) end
                if state.shield <= 0 then
                    state.shield = 0
                    state.phase = "DEAD"
                end
            end
        end

        if not alive then
            table.remove(state.bolts, i)
        end
    end

    for i = #state.shards, 1, -1 do
        local s = state.shards[i]
        s.life = s.life - dt
        if s.life <= 0 then
            table.remove(state.shards, i)
        else
            s.x = s.x + s.vx * dt
            s.y = s.y + s.vy * dt
            s.z = s.z + s.vz * dt
        end
    end

    if ENEMIES_ENABLED and #state.enemies == 0 then
        state.shield = math.min(100, state.shield + 20)
        sfx.play_sfx(state, "wave")
        M.spawn_wave(state, state.wave + 1)
    end
end

return M
