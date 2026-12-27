-- =============================================================================
-- Astra 5-Tab Plane 2 Starport Terminal Shell & Input Router
-- =============================================================================
local load_mod = _G._astra_load_mod or require
local pal      = load_mod("data/palette.dat")
local ships    = load_mod("data/ships.dat")
local economy  = load_mod("core/economy")
local save     = load_mod("core/save")
local sfx      = load_mod("assets/audio")
local sim      = load_mod("sim/init")
local tabs_ui  = load_mod("ui/starport_tabs")

local M = {}

local floor, min, max = math.floor, math.min, math.max
local TABS = { "SERVICES", "MARKET", "MISSIONS", "OUTFIT", "SHIPYARD" }

local function get_layout(cx, cy, cw, ch)
    local dash_h = max(64, min(84, floor(ch * 0.25)))
    local view_h = ch - dash_h
    local bw, bh = min(cw - 20, 460), min(view_h - 12, 236)
    return cx + floor((cw - bw) * 0.5), cy + floor((view_h - bh) * 0.5), bw, bh
end

function M.draw(state, cx, cy, cw, ch)
    local vdp = _G.vdp
    local fill, draw_rect, draw_text = vdp.fill_rect, vdp.draw_rect, vdp.draw_text
    local ox, oy, bw, bh = get_layout(cx, cy, cw, ch)
    local tab, cur_row = state.dock_tab or 1, state.dock_cursor or 1
    local sys_info = state.galaxy and state.galaxy[state.sys_id]

    if vdp.fill_rect_dither then vdp.fill_rect_dither(ox, oy, bw, bh, pal.COL_BLACK, 14, 2)
    else fill(ox, oy, bw, bh, pal.COL_BLACK, 2) end
    draw_rect(ox, oy, bw, bh, pal.COL_GOLD, 2)

    local st_name = (state.docked_station and state.docked_station.name or "STATION"):sub(1, 20):upper()
    draw_text("STARPORT: " .. st_name, ox + 10, oy + 6, 1, pal.COL_GOLD, 2)
    draw_text(string.format("CR:%d  HOLD:%d/%dT", state.credits or 0, economy.cargo_used(state), economy.get_cargo_cap(state)), ox + bw - 166, oy + 6, 1, pal.COL_CYAN, 2)

    local tw = floor((bw - 16) / 5)
    for i = 1, 5 do
        local tx, ty, active = ox + 8 + (i - 1) * tw, oy + 18, (i == tab)
        fill(tx, ty, tw - 2, 14, active and pal.COL_AZURE_1 or pal.COL_SLATE_1, 2)
        draw_rect(tx, ty, tw - 2, 14, active and pal.COL_CYAN or pal.COL_SLATE_2, 2)
        draw_text(string.format("%d:%s", i, TABS[i]:sub(1, 6)), tx + 4, ty + 3, 1, active and pal.COL_WHITE or pal.COL_SILVER, 2)
    end

    tabs_ui.draw_tab(state, tab, cur_row, ox, oy, bw, oy + 38, sys_info)
    draw_text("[1-5]TAB  [UP/DN]SEL  [ENTER]ACT  [C]UNDOCK", ox + 12, oy + bh - 12, 1, pal.COL_SLATE_3, 2)
end

function M.handle_key(state, key, is_special)
    local k = type(key) == "string" and key:lower() or ""
    local tab = state.dock_tab or 1
    local max_rows = (tab == 1 and 6) or (tab == 2 and #economy.COMMODITIES) or (tab == 3 and 4) or (tab == 4 and #economy.UPGRADES) or #ships.SHIP_ORDER

    if not is_special and (k == "1" or k == "2" or k == "3" or k == "4" or k == "5") then
        state.dock_tab, state.dock_cursor = tonumber(k), 1; sfx.play_sfx(state, "ui_click"); return true
    elseif not is_special and k == "c" then
        sim.undock(state); return true
    elseif (is_special and k == "up") or (not is_special and k == "w") then
        state.dock_cursor = (((state.dock_cursor or 1) - 2) % max_rows) + 1; sfx.play_sfx(state, "ui_click"); return true
    elseif (is_special and k == "down") or (not is_special and k == "s") then
        state.dock_cursor = ((state.dock_cursor or 1) % max_rows) + 1; sfx.play_sfx(state, "ui_click"); return true
    elseif tab == 2 and ((is_special and k == "right") or (not is_special and k == "d")) then
        local ok, msg = economy.buy_commodity(state, state.dock_cursor or 1, state.galaxy[state.sys_id])
        state.msg, state.msg_t = msg, 1.4; sfx.play_sfx(state, ok and "nav_lock" or "ui_click")
        if ok then save.save_game(state) end; return true
    elseif tab == 2 and ((is_special and k == "left") or (not is_special and k == "a")) then
        local ok, msg = economy.sell_commodity(state, state.dock_cursor or 1, state.galaxy[state.sys_id])
        state.msg, state.msg_t = msg, 1.4; sfx.play_sfx(state, ok and "nav_lock" or "ui_click")
        if ok then save.save_game(state) end; return true
    elseif (is_special and (k == "enter" or k == "return" or k == "space")) or (not is_special and k == " ") then
        local row = state.dock_cursor or 1
        if tab == 1 then tabs_ui.exec_service(state, row)
        elseif tab == 2 then
            local ok, msg = economy.buy_commodity(state, row, state.galaxy[state.sys_id])
            state.msg, state.msg_t = msg, 1.4; sfx.play_sfx(state, ok and "nav_lock" or "ui_click")
            if ok then save.save_game(state) end
        elseif tab == 3 then
            local m = economy.generate_station_missions(state, state.docked_station)[row]
            if m then
                state.missions = state.missions or {}
                local exists = false
                for _, am in ipairs(state.missions) do if am.id == m.id then exists = true; break end end
                if exists then state.msg = "MISSION ALREADY ACTIVE"
                elseif #state.missions >= 4 then state.msg = "MISSION LOG FULL (MAX 4)"
                else state.missions[#state.missions + 1] = m; state.msg = "ACCEPTED: " .. m.title:sub(1, 24); sfx.play_sfx(state, "nav_lock"); save.save_game(state) end
                state.msg_t = 1.6
            end
        elseif tab == 4 then tabs_ui.exec_outfit(state, row)
        elseif tab == 5 then tabs_ui.exec_shipyard(state, row) end
        return true
    end
    return false
end

function M.handle_click(state, cw, ch, lx, ly)
    local ox, oy, bw, bh = get_layout(0, 0, cw, ch)
    if lx < ox or lx > ox + bw or ly < oy or ly > oy + bh then return false end
    if ly >= oy + 18 and ly <= oy + 32 then
        local ti = floor((lx - (ox + 8)) / floor((bw - 16) / 5)) + 1
        if ti >= 1 and ti <= 5 then state.dock_tab, state.dock_cursor = ti, 1; sfx.play_sfx(state, "ui_click") end
        return true
    end
    local tab, body_y = state.dock_tab or 1, oy + 38
    if tab == 1 then
        local idx = floor((ly - body_y) / 24) + 1
        if idx >= 1 and idx <= 6 then state.dock_cursor = idx; tabs_ui.exec_service(state, idx) end
    elseif tab == 2 then
        local idx = floor((ly - (body_y + 13)) / 18) + 1
        if idx >= 1 and idx <= #economy.COMMODITIES then
            state.dock_cursor = idx
            if lx >= ox + bw - 36 then
                local ok, msg = economy.buy_commodity(state, idx, state.galaxy[state.sys_id])
                state.msg, state.msg_t = msg, 1.4; sfx.play_sfx(state, ok and "nav_lock" or "ui_click"); if ok then save.save_game(state) end
            elseif lx >= ox + bw - 68 then
                local ok, msg = economy.sell_commodity(state, idx, state.galaxy[state.sys_id])
                state.msg, state.msg_t = msg, 1.4; sfx.play_sfx(state, ok and "nav_lock" or "ui_click"); if ok then save.save_game(state) end
            end
        end
    elseif tab == 3 then
        local idx = floor((ly - (body_y + 16)) / 34) + 1
        if idx >= 1 and idx <= 4 then state.dock_cursor = idx; M.handle_key(state, "enter", true) end
    elseif tab == 4 then
        local idx = floor((ly - body_y) / 20) + 1
        if idx >= 1 and idx <= #economy.UPGRADES then state.dock_cursor = idx; tabs_ui.exec_outfit(state, idx) end
    elseif tab == 5 then
        local idx = floor((ly - body_y) / 28) + 1
        if idx >= 1 and idx <= #ships.SHIP_ORDER and lx <= ox + floor(bw * 0.52) then
            state.dock_cursor = idx; sfx.play_sfx(state, "ui_click")
        elseif lx > ox + floor(bw * 0.52) and ly >= body_y + 130 then
            tabs_ui.exec_shipyard(state, state.dock_cursor or 1)
        end
    end
    return true
end

return M
