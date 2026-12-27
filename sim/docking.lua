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

    -- Planetary Surface Port Auto-Dock when in orbital approach (< 2.6km altitude)
    local pl = state.near_planet
    if pl and pl.ports and pl.ports[1] and (state.planet_alt or 999999) <= 260.0 then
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
        local port = pl.ports[1]
        state.autodock = { planet = pl, port = port, stage = "DESCENT", timer = 0 }
        state.msg = "PLANETARY AUTODOCK: DESCENT CLEARANCE"
        state.msg_t = 2.0
        sfx.play_sfx(state, "nav_lock")
        return
    end

    state.msg = "APPROACH STATION OR CITY (<2.6km)"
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

    -- Planetary Surface Port Auto-Descent
    if ad.port and ad.planet then
        local port = ad.port
        local tgt_x, tgt_y, tgt_z
        local tgt_spd = 32.0
        if ad.stage == "DESCENT" then
            tgt_x = port.x + port.nx * 72.0
            tgt_y = port.y + port.ny * 72.0
            tgt_z = port.z + port.nz * 72.0
            local dx, dy, dz = tgt_x - state.px, tgt_y - state.py, tgt_z - state.pz
            if math.sqrt(dx * dx + dy * dy + dz * dz) < 22.0 then
                ad.stage = "ENTRY"
                state.msg = "AUTODOCK: FINAL LANDING BURN"
                state.msg_t = 1.5
                sfx.play_sfx(state, "nav_lock")
            end
        else
            tgt_x, tgt_y, tgt_z = port.x, port.y, port.z
            tgt_spd = 18.0
            local dx, dy, dz = port.x - state.px, port.y - state.py, port.z - state.pz
            if (dx * dx + dy * dy + dz * dz) < (32.0 * 32.0) then
                M.complete_dock(state, port)
                return true
            end
        end

        local dx, dy, dz = tgt_x - state.px, tgt_y - state.py, tgt_z - state.pz
        local d = math.sqrt(dx * dx + dy * dy + dz * dz)
        local nx, ny, nz = math3d.v_norm(dx, dy, dz)
        local blend = math.min(1.0, dt * 3.0)
        state.fx, state.fy, state.fz = math3d.v_norm(
            state.fx + (nx - state.fx) * blend,
            state.fy + (ny - state.fy) * blend,
            state.fz + (nz - state.fz) * blend
        )
        local up_x, up_y, up_z = 0, 1, 0
        if math.abs(state.fy) > 0.95 then up_x, up_y, up_z = 0, 0, -1 end
        state.rx, state.ry, state.rz = math3d.v_norm(math3d.v_cross(up_x, up_y, up_z, state.fx, state.fy, state.fz))
        state.ux, state.uy, state.uz = math3d.v_cross(state.fx, state.fy, state.fz, state.rx, state.ry, state.rz)

        local spd = math.min(tgt_spd, math.max(10.0, d * 0.70))
        state.vx, state.vy, state.vz = nx * spd, ny * spd, nz * spd
        state.vel_x, state.vel_y, state.vel_z = state.vx, state.vy, state.vz
        state.cur_speed, state.speed = spd, spd
        state.throttle = spd / (state.max_speed or M.MAX_SUB_SPEED)
        return true
    end

    local st = ad.station or state.near_station
    if not st then state.autodock = nil; return false end

    local tgt_x, tgt_y, tgt_z
    local tgt_spd = 26.0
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
    else
        tgt_x, tgt_y, tgt_z = st.x, st.y, st.z - 18.0
        tgt_spd = 16.0
        local dx, dy, dz = st.x - state.px, st.y - state.py, st.z - state.pz
        if (dx * dx + dy * dy + dz * dz) < (26.0 * 26.0) then
            M.complete_dock(state, st)
            return true
        end
    end

    local dx, dy, dz = tgt_x - state.px, tgt_y - state.py, tgt_z - state.pz
    local d = math.sqrt(dx * dx + dy * dy + dz * dz)
    local nx, ny, nz = math3d.v_norm(dx, dy, dz)
    if ad.stage == "ALIGN" then nx, ny, nz = 0, 0, 1 end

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

    local spd = (ad.stage == "ALIGN") and 6.0 or math.min(tgt_spd, math.max(8.0, d * 0.65))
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
