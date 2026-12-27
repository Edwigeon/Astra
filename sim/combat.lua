-- =============================================================================
-- Astra Combat, Weapons, Projectiles & Wave Simulation
-- =============================================================================
local load_mod = _G._astra_load_mod or require
local pal      = load_mod("data/palette.dat")
local math3d   = load_mod("core/math3d")
local sfx      = load_mod("assets/audio")

local M = {}

M.ENEMIES_ENABLED = false

function M.spawn_wave(state, w_num)
    if not M.ENEMIES_ENABLED then return end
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
            yaw = a + 3.14, pitch = 0, roll = 0,
            hp = 35 + w_num * 10,
            atk_cd = 1.6 + math.random() * 2.0,
            flash = 0,
        }
    end
end

function M.spawn_explosion(state, x, y, z, col)
    for _ = 1, 10 do
        state.shards[#state.shards + 1] = {
            x = x, y = y, z = z,
            vx = (math.random() - 0.5) * 16, vy = (math.random() - 0.5) * 16, vz = (math.random() - 0.5) * 16,
            dx = (math.random() - 0.5) * 1.8, dy = (math.random() - 0.5) * 1.8, dz = (math.random() - 0.5) * 1.8,
            col = col, life = 0.7 + math.random() * 0.5,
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
            from_player = true, col = pal.COL_CYAN, life = 1.2,
        }
    end
end

function M.step_combat(state, dt)
    for i = #state.enemies, 1, -1 do
        local e = state.enemies[i]
        if e.flash > 0 then e.flash = math.max(0, e.flash - dt) end
        local dx, dy, dz = state.px - e.x, state.py - e.y, state.pz - e.z
        local dist = math.sqrt(dx * dx + dy * dy + dz * dz)
        local ndx, ndy, ndz = math3d.v_norm(dx, dy, dz)

        if dist < 110.0 and not state.supercruise then
            local desired_vx, desired_vy, desired_vz
            if dist > 16.0 then
                desired_vx, desired_vy, desired_vz = ndx * 13.0, ndy * 13.0, ndz * 13.0
            else
                local tx, ty, tz = math3d.v_cross(ndx, ndy, ndz, 0, 1, 0)
                desired_vx = tx * 12.0 - ndx * 3.0
                desired_vy = ty * 12.0 + math.sin(state.time + i) * 4.0
                desired_vz = tz * 12.0 - ndz * 3.0
            end
            e.vx = e.vx + (desired_vx - e.vx) * math.min(1, dt * 2.2)
            e.vy = e.vy + (desired_vy - e.vy) * math.min(1, dt * 2.2)
            e.vz = e.vz + (desired_vz - e.vz) * math.min(1, dt * 2.2)
            e.x, e.y, e.z = e.x + e.vx * dt, e.y + e.vy * dt, e.z + e.vz * dt
            e.yaw = math.atan2(e.vx, e.vz)
            e.roll = math.sin(state.time * 2.0 + i) * 0.45

            e.atk_cd = e.atk_cd - dt
            if e.atk_cd <= 0 and dist < 48.0 then
                e.atk_cd = math.max(0.9, 2.5 - state.wave * 0.15)
                local bspd = 42.0
                state.bolts[#state.bolts + 1] = {
                    x = e.x, y = e.y, z = e.z,
                    vx = ndx * bspd, vy = ndy * bspd, vz = ndz * bspd,
                    from_player = false, col = pal.COL_GOLD, life = 1.6,
                }
            end
        end
    end

    for i = #state.bolts, 1, -1 do
        local b = state.bolts[i]
        b.life = b.life - dt
        b.x, b.y, b.z = b.x + b.vx * dt, b.y + b.vy * dt, b.z + b.vz * dt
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
                        M.spawn_explosion(state, e.x, e.y, e.z, pal.COL_CRIMSON_3)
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
                            M.spawn_explosion(state, a.x, a.y, a.z, pal.COL_AMBER_2)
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

        if not alive then table.remove(state.bolts, i) end
    end

    for i = #state.shards, 1, -1 do
        local s = state.shards[i]
        s.life = s.life - dt
        if s.life <= 0 then
            table.remove(state.shards, i)
        else
            s.x, s.y, s.z = s.x + s.vx * dt, s.y + s.vy * dt, s.z + s.vz * dt
        end
    end

    if M.ENEMIES_ENABLED and #state.enemies == 0 then
        state.shield = math.min(100, state.shield + 20)
        sfx.play_sfx(state, "wave")
        M.spawn_wave(state, state.wave + 1)
    end
end

return M
