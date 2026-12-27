-- =============================================================================
-- Astra Main Entrypoint
-- Path: user://astra/main.lua
-- =============================================================================
local function load_mod(name)
    local fs = _G.fs
    local p = "user://astra/" .. name .. ".lua"
    if fs and fs.exists and fs.read and fs.exists(p) then
        local src = fs.read(p)
        if src then
            local fn, err = load(src, p)
            if fn then return fn() else error(err) end
        end
    end
    return require(name)
end
_G._astra_load_mod = load_mod

local cfg      = load_mod("config")
local sim      = load_mod("sim")
local renderer = load_mod("renderer")
local save     = load_mod("save")
local sfx      = load_mod("audio")

local elite_app = {}
local vdp   = _G.vdp
local input = _G.input
local task  = _G.task
local ui    = _G.ui

if not vdp or not vdp.set_plane1_pixel then
    if _G.term and _G.term.print then
        _G.term.print("Elite-32: VDP Plane 1 pixel API not available.")
    else
        print("Elite-32: VDP Plane 1 pixel API not available.")
    end
    return
end

local state = {
    phase = "TITLE",
    time = 0,
    wave = 1,
    score = 0,
    show_perf = true,
    muted = false,

    px = 0, py = 0, pz = -36,
    rx = 1, ry = 0, rz = 0,
    ux = 0, uy = 1, uz = 0,
    fx = 0, fy = 0, fz = 1,

    speed = 10.0,
    max_speed = 60.0,
    cur_speed = 10.0,
    throttle = 0.16,
    sc_throttle = 0.85,
    supercruise = false,
    flight_assist = true,
    cruise_assist = false,
    orbital_lines = true,
    vx = 0, vy = 0, vz = 10.0,
    stop_dist = 0,
    sc_overshoot = false,
    accel_rate = 0,
    soi_name = nil,
    map_open = false,
    help_open = false,
    drawer_left = false,
    drawer_right = false,
    has_save = save.exists(),
    map_tab = "GALAXY", -- GALAXY or SYSTEM
    ship_id = "talon",
    hull = 100,
    upgrades = {},
    cargo = {},
    missions = {},
    discovered = {},
    bounties = {},
    reputation = {},
    settings = {
        mouse_sens = 1.0,
        invert_pitch = false,
        deadzone = 0.08,
    },
    warp_t = 0,
    fuel = 14.0,
    max_fuel = 14.0,
    credits = 250,
    sys_id = 1,
    target_sys_id = 2,
    galaxy = {},
    planets = {},
    stations = {},
    star = nil,
    nav_list = {},
    nav_idx = 1,
    near_planet = nil,
    planet_alt = 0,
    near_station = nil,
    station_dist = 999999,
    heat = 0,
    vel_x = 0, vel_y = 0, vel_z = 10,
    msg = "",
    msg_t = 0,
    shield = 100,
    energy = 100,
    fire_cd = 0,
    laser_flash = 0,
    hurt_flash = 0,

    mouse_flight = true,
    mouse_yaw = 0,
    mouse_pitch = 0,
    mouse_nx = 0,
    mouse_ny = 0,

    enemies = {},
    asteroids = {},
    bolts = {},
    shards = {},
    stars = {},
    sky_stars = {},

    tx_x = {}, tx_y = {}, tx_z = {},

    k_pu = 0, k_pd = 0, k_yl = 0, k_yr = 0,
    k_rl = 0, k_rr = 0, k_tu = 0, k_td = 0,
    k_sl = 0, k_sr = 0,
    k_boost = 0, k_fire = 0,

    perf = {
        fps = 60, frames = 0, last_ms = 0,
        cyc_last = 0, cyc_avg = 0, cyc_peak = 0, mem_kb = 0,
    },
}

local STAR_COLORS = { cfg.COL_WHITE, cfg.COL_CYAN, cfg.COL_GOLD, cfg.COL_CRIMSON_3, cfg.COL_ARCANE_3 }
-- Local micro-dust bubble (speed parallax)
for i = 1, 40 do
    state.stars[i] = {
        x = (math.random() - 0.5) * 48,
        y = (math.random() - 0.5) * 48,
        z = (math.random() - 0.5) * 48,
        col = cfg.COL_SILVER,
    }
end
-- Infinite skybox unit-sphere stars & nebula clusters (rotation-only)
for i = 1, 76 do
    local th = math.random() * 6.283185
    local ph = math.acos(2.0 * math.random() - 1.0)
    local sp = math.sin(ph)
    state.sky_stars[i] = {
        dx = sp * math.cos(th),
        dy = math.cos(ph),
        dz = sp * math.sin(th),
        col = STAR_COLORS[(i % #STAR_COLORS) + 1],
        bright = (i % 3 == 0),
    }
end

local function start_or_continue(force_new)
    if not force_new and state.has_save then
        sim.continue_game(state)
    else
        sim.reset_game(state)
        state.has_save = save.exists()
    end
end

local function toggle_setting(idx)
    local st = state.settings
    if idx == 1 then
        local vals = { 0.6, 1.0, 1.4, 1.8 }
        local cur = st.mouse_sens or 1.0
        local next_v = vals[1]
        for i = 1, #vals do
            if math.abs(cur - vals[i]) < 0.05 then
                next_v = vals[(i % #vals) + 1]
                break
            end
        end
        st.mouse_sens = next_v
    elseif idx == 2 then
        st.invert_pitch = not st.invert_pitch
    elseif idx == 3 then
        local vals = { 0.04, 0.08, 0.14 }
        local cur = st.deadzone or 0.08
        local next_v = vals[1]
        for i = 1, #vals do
            if math.abs(cur - vals[i]) < 0.01 then
                next_v = vals[(i % #vals) + 1]
                break
            end
        end
        st.deadzone = next_v
    elseif idx == 4 then
        state.muted = not state.muted
    elseif idx == 5 then
        state.show_perf = not state.show_perf
    end
    sfx.play_sfx(state, "ui_click")
    save.save_game(state)
end

local function handle_key(key, is_special)
    local k = type(key) == "string" and key:lower() or ""
    if is_special then
        if state.map_open and state.galaxy and #state.galaxy > 0 then
            if k == "left" or k == "up" then
                state.target_sys_id = ((state.target_sys_id - 2) % #state.galaxy) + 1
            elseif k == "right" or k == "down" then
                state.target_sys_id = (state.target_sys_id % #state.galaxy) + 1
            end
            return
        end
        if k == "escape" then
            if state.help_open then state.help_open = false; return end
            if state.map_open then state.map_open = false; return end
        elseif k == "up" then state.k_pu = cfg.KEY_HOLD
        elseif k == "down" then state.k_pd = cfg.KEY_HOLD
        elseif k == "left" then state.k_yl = cfg.KEY_HOLD
        elseif k == "right" then state.k_yr = cfg.KEY_HOLD
        elseif k == "tab" then sim.toggle_supercruise(state)
        elseif k == "space" or k == "enter" or k == "return" then
            if state.phase == "DOCKED" then sim.undock(state)
            elseif state.phase ~= "PLAY" then start_or_continue(false)
            elseif state.help_open then state.help_open = false
            else state.k_fire = cfg.KEY_HOLD end
        elseif k == "f11" and ui and ui.set_game_mode and elite_app.win then
            ui.set_game_mode(not (elite_app.win.fullscreen == true), elite_app.win)
        end
        return
    end

    if k == "h" then
        state.help_open = not state.help_open
        if state.help_open then state.map_open = false end
        sfx.play_sfx(state, "ui_click")
        return
    end

    if state.help_open then
        if k == "1" or k == "2" or k == "3" or k == "4" or k == "5" then
            toggle_setting(tonumber(k))
            return
        elseif k == "s" then
            if save.save_game(state) then
                state.has_save = true
                state.msg = "COMMANDER LOG SAVED"
                state.msg_t = 1.4
                sfx.play_sfx(state, "nav_lock")
            end
            return
        end
    end

    if k == " " then
        if state.phase == "DOCKED" then sim.undock(state)
        elseif state.phase ~= "PLAY" then start_or_continue(false)
        elseif state.help_open then state.help_open = false
        else state.k_fire = cfg.KEY_HOLD end
    elseif k == "1" and state.phase == "PLAY" and not state.map_open then
        state.drawer_left = not state.drawer_left
        sfx.play_sfx(state, "ui_click")
    elseif k == "2" and state.phase == "PLAY" and not state.map_open then
        state.drawer_right = not state.drawer_right
        sfx.play_sfx(state, "ui_click")
    elseif state.phase == "TITLE" and k == "n" then
        start_or_continue(true)
    elseif k == "w" then state.k_tu = cfg.KEY_HOLD
    elseif k == "s" then state.k_td = cfg.KEY_HOLD
    elseif k == "a" then state.k_rl = cfg.KEY_HOLD
    elseif k == "d" then state.k_rr = cfg.KEY_HOLD
    elseif k == "q" then state.k_sl = cfg.KEY_HOLD
    elseif k == "e" then state.k_sr = cfg.KEY_HOLD
    elseif k == "x" then
        if state.supercruise then sim.toggle_supercruise(state) end
        state.throttle = 0.0
        state.flight_assist = true
        state.msg = "ALL STOP - FA:ON ZERO THROTTLE"
        state.msg_t = 1.2
    elseif k == "z" and state.phase == "PLAY" then
        state.flight_assist = not state.flight_assist
        state.msg = state.flight_assist and "FLIGHT ASSIST: ON" or "FLIGHT ASSIST: OFF (NEWTONIAN)"
        state.msg_t = 1.4
    elseif k == "b" then sim.toggle_supercruise(state)
    elseif k == "v" and state.phase == "PLAY" then sim.cycle_nav(state, 1)
    elseif k == "o" and state.phase == "PLAY" then
        state.orbital_lines = not state.orbital_lines
        state.msg = state.orbital_lines and "ORBITAL LINES: ON" or "ORBITAL LINES: OFF"
        state.msg_t = 1.2
    elseif k == "u" and state.phase == "PLAY" then
        state.cruise_assist = not state.cruise_assist
        state.msg = state.cruise_assist and "CRUISE ASSIST: ON" or "CRUISE ASSIST: OFF"
        state.msg_t = 1.2
    elseif k == "g" and state.phase == "PLAY" then state.map_open = not state.map_open
    elseif k == "j" and state.phase == "PLAY" then sim.try_warp_jump(state)
    elseif k == "c" then
        if state.phase == "DOCKED" then sim.undock(state)
        elseif state.phase == "PLAY" then sim.try_dock(state) end
    elseif k == "m" then
        if state.map_open then
            state.map_tab = (state.map_tab == "GALAXY") and "SYSTEM" or "GALAXY"
        else
            state.mouse_flight = not state.mouse_flight
        end
    elseif k == "t" then state.show_perf = not state.show_perf
    elseif k == "n" then state.muted = not state.muted
    elseif k == "f" then
        if ui and ui.set_game_mode and elite_app.win then
            ui.set_game_mode(not (elite_app.win.fullscreen == true), elite_app.win)
        elseif elite_app.win and elite_app.win.toggle_fullscreen then
            elite_app.win:toggle_fullscreen()
        end
    end
end

local function update_mouse_flight(cx, cy, cw, ch)
    if not state.mouse_flight or state.phase ~= "PLAY" or state.map_open or state.help_open or not (input and input.pointer_pos) then
        state.mouse_yaw = 0
        state.mouse_pitch = 0
        state.mouse_nx = 0
        state.mouse_ny = 0
        return
    end
    local dash_h = math.max(54, math.min(76, math.floor(ch * 0.23)))
    local view_h = math.max(40, ch - dash_h)
    local px, py = input.pointer_pos()
    if px < cx or px > cx + cw or py < cy or py > cy + view_h then
        state.mouse_yaw = 0
        state.mouse_pitch = 0
        return
    end
    local nx = ((px - cx) - cw * 0.5) / (cw * 0.5)
    local ny = ((py - cy) - view_h * 0.5) / (view_h * 0.5)
    state.mouse_nx = math.max(-1, math.min(1, nx))
    state.mouse_ny = math.max(-1, math.min(1, ny))

    local st = state.settings or {}
    local dead = st.deadzone or 0.08
    local sens = st.mouse_sens or 1.0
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

local function poll_gamepad()
    if not input or not input.button_down then return end
    if input.button_pressed and input.button_pressed("START") then
        state.help_open = not state.help_open
        sfx.play_sfx(state, "ui_click")
    end
    if state.phase ~= "PLAY" then
        if input.button_pressed and input.button_pressed("A") then
            if state.phase == "DOCKED" then sim.undock(state)
            else start_or_continue(false) end
        end
        return
    end
    if input.button_down("UP") then state.k_pu = cfg.KEY_HOLD end
    if input.button_down("DOWN") then state.k_pd = cfg.KEY_HOLD end
    if input.button_down("LEFT") then state.k_yl = cfg.KEY_HOLD end
    if input.button_down("RIGHT") then state.k_yr = cfg.KEY_HOLD end
    if input.button_down("L1") then state.k_rl = cfg.KEY_HOLD end
    if input.button_down("R1") then state.k_rr = cfg.KEY_HOLD end
    if input.button_down("X") then state.k_tu = cfg.KEY_HOLD end
    if input.button_down("Y") then state.k_td = cfg.KEY_HOLD end
    if input.button_down("A") then state.k_fire = cfg.KEY_HOLD end
    if input.button_pressed and input.button_pressed("B") then sim.toggle_supercruise(state) end
    if input.button_pressed and input.button_pressed("SELECT") then sim.cycle_nav(state, 1) end
end

-- =============================================================================
-- Desktop Window & Standalone Entry
-- =============================================================================
if _G.desktop and _G.desktop.running and ui and ui.create_window then
    local win = ui.create_window({
        title = "Astra",
        x = 80, y = 32, w = 560, h = 360,
        min_w = 340, min_h = 240,
        resizable = true,
        game_mode = true,
    })
    elite_app.win = win

    local function on_draw(_w, cx, cy, cw, ch)
        renderer.draw_frame(state, cx, cy, cw, ch)
    end
    win.on_draw = on_draw

    local f60, fbg = 0, 0
    win.on_background_tick = function(w)
        w.on_draw = (f60 ~= fbg) and nil or on_draw
        fbg = f60
    end

    win.on_60hz_frame = function(w)
        f60 = f60 + 1
        local cx, cy, cw, ch = w:client_rect()
        poll_gamepad()
        update_mouse_flight(cx, cy, cw, ch)
        sim.step_sim(state, 1.0 / 60.0)
        if vdp.set_clip then vdp.set_clip(cx, cy, cw, ch, 2) end
        renderer.draw_frame(state, cx, cy, cw, ch)
        if vdp.clear_clip then vdp.clear_clip(2) end
    end

    win.on_scroll = function(_w, _wx, wy)
        if wy and wy ~= 0 then
            sim.adjust_throttle(state, (wy > 0 and 1 or -1) * 0.07)
        end
    end

    win.on_right_click = function(_w, _lx, _ly)
        if state.help_open then
            state.help_open = false
        elseif state.phase == "PLAY" and not state.map_open then
            sim.cycle_nav(state, 1)
        end
    end

    win.on_click = function(w, lx, ly)
        if state.help_open then
            local _, _, cw, ch = w:client_rect()
            local dash_h = math.max(54, math.min(76, math.floor(ch * 0.23)))
            local view_h = ch - dash_h
            local mw = math.min(cw - 24, 420)
            local mh = math.min(view_h - 14, 232)
            local ox = math.floor((cw - mw) * 0.5)
            local oy = math.floor((view_h - mh) * 0.5)
            if lx < ox or lx > ox + mw or ly < oy or ly > oy + mh then
                state.help_open = false
                return
            end
            local rx = ox + math.floor(mw * 0.52)
            if lx >= rx then
                for idx = 1, 5 do
                    local ry = oy + 28 + (idx - 1) * 24
                    if ly >= ry and ly <= ry + 20 then
                        toggle_setting(idx)
                        return
                    end
                end
            end
            return
        end
        if state.phase == "PLAY" and not state.map_open and state.drawer_left then
            local _, _, cw, ch = w:client_rect()
            local dash_h = math.max(64, math.min(84, math.floor(ch * 0.25)))
            local view_h = ch - dash_h
            local dw = math.min(192, math.floor(cw * 0.34))
            local dh = math.min(view_h - 46, 196)
            if lx >= 10 and lx <= 10 + dw and ly >= 38 and ly <= 38 + dh then
                local idx = math.floor((ly - 58) / 14) + 1
                if state.nav_list and idx >= 1 and idx <= #state.nav_list then
                    state.nav_idx = idx
                    state.msg = "NAV LOCK: " .. state.nav_list[idx].name:upper()
                    state.msg_t = 1.6
                    sfx.play_sfx(state, "nav_lock")
                end
                return
            end
        end
        if state.phase == "DOCKED" then
            sim.undock(state)
        elseif state.phase ~= "PLAY" then
            start_or_continue(false)
        elseif state.map_open and state.galaxy then
            local _, _, cw, ch = w:client_rect()
            local dash_h = math.max(54, math.min(76, math.floor(ch * 0.23)))
            local view_h = ch - dash_h
            local mw = math.min(cw - 24, 380)
            local mh = math.min(view_h - 16, 220)
            local ox = math.floor((cw - mw) * 0.5)
            local oy = math.floor((view_h - mh) * 0.5)
            -- Click top bar of map to switch between GALAXY and SYSTEM ORRERY tabs
            if ly >= oy and ly <= oy + 20 then
                state.map_tab = (state.map_tab == "GALAXY") and "SYSTEM" or "GALAXY"
                return
            end
            if state.map_tab == "GALAXY" then
                local map_x0, map_y0 = ox + 10, oy + 20
                local map_w, map_h = mw - 20, mh - 64
                local best_id, best_d2 = state.target_sys_id, 144
                for _, s in ipairs(state.galaxy) do
                    local sx = map_x0 + math.floor((s.gx / 100) * map_w)
                    local sy = map_y0 + math.floor((s.gy / 100) * map_h)
                    local d2 = (lx - sx) * (lx - sx) + (ly - sy) * (ly - sy)
                    if d2 < best_d2 then best_d2 = d2; best_id = s.id end
                end
                state.target_sys_id = best_id
            else
                -- Click in System Orrery cycles Nav Target
                sim.cycle_nav(state, 1)
            end
        else
            sim.fire_lasers(state)
        end
    end

    win.on_key = function(_w, key, is_special)
        handle_key(key, is_special)
    end

    win.on_close = function()
        if vdp.clear_plane1 then pcall(vdp.clear_plane1, cfg.COL_BLACK) end
        if ui and ui.set_game_mode and ui.is_game_mode and ui.is_game_mode() then
            ui.set_game_mode(false)
        end
    end

    return elite_app
end

local function run_standalone()
    local prev_render = _G.sc32_render
    local had_term = _G.term and _G.term.is_visible and _G.term.is_visible()
    if _G.term and _G.term.set_visible then _G.term.set_visible(false) end

    local running = true
    _G.sc32_render = function()
        if not running then return end
        if input and input.button_pressed and input.button_pressed("B") and state.phase ~= "PLAY" then
            running = false; return
        end
        poll_gamepad()
        if input and input.pointer_wheel then
            local _, wy = input.pointer_wheel()
            if wy and wy ~= 0 then sim.adjust_throttle(state, (wy > 0 and 1 or -1) * 0.07) end
        end
        update_mouse_flight(0, 0, 720, 432)
        sim.step_sim(state, 1.0 / 60.0)
        renderer.draw_frame(state, 0, 0, 720, 432)
    end

    while running do
        if task and task.yield then task.yield() else break end
    end

    _G.sc32_render = prev_render
    if vdp.clear_plane1 then pcall(vdp.clear_plane1, cfg.COL_BLACK) end
    if vdp.clear_rect then vdp.clear_rect(0, 0, 720, 432, 2) end
    if had_term and _G.term and _G.term.set_visible then
        _G.term.set_visible(true)
        if _G.term.render then _G.term.render() end
    end
end

if task and task.spawn then
    task.spawn(run_standalone, "elite32_standalone")
else
    run_standalone()
end
