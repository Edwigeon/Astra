-- =============================================================================
-- Astra Main Menu, Pause Menu, Settings & Controls UI (Mouse + Gamepad Modes)
-- =============================================================================
local load_mod = _G._astra_load_mod or require
local pal      = load_mod("data/palette.dat")
local ctrl     = load_mod("data/controls.dat")
local save     = load_mod("core/save")
local sfx      = load_mod("assets/audio")

local M = {}

local floor, min, max = math.floor, math.min, math.max
local CTRL_VIS = 7

local function get_control_mode(state)
    local st = state.settings or {}
    if st.control_mode == "MOUSE" or st.control_mode == "GAMEPAD" then
        return st.control_mode
    end
    return st.gamepad and "GAMEPAD" or "MOUSE"
end

local function set_control_mode(state, mode)
    state.settings = state.settings or {}
    state.settings.control_mode = mode
    state.settings.gamepad = (mode == "GAMEPAD")
    state.mouse_flight = (mode == "MOUSE")
    state.rebinding_action = nil
    state.ctrl_scroll = 0
    state.menu_cursor = 1
    sfx.play_sfx(state, "ui_click")
    save.save_game(state)
end

local function normalize_bind_key(key, is_special)
    local k = type(key) == "string" and key:lower() or ""
    if k == "" then return nil end
    if k == " " then return "space" end
    if k == "return" then return "enter" end
    if k == "escape" or k == "esc" or (is_special and k == "f11") then return nil end
    return k
end

local function fmt_key(k)
    if not k or k == "" then return "---" end
    if k == " " then return "SPACE" end
    return k:upper()
end

local function get_main_items(state)
    local items = {}
    if state.has_save then items[#items + 1] = { id = "continue", label = "CONTINUE COMMANDER" } end
    items[#items + 1] = { id = "new",       label = "NEW COMMANDER" }
    items[#items + 1] = { id = "settings",  label = "OPTIONS / SETTINGS" }
    items[#items + 1] = { id = "controls",  label = "CONTROLS" }
    items[#items + 1] = { id = "dev_tools", label = "DEV TOOLS" }
    items[#items + 1] = { id = "quit",      label = "QUIT" }
    return items
end

local function get_pause_items()
    return {
        { id = "resume",   label = "RESUME FLIGHT" },
        { id = "settings", label = "OPTIONS / SETTINGS" },
        { id = "controls", label = "CONTROLS" },
        { id = "save",     label = "SAVE COMMANDER LOG" },
        { id = "main",     label = "MAIN MENU" },
    }
end

local function get_settings_rows(state)
    local st = state.settings or {}
    local mode = get_control_mode(state)
    return {
        { id = "mode",   label = string.format("CONTROL MODE      : %s", mode == "GAMEPAD" and "GAMEPAD" or "MOUSE (KB+M)") },
        { id = "sens",   label = string.format("MOUSE SENSITIVITY : %.1fX", st.mouse_sens or 1.0) },
        { id = "deadz",  label = string.format("MOUSE DEADZONE    : %.2f", st.deadzone or 0.08) },
        { id = "invrt",  label = string.format("INVERT PITCH      : %s", st.invert_pitch and "ON" or "OFF") },
        { id = "orbits", label = string.format("ORBITAL LINES     : %s", state.orbital_lines and "ON" or "OFF") },
        { id = "audio",  label = string.format("AUDIO             : %s", state.muted and "MUTED" or "ON") },
        { id = "perf",   label = string.format("PERF TELEMETRY    : %s", state.show_perf and "ON" or "OFF") },
        { id = "back",   label = "BACK" },
    }
end

function M.toggle_setting(state, id)
    state.settings = state.settings or {}
    local st = state.settings
    if id == "mode" then
        local cur = get_control_mode(state)
        set_control_mode(state, (cur == "MOUSE") and "GAMEPAD" or "MOUSE")
        return
    elseif id == "sens" or id == 1 then
        local vals = { 0.6, 1.0, 1.4, 1.8 }
        local cur, nxt = st.mouse_sens or 1.0, vals[1]
        for i = 1, #vals do if math.abs(cur - vals[i]) < 0.05 then nxt = vals[(i % #vals) + 1]; break end end
        st.mouse_sens = nxt
    elseif id == "deadz" or id == 3 then
        local vals = { 0.04, 0.08, 0.14 }
        local cur, nxt = st.deadzone or 0.08, vals[1]
        for i = 1, #vals do if math.abs(cur - vals[i]) < 0.01 then nxt = vals[(i % #vals) + 1]; break end end
        st.deadzone = nxt
    elseif id == "invrt" or id == 2 then st.invert_pitch = not st.invert_pitch
    elseif id == "orbits" then state.orbital_lines = not state.orbital_lines
    elseif id == "audio" or id == 4 then state.muted = not state.muted
    elseif id == "perf" or id == 5 then state.show_perf = not state.show_perf end
    sfx.play_sfx(state, "ui_click")
    save.save_game(state)
end

local function get_box(cx, cy, cw, ch, is_title)
    local h_avail = is_title and ch or (ch - max(64, min(84, floor(ch * 0.25))))
    local mw = min(cw - 24, 410)
    local mh = min(h_avail - 16, is_title and 260 or 236)
    return cx + floor((cw - mw) * 0.5), cy + floor((h_avail - mh) * 0.5), mw, mh
end

local TITLE_STARS = nil
local function ensure_title_stars()
    if TITLE_STARS then return TITLE_STARS end
    TITLE_STARS = {}
    local cols = { pal.COL_SLATE_2, pal.COL_SLATE_3, pal.COL_SILVER, pal.COL_CYAN, pal.COL_GOLD }
    local s = 1337
    for i = 1, 64 do
        s = (s * 1103515245 + 12345) % 2147483648
        local x = s % 720
        s = (s * 1103515245 + 12345) % 2147483648
        local y = s % 432
        local layer = (i % 3) + 1
        TITLE_STARS[i] = {
            x = x, y = y,
            spd = 24.0 + layer * 28.0,
            sz = (layer == 3) and 2 or 1,
            col = cols[(i % #cols) + 1],
        }
    end
    return TITLE_STARS
end

function M.draw_title_scene(state, cx, cy, cw, ch)
    if cw < 32 or ch < 32 then return end
    local vdp = _G.vdp
    vdp.clear_rect(cx, cy, cw, ch, 2)
    local p1_x0, p1_y0 = max(0, floor(cx / 3)), max(0, floor(cy / 3))
    local p1_x1, p1_y1 = min(239, math.ceil((cx + cw) / 3) - 1), min(143, math.ceil((cy + ch) / 3) - 1)
    vdp.fill_rect(p1_x0, p1_y0, max(1, p1_x1 - p1_x0 + 1), max(1, p1_y1 - p1_y0 + 1), pal.COL_BLACK, 1)

    local t = (state.time or 0)
    local stars = ensure_title_stars()
    local fill = vdp.fill_rect
    for i = 1, #stars do
        local st = stars[i]
        local sx = cx + floor((st.x - t * st.spd) % cw)
        local sy = cy + (st.y % ch)
        fill(sx, sy, st.sz, 1, st.col, 2)
    end

    M.draw(state, cx, cy, cw, ch)
end

function M.draw(state, cx, cy, cw, ch)
    local vdp = _G.vdp
    local fill, draw_rect, draw_text = vdp.fill_rect, vdp.draw_rect, vdp.draw_text
    local is_title = (state.phase == "TITLE")
    local ox, oy, mw, mh = get_box(cx, cy, cw, ch, is_title)

    if is_title then
        if vdp.fill_rect_dither then vdp.fill_rect_dither(cx, cy, cw, ch, pal.COL_BLACK, 11, 2)
        else fill(cx, cy, cw, ch, pal.COL_BLACK, 2) end
    end
    if vdp.fill_rect_dither then vdp.fill_rect_dither(ox, oy, mw, mh, pal.COL_BLACK, 14, 2)
    else fill(ox, oy, mw, mh, pal.COL_BLACK, 2) end
    draw_rect(ox, oy, mw, mh, pal.COL_CYAN, 2)

    local sub, cur = state.menu_sub, state.menu_cursor or 1

    if sub == "SETTINGS" then
        draw_text("ASTRA // OPTIONS & SETTINGS", ox + 14, oy + 10, 1, pal.COL_CYAN, 2)
        draw_text("[ESC] BACK", ox + mw - 92, oy + 10, 1, pal.COL_GOLD, 2)
        local rows = get_settings_rows(state)
        for i = 1, #rows do
            local ry = oy + 28 + (i - 1) * 22
            local sel = (i == cur)
            fill(ox + 16, ry, mw - 32, 18, sel and pal.COL_AZURE_1 or pal.COL_SLATE_1, 2)
            draw_rect(ox + 16, ry, mw - 32, 18, sel and pal.COL_CYAN or pal.COL_SLATE_2, 2)
            draw_text(rows[i].label, ox + 24, ry + 5, 1, sel and pal.COL_WHITE or pal.COL_SILVER, 2)
        end
        draw_text("[ENTER/CLICK] TOGGLE  AUTO-SAVED", ox + 14, oy + mh - 14, 1, pal.COL_SLATE_3, 2)
        return
    end

    if sub == "CONTROLS" then
        local mode = get_control_mode(state)
        local is_gp = (mode == "GAMEPAD")
        draw_text("ASTRA // CONTROLS", ox + 14, oy + 10, 1, pal.COL_CYAN, 2)
        draw_text(is_gp and "[ESC] BACK" or "[R]RESET [ESC]BACK", ox + mw - (is_gp and 92 or 156), oy + 10, 1, pal.COL_GOLD, 2)

        -- Mode switcher bar
        local bar_y = oy + 25
        fill(ox + 14, bar_y, mw - 28, 16, pal.COL_SLATE_1, 2)
        draw_rect(ox + 14, bar_y, mw - 28, 16, pal.COL_AZURE_2, 2)
        draw_text(is_gp and "MODE: GAMEPAD" or "MODE: MOUSE (KB+M)", ox + 22, bar_y + 4, 1, pal.COL_GOLD, 2)
        draw_text("[M] SWITCH MODE", ox + mw - 142, bar_y + 4, 1, pal.COL_CYAN, 2)

        if is_gp then
            local gp_rows = ctrl.GAMEPAD_LAYOUT
            for i = 1, #gp_rows do
                local ry = oy + 46 + (i - 1) * 18
                local sel = (i == cur)
                fill(ox + 14, ry, mw - 28, 15, sel and pal.COL_AZURE_1 or pal.COL_SLATE_1, 2)
                draw_rect(ox + 14, ry, mw - 28, 15, sel and pal.COL_CYAN or pal.COL_SLATE_2, 2)
                draw_text(gp_rows[i].label, ox + 22, ry + 4, 1, sel and pal.COL_WHITE or pal.COL_SILVER, 2)
                local btxt = "[" .. gp_rows[i].btn .. "]"
                draw_text(btxt, ox + mw - 22 - (#btxt * 8), ry + 4, 1, pal.COL_CYAN, 2)
            end
            local back_y, back_sel = oy + 46 + #gp_rows * 18 + 3, (cur == #gp_rows + 1)
            fill(ox + 14, back_y, mw - 28, 17, back_sel and pal.COL_AZURE_1 or pal.COL_SLATE_1, 2)
            draw_rect(ox + 14, back_y, mw - 28, 17, back_sel and pal.COL_CYAN or pal.COL_SLATE_2, 2)
            draw_text("BACK", ox + floor(mw * 0.5) - 16, back_y + 5, 1, back_sel and pal.COL_WHITE or pal.COL_SILVER, 2)
            draw_text("GAMEPAD MODE: MOUSE FLIGHT DISABLED", ox + 14, oy + mh - 13, 1, pal.COL_SLATE_3, 2)
            return
        end

        local binds = (state.settings and state.settings.binds) or ctrl.DEFAULT_BINDS
        local acts = ctrl.BIND_ACTIONS
        local n_acts = #acts
        local scroll = max(0, min(n_acts - CTRL_VIS, state.ctrl_scroll or 0))
        state.ctrl_scroll = scroll

        for vi = 1, CTRL_VIS do
            local idx = scroll + vi
            local act = acts[idx]
            if not act then break end
            local ry = oy + 46 + (vi - 1) * 20
            local sel = (idx == cur)
            local reb = (state.rebinding_action == act.id)
            fill(ox + 14, ry, mw - 28, 17, reb and pal.COL_CRIMSON_2 or (sel and pal.COL_AZURE_1 or pal.COL_SLATE_1), 2)
            draw_rect(ox + 14, ry, mw - 28, 17, reb and pal.COL_GOLD or (sel and pal.COL_CYAN or pal.COL_SLATE_2), 2)
            draw_text(act.label, ox + 22, ry + 5, 1, sel and pal.COL_WHITE or pal.COL_SILVER, 2)
            local ktxt = reb and "PRESS KEY..." or ("[" .. fmt_key(binds[act.id]) .. "]")
            draw_text(ktxt, ox + mw - 22 - (#ktxt * 8), ry + 5, 1, reb and pal.COL_GOLD or pal.COL_CYAN, 2)
        end

        local back_y, back_sel = oy + 46 + CTRL_VIS * 20 + 4, (cur == n_acts + 1)
        fill(ox + 14, back_y, mw - 28, 17, back_sel and pal.COL_AZURE_1 or pal.COL_SLATE_1, 2)
        draw_rect(ox + 14, back_y, mw - 28, 17, back_sel and pal.COL_CYAN or pal.COL_SLATE_2, 2)
        draw_text("BACK", ox + floor(mw * 0.5) - 16, back_y + 5, 1, back_sel and pal.COL_WHITE or pal.COL_SILVER, 2)
        local foot = state.ctrl_notice or string.format("ROW %d/%d  [ENTER/CLK]REBIND (AUTO-SWAP)", min(cur, n_acts), n_acts)
        draw_text(foot:sub(1, 46), ox + 14, oy + mh - 13, 1, state.ctrl_notice and pal.COL_GOLD or pal.COL_SLATE_3, 2)
        return
    end

    if is_title then
        draw_text("A S T R A", ox + floor(mw * 0.5) - 72, oy + 14, 2, pal.COL_CYAN, 2)
        draw_text("OPEN-WORLD 6-DOF SPACE SIMULATION", ox + floor(mw * 0.5) - 132, oy + 38, 1, pal.COL_SILVER, 2)
        local items = get_main_items(state)
        for i = 1, #items do
            local ry = oy + 64 + (i - 1) * 26
            local sel = (i == cur)
            fill(ox + 44, ry, mw - 88, 21, sel and pal.COL_AZURE_1 or pal.COL_SLATE_1, 2)
            draw_rect(ox + 44, ry, mw - 88, 21, sel and pal.COL_CYAN or pal.COL_SLATE_2, 2)
            draw_text(items[i].label, ox + floor(mw * 0.5) - (#items[i].label * 4), ry + 6, 1, sel and pal.COL_WHITE or pal.COL_SILVER, 2)
        end
        draw_text("[UP/DN] SELECT  [ENTER/CLICK] CONFIRM", ox + floor(mw * 0.5) - 148, oy + mh - 15, 1, pal.COL_GOLD, 2)
    else
        draw_text("ASTRA // FLIGHT PAUSED", ox + 14, oy + 10, 1, pal.COL_CYAN, 2)
        draw_text("[ESC] RESUME", ox + mw - 108, oy + 10, 1, pal.COL_GOLD, 2)
        local items = get_pause_items()
        for i = 1, #items do
            local ry = oy + 38 + (i - 1) * 30
            local sel = (i == cur)
            fill(ox + 40, ry, mw - 80, 24, sel and pal.COL_AZURE_1 or pal.COL_SLATE_1, 2)
            draw_rect(ox + 40, ry, mw - 80, 24, sel and pal.COL_CYAN or pal.COL_SLATE_2, 2)
            draw_text(items[i].label, ox + floor(mw * 0.5) - (#items[i].label * 4), ry + 8, 1, sel and pal.COL_WHITE or pal.COL_SILVER, 2)
        end
        draw_text("SHIP SYSTEMS STANDBY", ox + 14, oy + mh - 16, 1, pal.COL_SLATE_3, 2)
    end
end

local function activate_item(state, id, on_quit)
    if id == "continue" then
        if _G._astra_start_game then
            _G._astra_start_game(state, "continue")
        else
            load_mod("sim/init").continue_game(state)
        end
        state.menu_sub, state.menu_cursor = nil, 1
    elseif id == "new" then
        if _G._astra_start_game then
            _G._astra_start_game(state, "new")
        else
            load_mod("sim/init").reset_game(state)
        end
        state.has_save = save.exists(); state.menu_sub, state.menu_cursor = nil, 1
    elseif id == "resume" then
        state.help_open, state.menu_sub = false, nil
    elseif id == "settings" then
        state.menu_sub, state.menu_cursor = "SETTINGS", 1
    elseif id == "controls" then
        state.menu_sub, state.menu_cursor, state.ctrl_scroll, state.rebinding_action, state.ctrl_notice = "CONTROLS", 1, 0, nil, nil
    elseif id == "save" then
        if save.save_game(state) then
            state.has_save = true; state.msg, state.msg_t = "COMMANDER LOG SAVED", 1.6; sfx.play_sfx(state, "nav_lock")
        end
    elseif id == "main" then
        save.save_game(state); state.has_save = save.exists()
        if _G._astra_unload_world then _G._astra_unload_world(state) end
        state.help_open, state.map_open, state.menu_sub, state.menu_cursor, state.phase = false, false, nil, 1, "TITLE"
    elseif id == "dev_tools" then
        if _G._astra_start_dev_tools then _G._astra_start_dev_tools(state) end
    elseif id == "quit" and on_quit then on_quit() end
    sfx.play_sfx(state, "ui_click")
end

function M.handle_scroll(state, wy)
    if state.menu_sub ~= "CONTROLS" or get_control_mode(state) == "GAMEPAD" or not wy or wy == 0 then return false end
    state.ctrl_scroll = max(0, min(#ctrl.BIND_ACTIONS - CTRL_VIS, (state.ctrl_scroll or 0) + ((wy > 0) and -1 or 1)))
    return true
end

function M.handle_key(state, key, is_special, on_quit)
    local k = type(key) == "string" and key:lower() or ""
    local sub = state.menu_sub

    if sub == "CONTROLS" and state.rebinding_action then
        if k == "escape" or k == "esc" then
            state.rebinding_action = nil; sfx.play_sfx(state, "ui_click"); return true
        end
        local nk = normalize_bind_key(key, is_special)
        if nk then
            state.settings = state.settings or {}
            state.settings.binds = state.settings.binds or ctrl.clone_binds()
            local act_id = state.rebinding_action
            local prev_key = state.settings.binds[act_id]
            local conflict_id = ctrl.find_conflict(state.settings.binds, act_id, nk)
            if conflict_id then
                state.settings.binds[conflict_id] = prev_key
                state.ctrl_notice = string.format("SWAPPED [%s] WITH %s", nk:upper(), conflict_id:upper())
            else
                state.ctrl_notice = string.format("BOUND %s -> [%s]", act_id:upper(), nk:upper())
            end
            state.settings.binds[act_id] = nk
            state.rebinding_action = nil
            sfx.play_sfx(state, "nav_lock"); save.save_game(state)
        end
        return true
    end

    if k == "escape" or k == "esc" then
        if sub then state.menu_sub, state.menu_cursor, state.ctrl_notice = nil, 1, nil; sfx.play_sfx(state, "ui_click"); return true
        elseif state.phase == "PLAY" and state.help_open then state.help_open = false; sfx.play_sfx(state, "ui_click"); return true end
        return false
    end

    if sub == "CONTROLS" and not is_special and k == "m" then
        local cur_m = get_control_mode(state)
        set_control_mode(state, (cur_m == "MOUSE") and "GAMEPAD" or "MOUSE")
        state.ctrl_notice = nil
        return true
    end

    local is_gp = (sub == "CONTROLS" and get_control_mode(state) == "GAMEPAD")
    local max_rows = (sub == "SETTINGS" and #get_settings_rows(state))
        or (is_gp and (#ctrl.GAMEPAD_LAYOUT + 1))
        or (sub == "CONTROLS" and (#ctrl.BIND_ACTIONS + 1))
        or (state.phase == "TITLE" and #get_main_items(state))
        or #get_pause_items()

    if (is_special and k == "up") or (not is_special and k == "w") then
        local cur = (((state.menu_cursor or 1) - 2) % max_rows) + 1
        state.menu_cursor = cur
        if sub == "CONTROLS" and not is_gp and cur <= #ctrl.BIND_ACTIONS then
            if cur - 1 < (state.ctrl_scroll or 0) then state.ctrl_scroll = cur - 1
            elseif cur > (state.ctrl_scroll or 0) + CTRL_VIS then state.ctrl_scroll = cur - CTRL_VIS end
        end
        sfx.play_sfx(state, "ui_click"); return true
    elseif (is_special and k == "down") or (not is_special and k == "s") then
        local cur = ((state.menu_cursor or 1) % max_rows) + 1
        state.menu_cursor = cur
        if sub == "CONTROLS" and not is_gp and cur <= #ctrl.BIND_ACTIONS then
            if cur - 1 < (state.ctrl_scroll or 0) then state.ctrl_scroll = cur - 1
            elseif cur > (state.ctrl_scroll or 0) + CTRL_VIS then state.ctrl_scroll = cur - CTRL_VIS end
        end
        sfx.play_sfx(state, "ui_click"); return true
    elseif sub == "CONTROLS" and not is_gp and not is_special and k == "r" then
        state.settings = state.settings or {}; state.settings.binds = ctrl.clone_binds()
        state.ctrl_notice = "DEFAULTS RESTORED"
        save.save_game(state); sfx.play_sfx(state, "nav_lock"); return true
    elseif (is_special and (k == "enter" or k == "return" or k == "space")) or (not is_special and k == " ") then
        local cur = state.menu_cursor or 1
        if sub == "SETTINGS" then
            local row = get_settings_rows(state)[cur]
            if row then
                if row.id == "back" then state.menu_sub, state.menu_cursor = nil, 1; sfx.play_sfx(state, "ui_click")
                else M.toggle_setting(state, row.id) end
            end
        elseif sub == "CONTROLS" then
            if is_gp then
                if cur > #ctrl.GAMEPAD_LAYOUT then state.menu_sub, state.menu_cursor = nil, 1; sfx.play_sfx(state, "ui_click")
                else set_control_mode(state, "MOUSE") end
            else
                if cur > #ctrl.BIND_ACTIONS then state.menu_sub, state.menu_cursor, state.ctrl_notice = nil, 1, nil; sfx.play_sfx(state, "ui_click")
                else state.rebinding_action = ctrl.BIND_ACTIONS[cur].id; sfx.play_sfx(state, "ui_click") end
            end
        elseif state.phase == "TITLE" then
            local items = get_main_items(state); if items[cur] then activate_item(state, items[cur].id, on_quit) end
        else
            local items = get_pause_items(); if items[cur] then activate_item(state, items[cur].id, on_quit) end
        end
        return true
    end
    return false
end

function M.handle_click(state, cw, ch, lx, ly, on_quit)
    local is_title = (state.phase == "TITLE")
    local ox, oy, mw, mh = get_box(0, 0, cw, ch, is_title)
    if not is_title and (lx < ox or lx > ox + mw or ly < oy or ly > oy + mh) then
        state.help_open, state.menu_sub, state.rebinding_action, state.ctrl_notice = false, nil, nil, nil; return true
    end
    local sub = state.menu_sub
    if sub == "SETTINGS" then
        local rows = get_settings_rows(state)
        local idx = floor((ly - (oy + 28)) / 22) + 1
        if idx >= 1 and idx <= #rows then
            state.menu_cursor = idx
            if rows[idx].id == "back" then state.menu_sub, state.menu_cursor = nil, 1; sfx.play_sfx(state, "ui_click")
            else M.toggle_setting(state, rows[idx].id) end
        end
        return true
    elseif sub == "CONTROLS" then
        local bar_y = oy + 25
        if ly >= bar_y and ly <= bar_y + 16 then
            local cur_m = get_control_mode(state)
            set_control_mode(state, (cur_m == "MOUSE") and "GAMEPAD" or "MOUSE")
            state.ctrl_notice = nil
            return true
        end
        if get_control_mode(state) == "GAMEPAD" then
            local gp_rows = ctrl.GAMEPAD_LAYOUT
            local back_y = oy + 46 + #gp_rows * 18 + 3
            if ly >= back_y and ly <= back_y + 17 then
                state.menu_sub, state.menu_cursor = nil, 1; sfx.play_sfx(state, "ui_click"); return true
            end
            return true
        end
        local back_y = oy + 46 + CTRL_VIS * 20 + 4
        if ly >= back_y and ly <= back_y + 17 then
            state.menu_sub, state.menu_cursor, state.rebinding_action, state.ctrl_notice = nil, 1, nil, nil; sfx.play_sfx(state, "ui_click"); return true
        end
        local vi = floor((ly - (oy + 46)) / 20) + 1
        if vi >= 1 and vi <= CTRL_VIS then
            local idx = (state.ctrl_scroll or 0) + vi
            if idx >= 1 and idx <= #ctrl.BIND_ACTIONS then
                state.menu_cursor, state.rebinding_action = idx, ctrl.BIND_ACTIONS[idx].id; sfx.play_sfx(state, "ui_click")
            end
        end
        return true
    elseif is_title then
        local items = get_main_items(state)
        local idx = floor((ly - (oy + 64)) / 26) + 1
        if idx >= 1 and idx <= #items then state.menu_cursor = idx; activate_item(state, items[idx].id, on_quit) end
        return true
    else
        local items = get_pause_items()
        local idx = floor((ly - (oy + 38)) / 30) + 1
        if idx >= 1 and idx <= #items then state.menu_cursor = idx; activate_item(state, items[idx].id, on_quit) end
        return true
    end
end

return M
