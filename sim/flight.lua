-- =============================================================================
-- Astra 6-DOF Flight, Supercruise & Planetary Approach Kinematics
-- =============================================================================
local load_mod = _G._astra_load_mod or require
local ships    = load_mod("data/ships.dat")
local math3d   = load_mod("core/math3d")
local save     = load_mod("core/save")
local economy  = load_mod("core/economy")
local sfx      = load_mod("assets/audio")
local world    = load_mod("sim/world")
local docking  = load_mod("sim/docking")
local combat   = load_mod("sim/combat")

local M = {}

local MAX_SUB_SPEED    = docking.MAX_SUB_SPEED
local SUB_MAIN_ACCEL   = 26.0
local SUB_ASSIST_ACCEL = 22.0
local SUB_STRAFE_ACCEL = 18.0
local SC_MAX_SPEED     = 12000.0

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
        state.vx, state.vy, state.vz = state.fx * drop_spd, state.fy * drop_spd, state.fz * drop_spd
        state.vel_x, state.vel_y, state.vel_z = state.vx, state.vy, state.vz
        state.cur_speed, state.speed = drop_spd, drop_spd
        state.throttle = drop_spd / MAX_SUB_SPEED
        state.sc_overshoot, state.stop_dist = false, 0
        state.msg = "DROPPED TO SUBLIGHT"
        sfx.play_sfx(state, "supercruise")
        if _G.vdp and _G.vdp.shake_screen then pcall(_G.vdp.shake_screen, 2, 120) end
    end
    state.msg_t = 1.4
end

function M.adjust_throttle(state, delta)
    if state.phase ~= "PLAY" or state.map_open or state.help_open then return end
    if state.supercruise then
        state.sc_throttle = math.max(0.10, math.min(1.0, (state.sc_throttle or 0.85) + delta))
    else
        state.throttle = math.max(-0.35, math.min(1.0, (state.throttle or 0.0) + delta))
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
            world.enter_system(state, state.target_sys_id)
            save.save_game(state)
        end
        return
    end

    if state.fire_cd > 0 then state.fire_cd = math.max(0, state.fire_cd - dt) end
    if state.laser_flash > 0 then state.laser_flash = math.max(0, state.laser_flash - dt) end
    if state.hurt_flash > 0 then state.hurt_flash = math.max(0, state.hurt_flash - dt) end
    state.energy = math.min(100, state.energy + 18.0 * dt)

    world.update_orbits(state, dt)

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
        combat.fire_lasers(state)
        state.k_fire = math.max(0, state.k_fire - dt)
    end

    local ship = ships.get_ship(state.ship_id)
    local ship_max_sub = ship.max_speed or MAX_SUB_SPEED
    local ship_turn = ship.turn_rate or 1.0
    state.max_speed = ship_max_sub
    state.max_fuel = economy.get_max_fuel(state)

    local manual_override = (dpitch ~= 0 or dyaw ~= 0 or droll ~= 0 or dthrot ~= 0 or dstrafe ~= 0)
    if state.autodock and docking.step_autodock(state, dt, manual_override) then
        if state.phase ~= "PLAY" then return end
        state.px = state.px + state.vx * dt
        state.py = state.py + state.vy * dt
        state.pz = state.pz + state.vz * dt
        return
    end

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
    state.sc_overshoot, state.stop_dist, state.accel_rate = false, 0, 0

    if state.supercruise then
        state.sc_throttle = math.max(0.10, math.min(1.0, (state.sc_throttle or 0.85) + dthrot * 0.55 * dt))
        local grav_cap = SC_MAX_SPEED
        if state.star then
            local sd = math.sqrt(state.px * state.px + state.py * state.py + state.pz * state.pz)
            grav_cap = math.min(grav_cap, math.max(90.0, (sd - state.star.radius) * 1.85))
        end
        for _, pl in ipairs(state.planets or {}) do
            local pdx, pdy, pdz = state.px - pl.x, state.py - pl.y, state.pz - pl.z
            local palt = math.sqrt(pdx * pdx + pdy * pdy + pdz * pdz) - pl.radius
            if palt < 6500.0 then grav_cap = math.min(grav_cap, math.max(55.0, palt * 1.85)) end
        end

        local stop_d = (cur_spd * cur_spd) / (2.0 * (220.0 + cur_spd * 0.85))
        state.stop_dist = stop_d

        if nav_tgt then
            local dx, dy, dz = nav_tgt.x - state.px, nav_tgt.y - state.py, nav_tgt.z - state.pz
            local nd = math.sqrt(dx * dx + dy * dy + dz * dz)
            local clear_d = math.max(0, nd - (nav_tgt.radius or 35.0))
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
            new_spd = math.min(target_sc, cur_spd + (120.0 + cur_spd * 1.35) * dt)
        else
            new_spd = math.max(target_sc, cur_spd - (220.0 + cur_spd * 1.60) * dt)
        end
        state.accel_rate = (new_spd - cur_spd) / dt
        state.cur_speed = new_spd
        cur_spd = new_spd
        state.vx = state.fx * cur_spd + state.rx * (dstrafe * 12.0)
        state.vy = state.fy * cur_spd + state.ry * (dstrafe * 12.0)
        state.vz = state.fz * cur_spd + state.rz * (dstrafe * 12.0)
    else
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
            local ax = (state.fx * (dthrot * SUB_MAIN_ACCEL) + state.rx * (dstrafe * SUB_STRAFE_ACCEL))
            local ay = (state.fy * (dthrot * SUB_MAIN_ACCEL) + state.ry * (dstrafe * SUB_STRAFE_ACCEL))
            local az = (state.fz * (dthrot * SUB_MAIN_ACCEL) + state.rz * (dstrafe * SUB_STRAFE_ACCEL))
            vx, vy, vz = vx + ax * dt, vy + ay * dt, vz + az * dt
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
        state.cur_speed, state.speed = cur_spd, cur_spd
    end

    state.vel_x, state.vel_y, state.vel_z = state.vx, state.vy, state.vz
    state.px = state.px + state.vx * dt
    state.py = state.py + state.vy * dt
    state.pz = state.pz + state.vz * dt

    world.update_belt_stream(state)
    for _, a in ipairs(state.belt_rocks or {}) do
        a.rx = a.rx + a.vrx * dt
        a.ry = a.ry + a.vry * dt
    end

    for i = 1, #state.stars do
        local s = state.stars[i]
        if s.x - state.px > 24 then s.x = s.x - 48 elseif s.x - state.px < -24 then s.x = s.x + 48 end
        if s.y - state.py > 24 then s.y = s.y - 48 elseif s.y - state.py < -24 then s.y = s.y + 48 end
        if s.z - state.pz > 24 then s.z = s.z - 48 elseif s.z - state.pz < -24 then s.z = s.z + 48 end
    end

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
                state.vx, state.vy, state.vz = state.vx - nx * vdot, state.vy - ny * vdot, state.vz - nz * vdot
            end
        end
    end

    for _, pl in ipairs(state.planets or {}) do
        local dx, dy, dz = state.px - pl.x, state.py - pl.y, state.pz - pl.z
        local alt = math.sqrt(dx * dx + dy * dy + dz * dz) - pl.radius
        if alt < 1400.0 then
            state.near_planet = pl
            state.planet_alt = math.max(0, math.floor(alt))
            if alt < 28.0 then
                if state.supercruise then M.toggle_supercruise(state) end
                state.heat = math.min(100, state.heat + 45.0 * dt)
                local nx, ny, nz = math3d.v_norm(dx, dy, dz)
                local push = pl.radius + 28.0
                state.px, state.py, state.pz = pl.x + nx * push, pl.y + ny * push, pl.z + nz * push
                local vdot = (state.vx or 0) * nx + (state.vy or 0) * ny + (state.vz or 0) * nz
                if vdot < 0 then
                    state.vx, state.vy, state.vz = state.vx - nx * vdot, state.vy - ny * vdot, state.vz - nz * vdot
                end
            end
        end
    end

    state.near_station = nil
    state.station_dist = 999999
    for _, st in ipairs(state.stations or {}) do
        local dx, dy, dz = state.px - st.x, state.py - st.y, state.pz - st.z
        local d = math.sqrt(dx * dx + dy * dy + dz * dz)
        if d < state.station_dist then state.station_dist = d; state.near_station = st end
    end
    if state.near_station and state.station_dist < 14.0 and state.speed < 12.0 and not state.supercruise then
        docking.complete_dock(state, state.near_station)
        return
    end

    combat.step_combat(state, dt)
end

return M
