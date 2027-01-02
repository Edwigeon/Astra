-- =============================================================================
-- Astra Main Entrypoint
-- Path: user://astra/main.lua
-- =============================================================================
local MOD_CACHE = {}
local BASE_DIR = nil
if _G.debug and _G.debug.getinfo then
    local src = _G.debug.getinfo(1, "S").source
    if type(src) == "string" then
        local clean = src:gsub("^@", "")
        local dir = clean:match("^([a-zA-Z0-9_%-]+://.*/)[^/]+$")
        if dir then BASE_DIR = dir end
    end
end
if not BASE_DIR and _G.app and _G.app.current_sapp and _G.app.current_sapp() then
    BASE_DIR = "cart://"
end
_G._astra_base_dir = BASE_DIR or "user://astra/"

local function load_mod(name)
    if MOD_CACHE[name] ~= nil then return MOD_CACHE[name] end
    local rel = name:match("%.[^/]+$") and name or (name .. ".lua")
    local fs = _G.fs
    local p = _G._astra_base_dir .. rel
    if not (fs and fs.exists and fs.exists(p)) then
        p = "user://astra/" .. rel
    end
    if fs and fs.exists and fs.read and fs.exists(p) then
        local src = fs.read(p)
        if src then
            local fn, err = load(src, p)
            if fn then
                local res = fn()
                MOD_CACHE[name] = res
                return res
            else
                error(err)
            end
        end
    end
    if io and io.open then
        local f = io.open(rel, "r")
        if f then
            local src = f:read("*a"); f:close()
            local fn, err = load(src, rel)
            if fn then
                local res = fn()
                MOD_CACHE[name] = res
                return res
            else
                error(err)
            end
        end
    end
    local mod_name = name:gsub("%.[^/]+$", ""):gsub("/", ".")
    local res = require(mod_name)
    MOD_CACHE[name] = res
    return res
end
_G._astra_load_mod = load_mod

local pal     = load_mod("data/palette.dat")
local state_m = load_mod("core/state")
local menu_m  = load_mod("ui/menu")

local sim, renderer, input_m, dev_tools = nil, nil, nil, nil

local function ensure_game_loaded()
    if not sim then sim = load_mod("sim/init") end
    if not renderer then renderer = load_mod("render/renderer") end
    if not input_m then input_m = load_mod("ui/input") end
end

_G._astra_start_dev_tools = function(st)
    if not dev_tools then dev_tools = load_mod("dev/tools") end
    dev_tools.enter(st)
end

_G._astra_start_game = function(st, mode)
    ensure_game_loaded()
    if mode == "continue" then
        sim.continue_game(st)
    else
        sim.reset_game(st)
    end
end

_G._astra_unload_world = function(st)
    st.star = nil
    st.planets = {}
    st.stations = {}
    st.asteroids = {}
    st.belt_rocks = {}
    st.enemies = {}
    st.bolts = {}
    st.shards = {}
    st.nav_list = {}
    st.dist_circles = {}
    st.obj_sort = {}
    st.far_beacons = {}
    st.stars = {}
    st.sky_stars = {}
    st.near_planet = nil
    st.near_station = nil
    st.docked_station = nil
    st.autodock = nil
    st.orbit_assist = nil
    st.cruise_assist = false
    if MOD_CACHE["render/planets3d"] and MOD_CACHE["render/planets3d"].free_textures then
        MOD_CACHE["render/planets3d"].free_textures()
    end
end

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

local state = state_m.new()

local function poll_title_gamepad(st)
    if not input or not input.button_pressed then return end
    local cfg = st.settings or {}
    local mode = cfg.control_mode or (cfg.gamepad and "GAMEPAD" or "MOUSE")
    if mode ~= "GAMEPAD" then return end
    if input.button_pressed("UP") then
        menu_m.handle_key(st, "up", true, nil)
    elseif input.button_pressed("DOWN") then
        menu_m.handle_key(st, "down", true, nil)
    elseif input.button_pressed("A") then
        menu_m.handle_key(st, "enter", true, nil)
    elseif input.button_pressed("B") then
        menu_m.handle_key(st, "escape", true, nil)
    end
end

-- =============================================================================
-- Desktop Window & Standalone Entry
-- =============================================================================
if _G.desktop and _G.desktop.running and ui and ui.create_window then
    local win = ui.create_window({
        title = "Astra",
        x = 0, y = 0, w = 720, h = 432,
        min_w = 340, min_h = 240,
        resizable = true,
        frameless = true,
        game_mode = true,
    })
    elite_app.win = win
    if ui.set_game_mode then ui.set_game_mode(true, win) end

    local function on_quit()
        if win and win.close then pcall(win.close, win) end
    end

    local function draw_scene(cx, cy, cw, ch)
        if state.phase == "DEV_TOOLS" and dev_tools then
            dev_tools.draw(state, cx, cy, cw, ch)
        elseif state.phase == "TITLE" or not renderer then
            menu_m.draw_title_scene(state, cx, cy, cw, ch)
        else
            renderer.draw_frame(state, cx, cy, cw, ch)
        end
    end

    local function on_draw(_w, cx, cy, cw, ch)
        draw_scene(cx, cy, cw, ch)
    end
    win.on_draw = on_draw

    local f60, fbg = 0, 0
    win.on_background_tick = function(w)
        w.on_draw = (f60 ~= fbg) and nil or on_draw
        fbg = f60
    end

    win.on_60hz_frame = function(w)
        f60 = f60 + 1
        if f60 > 2 and w.on_draw then w.on_draw = nil end
        state._frame_tick = (state._frame_tick or 0) + 1
        if not state.user_windowed and ui.set_game_mode and ui.is_game_mode then
            if not ui.is_game_mode() then
                if state._was_game_mode and (state._frame_tick - (state._esc_frame or -999)) > 4 then
                    if state.phase == "DEV_TOOLS" and dev_tools then
                        dev_tools.exit(state)
                    elseif state.map_open then
                        state.map_open = false
                    elseif state.phase == "TITLE" then
                        if state.rebinding_action then
                            state.rebinding_action = nil
                        elseif state.menu_sub then
                            state.menu_sub, state.menu_cursor, state.ctrl_notice = nil, 1, nil
                        end
                    elseif state.phase == "PLAY" then
                        if state.help_open then
                            if state.rebinding_action then
                                state.rebinding_action = nil
                            elseif state.menu_sub then
                                state.menu_sub, state.menu_cursor, state.ctrl_notice = nil, 1, nil
                            else
                                state.help_open = false
                            end
                        else
                            state.help_open, state.menu_sub, state.menu_cursor = true, nil, 1
                        end
                    end
                end
                ui.set_game_mode(true, w)
            end
            state._was_game_mode = true
        end
        local cx, cy, cw, ch = w:client_rect()
        if state.phase == "DEV_TOOLS" and dev_tools then
            dev_tools.step(state, 1.0 / 60.0)
        elseif state.phase == "TITLE" or not sim then
            state.time = (state.time or 0) + (1.0 / 60.0)
            poll_title_gamepad(state)
        else
            input_m.poll_gamepad(state)
            input_m.update_mouse_flight(state, cx, cy, cw, ch)
            sim.step_sim(state, 1.0 / 60.0)
        end
        if vdp.set_clip then vdp.set_clip(cx, cy, cw, ch, 2) end
        draw_scene(cx, cy, cw, ch)
        if vdp.clear_clip then vdp.clear_clip(2) end
    end

    win.on_scroll = function(_w, _wx, wy)
        if wy and wy ~= 0 then
            if state.phase == "DEV_TOOLS" and dev_tools then
                dev_tools.handle_scroll(state, wy)
            elseif not menu_m.handle_scroll(state, wy) and sim and state.phase ~= "TITLE" then
                sim.adjust_throttle(state, (wy > 0 and 1 or -1) * 0.07)
            end
        end
    end

    win.on_right_click = function(_w, _lx, _ly)
        if state.phase == "TITLE" or state.phase == "DEV_TOOLS" then return end
        if state.help_open then
            state.help_open = false
            state.menu_sub = nil
        elseif state.phase == "PLAY" and not state.map_open and sim then
            sim.lock_reticle_target(state)
        end
    end

    win.on_click = function(w, lx, ly)
        local _, _, cw, ch = w:client_rect()
        if state.phase == "DEV_TOOLS" and dev_tools then
            dev_tools.handle_click(state, cw, ch, lx, ly)
        elseif state.phase == "TITLE" or not input_m then
            menu_m.handle_click(state, cw, ch, lx, ly, on_quit)
        else
            input_m.handle_click(state, cw, ch, lx, ly, on_quit)
        end
    end

    win.on_key = function(_w, key, is_special)
        if state.phase == "DEV_TOOLS" and dev_tools then
            local nk = type(key) == "string" and key:lower() or ""
            if is_special and nk == "f11" and ui and ui.set_game_mode and win then
                state.user_windowed = not state.user_windowed
                ui.set_game_mode(not state.user_windowed, win)
                return
            end
            dev_tools.handle_key(state, key, is_special)
        elseif state.phase == "TITLE" or not input_m then
            local nk = type(key) == "string" and key:lower() or ""
            if is_special and nk == "f11" and ui and ui.set_game_mode and win then
                state.user_windowed = not state.user_windowed
                ui.set_game_mode(not state.user_windowed, win)
                return
            end
            menu_m.handle_key(state, key, is_special, on_quit)
        else
            input_m.handle_key(state, elite_app.win, key, is_special, on_quit)
        end
    end

    win.on_close = function()
        if vdp.clear_plane1 then pcall(vdp.clear_plane1, pal.COL_BLACK) end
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
        if input and input.button_pressed and input.button_pressed("B") and state.phase ~= "PLAY" and not state.menu_sub then
            running = false; return
        end
        if state.phase == "DEV_TOOLS" and dev_tools then
            dev_tools.step(state, 1.0 / 60.0)
            dev_tools.draw(state, 0, 0, 720, 432)
        elseif state.phase == "TITLE" or not sim then
            state.time = (state.time or 0) + (1.0 / 60.0)
            poll_title_gamepad(state)
            menu_m.draw_title_scene(state, 0, 0, 720, 432)
        else
            input_m.poll_gamepad(state)
            if input and input.pointer_wheel then
                local _, wy = input.pointer_wheel()
                if wy and wy ~= 0 then sim.adjust_throttle(state, (wy > 0 and 1 or -1) * 0.07) end
            end
            input_m.update_mouse_flight(state, 0, 0, 720, 432)
            sim.step_sim(state, 1.0 / 60.0)
            renderer.draw_frame(state, 0, 0, 720, 432)
        end
    end

    while running do
        if task and task.yield then task.yield() else break end
    end

    _G.sc32_render = prev_render
    if vdp.clear_plane1 then pcall(vdp.clear_plane1, pal.COL_BLACK) end
    if vdp.clear_rect then vdp.clear_rect(0, 0, 720, 432, 2) end
    if had_term and _G.term and _G.term.set_visible then
        _G.term.set_visible(true)
        if _G.term.render then _G.term.render() end
    end
end

local function step_and_draw_frame()
    if state.phase == "DEV_TOOLS" and dev_tools then
        dev_tools.step(state, 1.0 / 60.0)
        dev_tools.draw(state, 0, 0, 720, 432)
    elseif state.phase == "TITLE" or not sim then
        state.time = (state.time or 0) + (1.0 / 60.0)
        poll_title_gamepad(state)
        menu_m.draw_title_scene(state, 0, 0, 720, 432)
    else
        input_m.poll_gamepad(state)
        if input and input.pointer_wheel then
            local _, wy = input.pointer_wheel()
            if wy and wy ~= 0 then sim.adjust_throttle(state, (wy > 0 and 1 or -1) * 0.07) end
        end
        input_m.update_mouse_flight(state, 0, 0, 720, 432)
        sim.step_sim(state, 1.0 / 60.0)
        renderer.draw_frame(state, 0, 0, 720, 432)
    end
end

_G.at32_tick = function()
    -- Process stays alive; frame simulation and rendering run in at32_render.
end

_G.at32_render = function()
    step_and_draw_frame()
end

if _G.task and _G.task.spawn and _G.sc32_render ~= nil then
    task.spawn(run_standalone, "elite32_standalone")
end
