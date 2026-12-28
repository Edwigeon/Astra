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
local SC_MAX_SPEED     = 1200000.0

function M.toggle_supercruise(state)
    if state.phase ~= "PLAY" or state.map_open then return end
    if (state._sc_cd or 0) > 0 then return end
    state._sc_cd = 0.25
    state.supercruise = not state.supercruise
    if state.supercruise then
        local nav_tgt = state.nav_list and state.nav_list[state.nav_idx]
        if state.cruise_assist and nav_tgt then
            local dx, dy, dz = nav_tgt.x - state.px, nav_tgt.y - state.py, nav_tgt.z - state.pz
            if math.sqrt(dx * dx + dy * dy + dz * dz) < 2000.0 then
                state.cruise_assist = false
            end
        end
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
        local prev = state.throttle or 0.0
        local nxt = prev + delta
        if (prev > 0.01 and nxt <= 0.0) or (prev < -0.01 and nxt >= 0.0) then
            state.throttle = 0.0
        else
            state.throttle = math.max(-0.35, math.min(1.0, nxt))
        end
    end
end

function M.step_sim(state, dt)
    state.time = state.time + dt
    if state.msg_t > 0 then state.msg_t = math.max(0, state.msg_t - dt) end
    if (state._sc_cd or 0) > 0 then state._sc_cd = math.max(0, state._sc_cd - dt) end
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
    if state.k_pu > 0 then dpitch = dpitch - (state.k_pu_lvl or 1.0); state.k_pu = math.max(0, state.k_pu - dt) end
    if state.k_pd > 0 then dpitch = dpitch + (state.k_pd_lvl or 1.0); state.k_pd = math.max(0, state.k_pd - dt) end
    if state.k_yl > 0 then dyaw = dyaw - (state.k_yl_lvl or 1.0);     state.k_yl = math.max(0, state.k_yl - dt) end
    if state.k_yr > 0 then dyaw = dyaw + (state.k_yr_lvl or 1.0);     state.k_yr = math.max(0, state.k_yr - dt) end
    if state.k_rl > 0 then droll = droll - (state.k_rl_lvl or 1.0);   state.k_rl = math.max(0, state.k_rl - dt) end
    if state.k_rr > 0 then droll = droll + (state.k_rr_lvl or 1.0);   state.k_rr = math.max(0, state.k_rr - dt) end
    if state.k_tu > 0 then dthrot = dthrot + (state.k_tu_lvl or 1.0); state.k_tu = math.max(0, state.k_tu - dt) end
    if state.k_td > 0 then dthrot = dthrot - (state.k_td_lvl or 1.0); state.k_td = math.max(0, state.k_td - dt) end
    if state.k_sl > 0 then dstrafe = dstrafe - (state.k_sl_lvl or 1.0); state.k_sl = math.max(0, state.k_sl - dt) end
    if state.k_sr > 0 then dstrafe = dstrafe + (state.k_sr_lvl or 1.0); state.k_sr = math.max(0, state.k_sr - dt) end
    if state.mouse_flight and not state.map_open then
        dyaw = dyaw + (state.mouse_yaw or 0)
        dpitch = dpitch + (state.mouse_pitch or 0)
    end

    local nav_tgt = state.nav_list and state.nav_list[state.nav_idx]
    local mouse_idle = (math.abs(state.mouse_yaw or 0) < 0.04 and math.abs(state.mouse_pitch or 0) < 0.04)
    if state.cruise_assist and nav_tgt and dyaw == 0 and dpitch == 0 and mouse_idle then
        local tx, ty, tz = math3d.world_to_cam(state, nav_tgt.x, nav_tgt.y, nav_tgt.z)
        local td = math.sqrt(tx * tx + ty * ty + tz * tz)
        if td > 1.0 then
            if tz < 0.1 then
                -- Target is behind or perpendicular: full yaw turn toward target side
                dyaw = (tx >= 0) and 1.0 or -1.0
                dpitch = math.max(-0.6, math.min(0.6, (ty / td) * 0.8))
            else
                local gain = state.supercruise and 2.4 or 1.8
                dyaw = math.max(-0.95, math.min(0.95, (tx / td) * gain))
                dpitch = math.max(-0.95, math.min(0.95, (ty / td) * gain))
            end
        end
    end
    if state.k_fire > 0 then
        combat.fire_lasers(state)
        state.k_fire = math.max(0, state.k_fire - dt)
    end

    local ship = ships.get_ship(state.ship_id)
    local ship_max_sub = ship.max_speed or MAX_SUB_SPEED
    local ship_turn = ship.turn_rate or 1.0
    local mass_accel = 0.72 + ship_turn * 0.28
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
            math3d.rot_pair(state.rx, state.ry, state.rz, state.ux, state.uy, state.uz, -droll * 2.1 * ship_turn * dt)
    end

    state.fx, state.fy, state.fz = math3d.v_norm(state.fx, state.fy, state.fz)
    state.rx, state.ry, state.rz = math3d.v_cross(state.ux, state.uy, state.uz, state.fx, state.fy, state.fz)
    state.rx, state.ry, state.rz = math3d.v_norm(state.rx, state.ry, state.rz)
    state.ux, state.uy, state.uz = math3d.v_cross(state.fx, state.fy, state.fz, state.rx, state.ry, state.rz)

    local cur_spd = state.cur_speed or 0
    state.sc_overshoot, state.stop_dist, state.accel_rate = false, 0, 0
    state.cruise_braking = false

    if state.supercruise then
        state.sc_throttle = math.max(0.05, math.min(1.0, (state.sc_throttle or 0.85) + dthrot * 0.50 * dt))
        local grav_cap = SC_MAX_SPEED
        if state.star then
            local sd = math.sqrt(state.px * state.px + state.py * state.py + state.pz * state.pz)
            grav_cap = math.min(grav_cap, math.max(500.0, (sd - state.star.radius) * 1.2))
        end
        for _, pl in ipairs(state.planets or {}) do
            local pdx, pdy, pdz = state.px - pl.x, state.py - pl.y, state.pz - pl.z
            local palt = math.sqrt(pdx * pdx + pdy * pdy + pdz * pdz) - pl.radius
            if palt < 160000.0 then grav_cap = math.min(grav_cap, math.max(180.0, palt * 1.2)) end
        end

        local decel_rate = 6000.0 + cur_spd * 0.88
        local stop_d = (cur_spd * cur_spd) / (2.0 * decel_rate)
        state.stop_dist = stop_d

        local target_sc = grav_cap * state.sc_throttle
        if nav_tgt then
            local dx, dy, dz = nav_tgt.x - state.px, nav_tgt.y - state.py, nav_tgt.z - state.pz
            local nd = math.sqrt(dx * dx + dy * dy + dz * dz)
            local clear_d = math.max(0, nd - (nav_tgt.radius or 35.0))
            if state.cruise_assist then
                if dthrot == 0 and state.sc_throttle < 0.75 then
                    state.sc_throttle = 0.75
                    target_sc = grav_cap * state.sc_throttle
                end
                if clear_d < 1600.0 then
                    M.toggle_supercruise(state)
                    state.msg = "CRUISE ASSIST: TARGET DROP"
                    state.msg_t = 1.6
                    return
                end
                -- 7-second rule speed moderation: smoothly taper target speed with distance
                local safe_spd = math.max(240.0, clear_d / 6.5)
                if clear_d <= stop_d * 1.6 then
                    safe_spd = math.min(safe_spd, math.max(180.0, clear_d * 0.45))
                end
                if safe_spd < target_sc then
                    target_sc = safe_spd
                    state.cruise_braking = true
                end
            end
            if clear_d < stop_d * 1.15 and cur_spd > 320.0 and state.sc_throttle > 0.35 then
                state.sc_overshoot = true
            end
        end

        local new_spd
        if target_sc >= cur_spd then
            local accel_rate = (4800.0 + cur_spd * 0.65) * mass_accel
            new_spd = math.min(target_sc, cur_spd + accel_rate * dt)
        else
            new_spd = math.max(target_sc, cur_spd - decel_rate * dt)
        end
        state.accel_rate = (new_spd - cur_spd) / dt
        state.cur_speed = new_spd
        cur_spd = new_spd
        state.vx = state.fx * cur_spd + state.rx * (dstrafe * 12.0)
        state.vy = state.fy * cur_spd + state.ry * (dstrafe * 12.0)
        state.vz = state.fz * cur_spd + state.rz * (dstrafe * 12.0)
    else
        if state._zero_detent_t and state._zero_detent_t > 0 then
            state._zero_detent_t = math.max(0, state._zero_detent_t - dt)
        end
        local prev_t = state.throttle or 0.0
        if dthrot ~= 0 then
            local nxt_t = prev_t + dthrot * 0.70 * dt
            if (prev_t > 0.01 and nxt_t <= 0.0) or (prev_t < -0.01 and nxt_t >= 0.0) then
                state.throttle = 0.0
                state._zero_detent_t = 0.35
            elseif (state._zero_detent_t or 0) > 0 and math.abs(prev_t) < 0.01 then
                state.throttle = 0.0
            else
                state.throttle = math.max(-0.35, math.min(1.0, nxt_t))
            end
        elseif math.abs(prev_t) < 0.015 then
            state.throttle = 0.0
        end
        local eff_throttle = state.throttle
        -- Sublight Cruise Assist: actively manage throttle from 100% cruise to 0% standoff
        if state.cruise_assist and nav_tgt and dthrot == 0 then
            local dx, dy, dz = nav_tgt.x - state.px, nav_tgt.y - state.py, nav_tgt.z - state.pz
            local nd = math.sqrt(dx * dx + dy * dy + dz * dz)
            local clear_d = math.max(0, nd - (nav_tgt.radius or 20.0))
            local standoff = (nav_tgt.kind == "planet" or nav_tgt.kind == "star" or nav_tgt.kind == "moon") and 400.0 or 80.0
            if clear_d <= standoff then
                eff_throttle = 0.0
                state.throttle = 0.0
                state.cruise_braking = true
            elseif clear_d < standoff + 260.0 then
                local cap_t = math.max(0.18, math.min(1.0, (clear_d - standoff) / 260.0))
                eff_throttle = cap_t
                state.throttle = cap_t
                if cap_t < 0.95 then state.cruise_braking = true end
            else
                eff_throttle = 1.0
                state.throttle = 1.0
            end
        end

        local vx, vy, vz = state.vx or 0, state.vy or 0, state.vz or 0
        local sub_main = SUB_MAIN_ACCEL * mass_accel
        local sub_assist = SUB_ASSIST_ACCEL * mass_accel
        if state.flight_assist ~= false then
            local desired_fwd = eff_throttle * ship_max_sub
            local tx_v = state.fx * desired_fwd + state.rx * (dstrafe * 18.0)
            local ty_v = state.fy * desired_fwd + state.ry * (dstrafe * 18.0)
            local tz_v = state.fz * desired_fwd + state.rz * (dstrafe * 18.0)
            local dvx, dvy, dvz = tx_v - vx, ty_v - vy, tz_v - vz
            local dv_len = math.sqrt(dvx * dvx + dvy * dvy + dvz * dvz)
            local max_dv = ((dthrot ~= 0) and sub_main or sub_assist) * dt
            if math.abs(eff_throttle) < 0.015 and dstrafe == 0 and dv_len <= max_dv * 2.5 then
                vx, vy, vz = 0, 0, 0
                state.accel_rate = 0
            else
                if dv_len > max_dv and dv_len > 1e-5 then
                    local sc = max_dv / dv_len
                    dvx, dvy, dvz = dvx * sc, dvy * sc, dvz * sc
                end
                vx, vy, vz = vx + dvx, vy + dvy, vz + dvz
                state.accel_rate = (dvx * state.fx + dvy * state.fy + dvz * state.fz) / dt
            end
        else
            local ax = (state.fx * (dthrot * sub_main) + state.rx * (dstrafe * SUB_STRAFE_ACCEL))
            local ay = (state.fy * (dthrot * sub_main) + state.ry * (dstrafe * SUB_STRAFE_ACCEL))
            local az = (state.fz * (dthrot * sub_main) + state.rz * (dstrafe * SUB_STRAFE_ACCEL))
            vx, vy, vz = vx + ax * dt, vy + ay * dt, vz + az * dt
            local nspd = math.sqrt(vx * vx + vy * vy + vz * vz)
            local cap = ship_max_sub * 1.5
            if nspd > cap then
                local sc = cap / nspd
                vx, vy, vz = vx * sc, vy * sc, vz * sc
            end
            state.accel_rate = dthrot * sub_main
        end
        state.vx, state.vy, state.vz = vx, vy, vz
        cur_spd = math.sqrt(vx * vx + vy * vy + vz * vz)
        if cur_spd < 0.05 and math.abs(eff_throttle) < 0.015 and dstrafe == 0 then
            state.vx, state.vy, state.vz = 0, 0, 0
            cur_spd = 0
        end
        state.cur_speed, state.speed = cur_spd, cur_spd
    end

    if state.orbit_assist and state.orbit_assist.body and not state.supercruise then
        local oa = state.orbit_assist
        local body = oa.body
        local rx, ry, rz = state.px - body.x, state.py - body.y, state.pz - body.z
        local dist = math.sqrt(rx * rx + ry * ry + rz * rz)
        if dist < 1.0 then rx, ry, rz, dist = 0, 0, 1, 1 end
        local nrx, nry, nrz = rx / dist, ry / dist, rz / dist

        local nx, ny, nz = 0, 1, 0
        if body.ring_nx then
            nx, ny, nz = math3d.v_norm(body.ring_nx, body.ring_ny or 1, body.ring_nz or 0)
        end
        local tx, ty, tz = math3d.v_cross(nx, ny, nz, nrx, nry, nrz)
        if (tx * tx + ty * ty + tz * tz) < 0.0025 then
            tx, ty, tz = math3d.v_cross(1, 0, 0, nrx, nry, nrz)
        end
        tx, ty, tz = math3d.v_norm(tx, ty, tz)

        if dthrot ~= 0 then
            local min_r = (body.radius or 12000.0) + 600.0
            local max_r = (body.radius or 12000.0) + 15000.0
            oa.radius = math.max(min_r, math.min(max_r, oa.radius + dthrot * 700.0 * dt))
        end

        local rad_err = oa.radius - dist
        local plane_err = -(nrx * nx + nry * ny + nrz * nz) * dist * 0.45
        local orb_spd = math.min(ship_max_sub * 0.88, math.max(30.0, math.sqrt(oa.radius) * 0.42))
        local tvx = tx * orb_spd + nrx * (rad_err * 0.85) + nx * plane_err
        local tvy = ty * orb_spd + nry * (rad_err * 0.85) + ny * plane_err
        local tvz = tz * orb_spd + nrz * (rad_err * 0.85) + nz * plane_err

        local vblend = math.min(1.0, dt * 3.0)
        state.vx = state.vx + (tvx - state.vx) * vblend
        state.vy = state.vy + (tvy - state.vy) * vblend
        state.vz = state.vz + (tvz - state.vz) * vblend
        cur_spd = math.sqrt(state.vx * state.vx + state.vy * state.vy + state.vz * state.vz)
        state.cur_speed, state.speed = cur_spd, cur_spd
        state.throttle = math.min(1.0, cur_spd / math.max(1.0, ship_max_sub))

        if dyaw == 0 and dpitch == 0 and mouse_idle then
            local ob = math.min(1.0, dt * 2.6)
            state.fx, state.fy, state.fz = math3d.v_norm(
                state.fx + (tx - state.fx) * ob,
                state.fy + (ty - state.fy) * ob,
                state.fz + (tz - state.fz) * ob
            )
            state.ux, state.uy, state.uz = math3d.v_norm(
                state.ux + (nx - state.ux) * ob,
                state.uy + (ny - state.uy) * ob,
                state.uz + (nz - state.uz) * ob
            )
            state.rx, state.ry, state.rz = math3d.v_norm(math3d.v_cross(state.ux, state.uy, state.uz, state.fx, state.fy, state.fz))
            state.ux, state.uy, state.uz = math3d.v_cross(state.fx, state.fy, state.fz, state.rx, state.ry, state.rz)
        end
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
