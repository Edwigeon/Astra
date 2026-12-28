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

local pal      = load_mod("data/palette.dat")
local sim      = load_mod("sim/init")
local renderer = load_mod("render/renderer")
local state_m  = load_mod("core/state")
local input_m  = load_mod("ui/input")
local menu_m   = load_mod("ui/menu")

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
        state._frame_tick = (state._frame_tick or 0) + 1
        if not state.user_windowed and ui.set_game_mode and ui.is_game_mode then
            if not ui.is_game_mode() then
                if state._was_game_mode and (state._frame_tick - (state._esc_frame or -999)) > 4 then
                    if state.map_open then
                        state.map_open = false
                    elseif state.phase == "PLAY" then
                        if state.help_open then
                            if state.menu_sub then state.menu_sub, state.menu_cursor = nil, 1
                            else state.help_open = false end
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
        input_m.poll_gamepad(state)
        input_m.update_mouse_flight(state, cx, cy, cw, ch)
        sim.step_sim(state, 1.0 / 60.0)
        if vdp.set_clip then vdp.set_clip(cx, cy, cw, ch, 2) end
        renderer.draw_frame(state, cx, cy, cw, ch)
        if vdp.clear_clip then vdp.clear_clip(2) end
    end

    win.on_scroll = function(_w, _wx, wy)
        if wy and wy ~= 0 then
            if not menu_m.handle_scroll(state, wy) then
                sim.adjust_throttle(state, (wy > 0 and 1 or -1) * 0.07)
            end
        end
    end

    win.on_right_click = function(_w, _lx, _ly)
        if state.help_open then
            state.help_open = false
            state.menu_sub = nil
        elseif state.phase == "PLAY" and not state.map_open then
            sim.lock_reticle_target(state)
        end
    end

    win.on_click = function(w, lx, ly)
        local _, _, cw, ch = w:client_rect()
        input_m.handle_click(state, cw, ch, lx, ly, on_quit)
    end

    win.on_key = function(_w, key, is_special)
        input_m.handle_key(state, elite_app.win, key, is_special, on_quit)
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
        if input and input.button_pressed and input.button_pressed("B") and state.phase ~= "PLAY" then
            running = false; return
        end
        input_m.poll_gamepad(state)
        if input and input.pointer_wheel then
            local _, wy = input.pointer_wheel()
            if wy and wy ~= 0 then sim.adjust_throttle(state, (wy > 0 and 1 or -1) * 0.07) end
        end
        input_m.update_mouse_flight(state, 0, 0, 720, 432)
        sim.step_sim(state, 1.0 / 60.0)
        renderer.draw_frame(state, 0, 0, 720, 432)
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

if task and task.spawn then
    task.spawn(run_standalone, "elite32_standalone")
else
    run_standalone()
end
