-- =============================================================================
-- Astra Input Handler (Addressable Keybinds, Mouse Flight, Clicks & Gamepad)
-- =============================================================================
local load_mod = _G._astra_load_mod or require
local ctrl     = load_mod("data/controls.dat")
local save     = load_mod("core/save")
local sfx      = load_mod("assets/audio")
local sim      = load_mod("sim/init")
local starport = load_mod("ui/starport")
local menu     = load_mod("ui/menu")

local M = {}

function M.start_or_continue(state, force_new)
    if not force_new and state.has_save then
        sim.continue_game(state)
    else
        sim.reset_game(state)
        state.has_save = save.exists()
    end
end

local function norm_key(key)
    local k = type(key) == "string" and key:lower() or ""
    if k == " " then return "space" end
    if k == "return" then return "enter" end
    return k
end

local function bind_match(binds, action, nk)
    local b = (binds and binds[action]) or ctrl.DEFAULT_BINDS[action]
    return b == nk
end

function M.handle_key(state, win, key, is_special, on_quit)
    local ui = _G.ui
    local nk = norm_key(key)
    local is_esc = (nk == "escape" or nk == "esc")
    if is_esc then
        state._esc_frame = state._frame_tick or 0
        if not state.user_windowed and ui and ui.set_game_mode and win then
            if not ui.is_game_mode or not ui.is_game_mode() then
                ui.set_game_mode(true, win)
            end
        end
    end

    if state.phase == "TITLE" or (state.phase == "PLAY" and state.help_open) then
        if menu.handle_key(state, key, is_special, on_quit) then return end
    end

    if state.phase == "DOCKED" then
        if starport.handle_key(state, key, is_special) then return end
    end

    if is_esc then
        if state.map_open then state.map_open = false; return end
        if state.phase == "PLAY" then
            state.help_open, state.menu_sub, state.menu_cursor = true, nil, 1
            sfx.play_sfx(state, "ui_click"); return
        end
    end

    if is_special then
        if state.map_open and state.galaxy and #state.galaxy > 0 then
            if nk == "left" or nk == "up" then
                state.target_sys_id = ((state.target_sys_id - 2) % #state.galaxy) + 1; return
            elseif nk == "right" or nk == "down" then
                state.target_sys_id = (state.target_sys_id % #state.galaxy) + 1; return
            end
        end
        if nk == "f11" and ui and ui.set_game_mode and win then
            state.user_windowed = not state.user_windowed
            ui.set_game_mode(not state.user_windowed, win); return
        end
    end

    if state.phase ~= "PLAY" and state.phase ~= "DOCKED" then
        if nk == "space" or nk == "enter" then M.start_or_continue(state, false) end
        return
    end

    local binds = (state.settings and state.settings.binds) or ctrl.DEFAULT_BINDS

    if bind_match(binds, "help_menu", nk) and state.phase == "PLAY" then
        state.help_open = not state.help_open
        if state.help_open then state.map_open, state.menu_sub, state.menu_cursor = false, nil, 1 end
        sfx.play_sfx(state, "ui_click"); return
    end

    local function trigger_hold(k_field, lvl_field)
        local now = state.time or 0
        state._last_tap = state._last_tap or {}
        local dt_tap = now - (state._last_tap[k_field] or -10)
        state._last_tap[k_field] = now
        if dt_tap < 0.55 then
            state[k_field] = 0.14
            state[lvl_field] = math.min(1.0, (state[lvl_field] or 0.50) + 0.35)
            return false
        else
            state[k_field] = 0.32
            state[lvl_field] = 0.50
            return true
        end
    end

    if bind_match(binds, "pitch_up", nk) then trigger_hold("k_pu", "k_pu_lvl")
    elseif bind_match(binds, "pitch_down", nk) then trigger_hold("k_pd", "k_pd_lvl")
    elseif bind_match(binds, "yaw_left", nk) then trigger_hold("k_yl", "k_yl_lvl")
    elseif bind_match(binds, "yaw_right", nk) then trigger_hold("k_yr", "k_yr_lvl")
    elseif bind_match(binds, "roll_left", nk) then trigger_hold("k_rl", "k_rl_lvl")
    elseif bind_match(binds, "roll_right", nk) then trigger_hold("k_rr", "k_rr_lvl")
    elseif bind_match(binds, "strafe_left", nk) then trigger_hold("k_sl", "k_sl_lvl")
    elseif bind_match(binds, "strafe_right", nk) then trigger_hold("k_sr", "k_sr_lvl")
    elseif bind_match(binds, "throttle_up", nk) then
        if trigger_hold("k_tu", "k_tu_lvl") then sim.adjust_throttle(state, 0.015) end
    elseif bind_match(binds, "throttle_down", nk) then
        if trigger_hold("k_td", "k_td_lvl") then sim.adjust_throttle(state, -0.015) end
    elseif bind_match(binds, "fire", nk) then state.k_fire = ctrl.KEY_HOLD
    elseif bind_match(binds, "supercruise", nk) then
        sim.toggle_supercruise(state)
    elseif bind_match(binds, "drawer_nav", nk) and state.phase == "PLAY" and not state.map_open then
        state.drawer_left = not state.drawer_left; sfx.play_sfx(state, "ui_click")
    elseif bind_match(binds, "drawer_ship", nk) and state.phase == "PLAY" and not state.map_open then
        state.drawer_right = not state.drawer_right; sfx.play_sfx(state, "ui_click")
    elseif bind_match(binds, "all_stop", nk) then
        if state.supercruise then sim.toggle_supercruise(state) end
        state.cruise_assist = false
        state.orbit_assist = nil
        state.autodock = nil
        state.throttle, state.flight_assist = 0.0, true
        state.msg, state.msg_t = "ALL STOP - FA:ON ZERO THROTTLE", 1.2
    elseif bind_match(binds, "flight_assist", nk) and state.phase == "PLAY" then
        state.flight_assist = not state.flight_assist
        state.msg = state.flight_assist and "FLIGHT ASSIST: ON" or "FLIGHT ASSIST: OFF (NEWTONIAN)"
        state.msg_t = 1.4
    elseif bind_match(binds, "cycle_nav", nk) and state.phase == "PLAY" then
        sim.cycle_nav(state, 1)
    elseif bind_match(binds, "cycle_nav_prev", nk) and state.phase == "PLAY" and not state.map_open then
        sim.cycle_nav(state, -1)
    elseif bind_match(binds, "lock_target", nk) and state.phase == "PLAY" then
        sim.lock_reticle_target(state)
    elseif bind_match(binds, "clear_target", nk) and state.phase == "PLAY" then
        sim.clear_nav_target(state)
    elseif bind_match(binds, "orbital_lines", nk) and state.phase == "PLAY" then
        state.orbital_lines = not state.orbital_lines
        state.msg, state.msg_t = state.orbital_lines and "ORBITAL LINES: ON" or "ORBITAL LINES: OFF", 1.2
    elseif bind_match(binds, "cruise_assist", nk) and state.phase == "PLAY" then
        state.cruise_assist = not state.cruise_assist
        if state.cruise_assist then state.orbit_assist = nil end
        state.msg, state.msg_t = state.cruise_assist and "CRUISE ASSIST: ON" or "CRUISE ASSIST: OFF", 1.2
    elseif bind_match(binds, "orbit_assist", nk) and state.phase == "PLAY" then
        if state.orbit_assist then
            state.orbit_assist = nil
            state.msg, state.msg_t = "ORBIT ASSIST: OFF", 1.2
        else
            local body = state.near_planet
            if not body then
                local nav = state.nav_list and state.nav_list[state.nav_idx]
                if nav and (nav.kind == "planet" or nav.kind == "moon" or nav.kind == "star") then
                    body = nav
                end
            end
            if body then
                local dx, dy, dz = state.px - body.x, state.py - body.y, state.pz - body.z
                local dist = math.sqrt(dx * dx + dy * dy + dz * dz)
                local min_r = (body.radius or 12000.0) + 600.0
                local max_r = (body.radius or 12000.0) + 15000.0
                if dist <= max_r * 2.5 then
                    local r_orb = math.max(min_r, math.min(max_r, dist))
                    state.orbit_assist = { body = body, radius = r_orb }
                    state.cruise_assist = false
                    state.autodock = nil
                    if state.supercruise then sim.toggle_supercruise(state) end
                    state.msg = "ORBITING " .. string.upper(body.name or "BODY")
                    state.msg_t = 1.6
                    sfx.play_sfx(state, "nav_lock")
                else
                    state.msg, state.msg_t = "TOO FAR TO ENTER ORBIT", 1.4
                end
            else
                state.msg, state.msg_t = "NO PLANET/MOON FOR ORBIT", 1.4
            end
        end
    elseif bind_match(binds, "galaxy_map", nk) and state.phase == "PLAY" then
        state.map_open = not state.map_open
    elseif bind_match(binds, "hyperspace", nk) and state.phase == "PLAY" then
        sim.try_warp_jump(state)
    elseif bind_match(binds, "dock", nk) then
        if state.phase == "DOCKED" then sim.undock(state)
        elseif state.phase == "PLAY" then sim.try_dock(state) end
    elseif not is_special and nk == "m" and state.map_open then
        state.map_tab = (state.map_tab == "GALAXY") and "SYSTEM" or "GALAXY"
    elseif not is_special and nk == "r" and state.map_open and state.map_tab ~= "SYSTEM" then
        local flts = { "ALL", "Agricultural", "Industrial", "Mining", "High-Tech", "Anarchy" }
        local cur, nxt = state.map_filter or "ALL", flts[1]
        for i = 1, #flts do if flts[i] == cur then nxt = flts[(i % #flts) + 1]; break end end
        state.map_filter = nxt; sfx.play_sfx(state, "ui_click")
    elseif bind_match(binds, "toggle_mode", nk) and not state.map_open then
        state.settings = state.settings or {}
        local cur_mode = state.settings.control_mode or (state.settings.gamepad and "GAMEPAD" or "MOUSE")
        local new_mode = (cur_mode == "MOUSE") and "GAMEPAD" or "MOUSE"
        state.settings.control_mode = new_mode
        state.settings.gamepad = (new_mode == "GAMEPAD")
        state.mouse_flight = (new_mode == "MOUSE")
        state.msg = (new_mode == "MOUSE") and "CONTROL MODE: MOUSE (KB+M)" or "CONTROL MODE: GAMEPAD"
        state.msg_t = 1.6
        sfx.play_sfx(state, "ui_click")
        save.save_game(state)
    elseif bind_match(binds, "perf_hud", nk) then
        state.show_perf = not state.show_perf
    elseif bind_match(binds, "mute_audio", nk) then
        state.muted = not state.muted
    elseif bind_match(binds, "fullscreen", nk) then
        state.user_windowed = not state.user_windowed
        if ui and ui.set_game_mode and win then ui.set_game_mode(not state.user_windowed, win)
        elseif win and win.toggle_fullscreen then win:toggle_fullscreen() end
    end
end

function M.handle_click(state, cw, ch, lx, ly, on_quit)
    if state.phase == "TITLE" or (state.phase == "PLAY" and state.help_open) then
        if menu.handle_click(state, cw, ch, lx, ly, on_quit) then return end
    end

    if state.phase == "PLAY" and not state.map_open and state.drawer_left then
        local dash_h = math.max(64, math.min(84, math.floor(ch * 0.25)))
        local view_h = ch - dash_h
        local dw, dh = math.min(192, math.floor(cw * 0.34)), math.min(view_h - 46, 196)
        if lx >= 10 and lx <= 10 + dw and ly >= 38 and ly <= 38 + dh then
            local idx = math.floor((ly - 58) / 14) + 1
            if state.nav_list and idx >= 1 and idx <= #state.nav_list then
                state.nav_idx = idx
                state.msg, state.msg_t = "NAV LOCK: " .. state.nav_list[idx].name:upper(), 1.6
                sfx.play_sfx(state, "nav_lock")
            end
            return
        end
    end

    if state.phase == "DOCKED" then
        starport.handle_click(state, cw, ch, lx, ly)
    elseif state.phase ~= "PLAY" then
        M.start_or_continue(state, false)
    elseif state.map_open and state.galaxy then
        local dash_h = math.max(54, math.min(76, math.floor(ch * 0.23)))
        local view_h = ch - dash_h
        local mw, mh = math.min(cw - 24, 400), math.min(view_h - 14, 232)
        local ox, oy = math.floor((cw - mw) * 0.5), math.floor((view_h - mh) * 0.5)
        if ly >= oy and ly <= oy + 20 then
            state.map_tab = (state.map_tab == "GALAXY") and "SYSTEM" or "GALAXY"; return
        end
        if state.map_tab == "GALAXY" then
            local map_x0, map_y0, map_w, map_h = ox + 10, oy + 20, mw - 20, mh - 64
            local best_id, best_d2 = state.target_sys_id, 144
            for _, s in ipairs(state.galaxy) do
                local sx, sy = map_x0 + math.floor((s.gx / 100) * map_w), map_y0 + math.floor((s.gy / 100) * map_h)
                local d2 = (lx - sx) * (lx - sx) + (ly - sy) * (ly - sy)
                if d2 < best_d2 then best_d2, best_id = d2, s.id end
            end
            state.target_sys_id = best_id
        else
            sim.cycle_nav(state, 1)
        end
    else
        sim.fire_lasers(state)
    end
end

function M.update_mouse_flight(state, cx, cy, cw, ch)
    local input = _G.input
    local mode = (state.settings and state.settings.control_mode) or ((state.settings and state.settings.gamepad) and "GAMEPAD" or "MOUSE")
    if mode ~= "MOUSE" or not state.mouse_flight or state.phase ~= "PLAY" or state.map_open or state.help_open or not (input and input.pointer_pos) then
        state.mouse_yaw, state.mouse_pitch, state.mouse_nx, state.mouse_ny = 0, 0, 0, 0; return
    end
    local dash_h = math.max(54, math.min(76, math.floor(ch * 0.23)))
    local view_h = math.max(40, ch - dash_h)
    local px, py = input.pointer_pos()
    if px < cx or px > cx + cw or py < cy or py > cy + view_h then
        state.mouse_yaw, state.mouse_pitch = 0, 0; return
    end
    local nx, ny = ((px - cx) - cw * 0.5) / (cw * 0.5), ((py - cy) - view_h * 0.5) / (view_h * 0.5)
    state.mouse_nx, state.mouse_ny = math.max(-1, math.min(1, nx)), math.max(-1, math.min(1, ny))

    local st = state.settings or {}
    local dead, sens = st.deadzone or 0.08, st.mouse_sens or 1.0
    local function curve(v)
        local av = math.abs(v)
        if av <= dead then return 0 end
        local mag = (av - dead) / (1.0 - dead)
        return (v < 0 and -1 or 1) * (mag * mag * 1.35 * sens)
    end
    state.mouse_yaw = curve(state.mouse_nx)
    local pitch_v = curve(state.mouse_ny)
    state.mouse_pitch = st.invert_pitch and -pitch_v or pitch_v
end

function M.poll_gamepad(state)
    local input = _G.input
    if not input or not input.button_down then return end
    local st = state.settings or {}
    local mode = st.control_mode or (st.gamepad and "GAMEPAD" or "MOUSE")

    if mode ~= "GAMEPAD" then
        if state.phase == "PLAY" and not state.map_open and not state.help_open then
            local binds = st.binds or ctrl.DEFAULT_BINDS
            if binds.pitch_up == "up" and input.button_down("UP") then state.k_pu, state.k_pu_lvl = 0.04, 1.0 end
            if binds.pitch_down == "down" and input.button_down("DOWN") then state.k_pd, state.k_pd_lvl = 0.04, 1.0 end
            if binds.yaw_left == "left" and input.button_down("LEFT") then state.k_yl, state.k_yl_lvl = 0.04, 1.0 end
            if binds.yaw_right == "right" and input.button_down("RIGHT") then state.k_yr, state.k_yr_lvl = 0.04, 1.0 end
            if binds.fire == "space" and input.button_down("A") then state.k_fire = 0.04 end
        end
        return
    end

    state.mouse_flight = false
    if input.button_pressed and input.button_pressed("START") then
        state.help_open = not state.help_open
        if state.help_open then state.menu_sub, state.menu_cursor = nil, 1 end
        sfx.play_sfx(state, "ui_click")
    end
    if state.phase ~= "PLAY" then
        if input.button_pressed and input.button_pressed("A") then
            if state.phase == "DOCKED" then sim.undock(state) else M.start_or_continue(state, false) end
        end
        return
    end
    if state.map_open or state.help_open then return end

    local inv = st.invert_pitch == true
    if input.button_down("UP") then
        if inv then state.k_pd, state.k_pd_lvl = ctrl.KEY_HOLD, 1.0
        else state.k_pu, state.k_pu_lvl = ctrl.KEY_HOLD, 1.0 end
    end
    if input.button_down("DOWN") then
        if inv then state.k_pu, state.k_pu_lvl = ctrl.KEY_HOLD, 1.0
        else state.k_pd, state.k_pd_lvl = ctrl.KEY_HOLD, 1.0 end
    end
    if input.button_down("LEFT") then state.k_yl, state.k_yl_lvl = ctrl.KEY_HOLD, 1.0 end
    if input.button_down("RIGHT") then state.k_yr, state.k_yr_lvl = ctrl.KEY_HOLD, 1.0 end
    if input.button_down("L1") then state.k_rl, state.k_rl_lvl = ctrl.KEY_HOLD, 1.0 end
    if input.button_down("R1") then state.k_rr, state.k_rr_lvl = ctrl.KEY_HOLD, 1.0 end
    if input.button_down("X") then
        state.k_tu, state.k_tu_lvl = ctrl.KEY_HOLD, 1.0
        sim.adjust_throttle(state, 0.025)
    end
    if input.button_down("Y") then
        state.k_td, state.k_td_lvl = ctrl.KEY_HOLD, 1.0
        sim.adjust_throttle(state, -0.025)
    end
    if input.button_down("A") then state.k_fire = ctrl.KEY_HOLD end
    if input.button_pressed and input.button_pressed("B") then sim.toggle_supercruise(state) end
    if input.button_pressed and input.button_pressed("SELECT") then sim.cycle_nav(state, 1) end
end

return M
