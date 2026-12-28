-- =============================================================================
-- Astra Docking & Auto-Docking Computer Simulation
-- =============================================================================
local load_mod = _G._astra_load_mod or require
local math3d   = load_mod("core/math3d")
local save     = load_mod("core/save")
local economy  = load_mod("core/economy")
local sfx      = load_mod("assets/audio")

local M = {}

M.MAX_SUB_SPEED = 60.0

function M.complete_dock(state, st)
    state.phase = "DOCKED"
    state.docked_station = st
    state.autodock = nil
    state.orbit_assist = nil
    state.cruise_assist = false
    state.throttle = 0
    state.dock_tab = 1
    state.dock_cursor = 1
    state.shield = economy.get_max_shield(state)
    state.energy = 100
    state.speed = 0
    state.cur_speed = 0
    state.vx, state.vy, state.vz = 0, 0, 0
    state.vel_x, state.vel_y, state.vel_z = 0, 0, 0
    local done_cnt, payout = economy.check_docked_missions(state)
    if done_cnt > 0 then
        state.msg = string.format("DOCKED - %d MISSION(S) PAID +%dCR", done_cnt, payout)
    else
        state.msg = "DOCKED AT " .. (st and st.name:upper() or "STATION")
    end
    state.msg_t = 2.4
    sfx.play_sfx(state, "dock")
    save.save_game(state)
end

function M.try_dock(state)
    if state.phase ~= "PLAY" then return end
    local st = state.near_station
    if st and (state.station_dist or 999999) <= 260.0 then
        if state.station_dist <= 65.0 and state.speed <= 18.0 and not state.supercruise then
            M.complete_dock(state, st)
            return
        end

        if economy.has_autodock(state) then
            if state.supercruise then
                state.supercruise = false
                state.cur_speed = math.min(state.max_speed or M.MAX_SUB_SPEED, 28.0)
                state.speed = state.cur_speed
            end
            state.orbit_assist = nil
            state.cruise_assist = false
            state.autodock = { station = st, stage = "APPROACH", timer = 0 }
            state.msg = "AUTODOCK ENGAGED: CLEARANCE GRANTED"
            state.msg_t = 2.0
            sfx.play_sfx(state, "nav_lock")
        elseif state.station_dist <= 65.0 then
            state.msg = "SLOW DOWN TO DOCK (<180m/s)"
            state.msg_t = 1.4
        else
            state.msg = "APPROACH SLOT (<650m) TO DOCK"
            state.msg_t = 1.5
        end
        return
    end

    -- Planetary Surface Port Auto-Dock when in orbital approach (< 25km altitude)
    local pl = state.near_planet
    if pl and pl.ports and pl.ports[1] and (state.planet_alt or 999999) <= 2500.0 then
        if not economy.has_autodock(state) then
            state.msg = "PLANETARY LANDING REQUIRES AUTODOCK"
            state.msg_t = 1.6
            return
        end
        if state.supercruise then
            state.supercruise = false
            state.cur_speed = math.min(state.max_speed or M.MAX_SUB_SPEED, 32.0)
            state.speed = state.cur_speed
        end
        state.orbit_assist = nil
        state.cruise_assist = false
        local port = pl.ports[1]
        state.autodock = { planet = pl, port = port, stage = "DESCENT", timer = 0 }
        state.msg = "PLANETARY AUTODOCK: DESCENT CLEARANCE"
        state.msg_t = 2.0
        sfx.play_sfx(state, "nav_lock")
        return
    end

    state.msg = "APPROACH STATION (<2.6km) OR CITY (<25km)"
    state.msg_t = 1.5
end

function M.step_autodock(state, dt, manual_override)
    local ad = state.autodock
    if not ad then return false end
    if manual_override or state.supercruise then
        state.autodock = nil
        state.msg = "AUTODOCK OVERRIDDEN"
        state.msg_t = 1.4
        return false
    end

    ad.timer = (ad.timer or 0) + dt

    -- Planetary Surface Port Auto-Descent -> Pad Align -> Vertical Touchdown
    if ad.port and ad.planet then
        local port = ad.port
        local pnx, pny, pnz = port.nx, port.ny, port.nz
        local tgt_x, tgt_y, tgt_z
        local tgt_spd = 36.0
        local min_spd = 10.0
        local level_to_pad = false

        if ad.stage == "DESCENT" then
            tgt_x = port.x + pnx * 450.0
            tgt_y = port.y + pny * 450.0
            tgt_z = port.z + pnz * 450.0
            local dx, dy, dz = tgt_x - state.px, tgt_y - state.py, tgt_z - state.pz
            if math.sqrt(dx * dx + dy * dy + dz * dz) < 20.0 then
                ad.stage = "PAD ALIGN"
                state.msg = "AUTODOCK: ALIGNING WITH PAD"
                state.msg_t = 1.5
                sfx.play_sfx(state, "ui_click")
            end
        elseif ad.stage == "PAD ALIGN" then
            tgt_x = port.x + pnx * 24.0
            tgt_y = port.y + pny * 24.0
            tgt_z = port.z + pnz * 24.0
            tgt_spd = 16.0
            min_spd = 5.0
            level_to_pad = true
            local dx, dy, dz = tgt_x - state.px, tgt_y - state.py, tgt_z - state.pz
            local up_dot = (state.ux or 0) * pnx + (state.uy or 1) * pny + (state.uz or 0) * pnz
            if math.sqrt(dx * dx + dy * dy + dz * dz) < 8.0 and up_dot > 0.94 then
                ad.stage = "TOUCHDOWN"
                state.msg = "AUTODOCK: PAD TOUCHDOWN"
                state.msg_t = 1.5
                sfx.play_sfx(state, "nav_lock")
            end
        else
            tgt_x = port.x + pnx * 8.0
            tgt_y = port.y + pny * 8.0
            tgt_z = port.z + pnz * 8.0
            tgt_spd = 10.0
            min_spd = 4.0
            level_to_pad = true
            local dx, dy, dz = tgt_x - state.px, tgt_y - state.py, tgt_z - state.pz
            if (dx * dx + dy * dy + dz * dz) < (4.5 * 4.5) then
                M.complete_dock(state, port)
                return true
            end
        end

        local dx, dy, dz = tgt_x - state.px, tgt_y - state.py, tgt_z - state.pz
        local d = math.sqrt(dx * dx + dy * dy + dz * dz)
        local dir_x, dir_y, dir_z = math3d.v_norm(dx, dy, dz)

        local blend = math.min(1.0, dt * 3.2)
        if level_to_pad then
            -- Level ship belly parallel to pad: up -> port normal, forward -> tangent
            local fdot = state.fx * pnx + state.fy * pny + state.fz * pnz
            local tx, ty, tz = state.fx - fdot * pnx, state.fy - fdot * pny, state.fz - fdot * pnz
            if (tx * tx + ty * ty + tz * tz) < 0.01 then
                local ref_x, ref_y, ref_z = 0, 0, 1
                if math.abs(pnz) > 0.9 then ref_x, ref_y, ref_z = 1, 0, 0 end
                tx, ty, tz = math3d.v_cross(pnx, pny, pnz, ref_x, ref_y, ref_z)
            end
            tx, ty, tz = math3d.v_norm(tx, ty, tz)
            state.fx, state.fy, state.fz = math3d.v_norm(
                state.fx + (tx - state.fx) * blend,
                state.fy + (ty - state.fy) * blend,
                state.fz + (tz - state.fz) * blend
            )
            state.ux, state.uy, state.uz = math3d.v_norm(
                (state.ux or 0) + (pnx - (state.ux or 0)) * blend,
                (state.uy or 1) + (pny - (state.uy or 1)) * blend,
                (state.uz or 0) + (pnz - (state.uz or 0)) * blend
            )
            state.rx, state.ry, state.rz = math3d.v_norm(math3d.v_cross(state.ux, state.uy, state.uz, state.fx, state.fy, state.fz))
            state.ux, state.uy, state.uz = math3d.v_cross(state.fx, state.fy, state.fz, state.rx, state.ry, state.rz)
        else
            state.fx, state.fy, state.fz = math3d.v_norm(
                state.fx + (dir_x - state.fx) * blend,
                state.fy + (dir_y - state.fy) * blend,
                state.fz + (dir_z - state.fz) * blend
            )
            local up_x, up_y, up_z = 0, 1, 0
            if math.abs(state.fy) > 0.95 then up_x, up_y, up_z = 0, 0, -1 end
            state.rx, state.ry, state.rz = math3d.v_norm(math3d.v_cross(up_x, up_y, up_z, state.fx, state.fy, state.fz))
            state.ux, state.uy, state.uz = math3d.v_cross(state.fx, state.fy, state.fz, state.rx, state.ry, state.rz)
        end

        local spd = math.min(tgt_spd, math.max(min_spd, d * 0.65))
        state.vx, state.vy, state.vz = dir_x * spd, dir_y * spd, dir_z * spd
        state.vel_x, state.vel_y, state.vel_z = state.vx, state.vy, state.vz
        state.cur_speed, state.speed = spd, spd
        state.throttle = spd / (state.max_speed or M.MAX_SUB_SPEED)
        return true
    end

    local st = ad.station or state.near_station
    if not st then state.autodock = nil; return false end

    local tgt_x, tgt_y, tgt_z
    local tgt_spd = 26.0
    local min_spd = 8.0
    if ad.stage == "APPROACH" then
        tgt_x, tgt_y, tgt_z = st.x, st.y, st.z - 110.0
        local dx, dy, dz = tgt_x - state.px, tgt_y - state.py, tgt_z - state.pz
        if math.sqrt(dx * dx + dy * dy + dz * dz) < 18.0 then
            ad.stage = "ALIGN"
            sfx.play_sfx(state, "ui_click")
        end
    elseif ad.stage == "ALIGN" then
        tgt_x, tgt_y, tgt_z = st.x, st.y, st.z - 75.0
        tgt_spd = 14.0
        if (state.fz or 0) > 0.96 then
            ad.stage = "ENTRY"
            state.msg = "AUTODOCK: ENTERING SLOT"
            state.msg_t = 1.5
            sfx.play_sfx(state, "nav_lock")
        end
    elseif ad.stage == "ENTRY" then
        tgt_x, tgt_y, tgt_z = st.x, st.y, st.z - 8.0
        tgt_spd = 16.0
        local dx, dy, dz = tgt_x - state.px, tgt_y - state.py, tgt_z - state.pz
        if (dx * dx + dy * dy + dz * dz) < (10.0 * 10.0) then
            ad.stage = "PAD"
            state.msg = "AUTODOCK: LANDING PAD"
            state.msg_t = 1.5
            sfx.play_sfx(state, "ui_click")
        end
    else
        tgt_x, tgt_y, tgt_z = st.x, st.y - 4.0, st.z + 4.0
        tgt_spd = 8.0
        min_spd = 4.0
        local dx, dy, dz = tgt_x - state.px, tgt_y - state.py, tgt_z - state.pz
        if (dx * dx + dy * dy + dz * dz) < (3.5 * 3.5) then
            M.complete_dock(state, st)
            return true
        end
    end

    local dx, dy, dz = tgt_x - state.px, tgt_y - state.py, tgt_z - state.pz
    local d = math.sqrt(dx * dx + dy * dy + dz * dz)
    local nx, ny, nz = math3d.v_norm(dx, dy, dz)
    if ad.stage == "ALIGN" or ad.stage == "PAD" then nx, ny, nz = 0, 0, 1 end

    local blend = math.min(1.0, dt * 3.2)
    state.fx, state.fy, state.fz = math3d.v_norm(
        state.fx + (nx - state.fx) * blend,
        state.fy + (ny - state.fy) * blend,
        state.fz + (nz - state.fz) * blend
    )
    local up_x, up_y, up_z = 0, 1, 0
    if math.abs(state.fy) > 0.95 then up_x, up_y, up_z = 0, 0, -1 end
    state.rx, state.ry, state.rz = math3d.v_norm(math3d.v_cross(up_x, up_y, up_z, state.fx, state.fy, state.fz))
    state.ux, state.uy, state.uz = math3d.v_cross(state.fx, state.fy, state.fz, state.rx, state.ry, state.rz)

    local spd = (ad.stage == "ALIGN") and 6.0 or math.min(tgt_spd, math.max(min_spd, d * 0.60))
    local dir_x, dir_y, dir_z = math3d.v_norm(dx, dy, dz)
    state.vx, state.vy, state.vz = dir_x * spd, dir_y * spd, dir_z * spd
    state.vel_x, state.vel_y, state.vel_z = state.vx, state.vy, state.vz
    state.cur_speed, state.speed = spd, spd
    state.throttle = spd / (state.max_speed or M.MAX_SUB_SPEED)
    return true
end

function M.undock(state)
    if state.phase ~= "DOCKED" then return end
    local st = state.docked_station or state.stations[1]
    if st and st.kind == "surface_port" then
        state.px = st.x + st.nx * 58.0
        state.py = st.y + st.ny * 58.0
        state.pz = st.z + st.nz * 58.0
        state.fx, state.fy, state.fz = st.nx, st.ny, st.nz
        local up_x, up_y, up_z = 0, 1, 0
        if math.abs(state.fy) > 0.95 then up_x, up_y, up_z = 0, 0, -1 end
        state.rx, state.ry, state.rz = math3d.v_norm(math3d.v_cross(up_x, up_y, up_z, state.fx, state.fy, state.fz))
        state.ux, state.uy, state.uz = math3d.v_cross(state.fx, state.fy, state.fz, state.rx, state.ry, state.rz)
        state.vx, state.vy, state.vz = st.nx * 12.0, st.ny * 12.0, st.nz * 12.0
        state.vel_x, state.vel_y, state.vel_z = state.vx, state.vy, state.vz
        state.speed, state.cur_speed = 12.0, 12.0
        state.throttle = 12.0 / M.MAX_SUB_SPEED
        state.phase = "PLAY"
        state.msg = "LAUNCHED - ASCENDING TO ORBIT"
    else
        if st then state.px, state.py, state.pz = st.x, st.y, st.z - 42 end
        state.rx, state.ry, state.rz = 1, 0, 0
        state.ux, state.uy, state.uz = 0, 1, 0
        state.fx, state.fy, state.fz = 0, 0, 1
        state.vx, state.vy, state.vz = 0, 0, 10.0
        state.vel_x, state.vel_y, state.vel_z = 0, 0, 10.0
        state.speed, state.cur_speed = 10.0, 10.0
        state.throttle = 10.0 / M.MAX_SUB_SPEED
        state.phase = "PLAY"
        state.msg = "UNDOCKED - CLEAR OF BAY"
    end
    state.msg_t = 1.8
    save.save_game(state)
end

return M
