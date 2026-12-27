-- =============================================================================
-- Astra Starport Terminal Tab Renderers & Actions
-- =============================================================================
local load_mod = _G._astra_load_mod or require
local pal      = load_mod("data/palette.dat")
local ships    = load_mod("data/ships.dat")
local economy  = load_mod("core/economy")
local save     = load_mod("core/save")
local meshes   = load_mod("assets/meshes")
local sfx      = load_mod("assets/audio")
local draw2d   = load_mod("render/draw2d")
local sim      = load_mod("sim/init")

local M = {}

local floor, min, max = math.floor, math.min, math.max
local cos, sin = math.cos, math.sin

local function draw_ship_wireframe(state, ship_id, x0, y0, w, h, col)
    local vdp = _G.vdp
    vdp.fill_rect(x0, y0, w, h, pal.COL_SLATE_0, 2)
    vdp.draw_rect(x0, y0, w, h, pal.shadow_col(col), 2)
    local mesh = meshes.BY_SHIP[ship_id] or meshes.TALON
    local t = (state.time or 0) * 0.9
    local ct, st = cos(t), sin(t)
    local cx_m, cy_m = x0 + floor(w * 0.5), y0 + floor(h * 0.5)
    local sc = min(w, h) * 0.26
    local sx, sy = {}, {}
    for i = 1, #mesh.v do
        local p = mesh.v[i]
        local rx, rz = p[1] * ct + p[3] * st, -p[1] * st + p[3] * ct + 5.2
        local ry = p[2] * 0.94 - 0.15
        sx[i] = floor(cx_m + (rx / rz) * sc * 3.0 + 0.5)
        sy[i] = floor(cy_m - (ry / rz) * sc * 3.0 + 0.5)
    end
    for i = 1, #mesh.f do
        local f = mesh.f[i]
        draw2d.draw_line_p2(sx[f[1]], sy[f[1]], sx[f[2]], sy[f[2]], col, x0 + 2, y0 + 2, x0 + w - 3, y0 + h - 3)
        draw2d.draw_line_p2(sx[f[2]], sy[f[2]], sx[f[3]], sy[f[3]], col, x0 + 2, y0 + 2, x0 + w - 3, y0 + h - 3)
        draw2d.draw_line_p2(sx[f[3]], sy[f[3]], sx[f[1]], sy[f[1]], col, x0 + 2, y0 + 2, x0 + w - 3, y0 + h - 3)
    end
end

function M.exec_service(state, idx)
    if idx == 1 then
        local need = max(0, (state.max_fuel or 14) - (state.fuel or 0))
        if need < 0.05 then state.msg, state.msg_t = "FUEL TANK FULL", 1.2; return end
        local cost = max(1, floor(need * 3 + 0.5))
        if (state.credits or 0) < cost then
            local afford = (state.credits or 0) / 3.0
            if afford < 0.2 then state.msg, state.msg_t = "INSUFFICIENT CREDITS", 1.2; return end
            state.fuel, state.credits, state.msg = min(state.max_fuel, state.fuel + afford), 0, "PARTIAL REFUEL"
        else
            state.credits, state.fuel, state.msg = state.credits - cost, state.max_fuel, string.format("REFUELED (-%dCR)", cost)
        end
    elseif idx == 2 then
        local max_h = economy.get_max_hull(state)
        local need = max(0, max_h - (state.hull or max_h))
        if need <= 0 then state.msg, state.msg_t = "HULL INTEGRITY 100%", 1.2; return end
        local cost = max(1, floor(need * 4))
        if (state.credits or 0) < cost then state.msg, state.msg_t = "INSUFFICIENT CREDITS", 1.2; return end
        state.credits, state.hull, state.msg = state.credits - cost, max_h, string.format("HULL REPAIRED (-%dCR)", cost)
    elseif idx == 3 then
        if economy.get_upgrade_tier(state, "missile") < 2 then state.msg, state.msg_t = "NO MISSILE RACK FITTED", 1.2; return end
        state.missiles, state.msg = 6, "MISSILES REARMED (6/6)"
    elseif idx == 4 then
        local cnt = 0; for _ in pairs(state.discovered or {}) do cnt = cnt + 1 end
        if cnt == 0 then state.msg, state.msg_t = "NO CARTOGRAPHY DATA", 1.2; return end
        local pay = cnt * 85
        state.credits, state.discovered, state.msg = (state.credits or 0) + pay, {}, string.format("CARTOGRAPHY SOLD +%dCR", pay)
    elseif idx == 5 then
        local pay = 0; for _, v in pairs(state.bounties or {}) do pay = pay + (v or 0) end
        if pay <= 0 then state.msg, state.msg_t = "NO BOUNTIES TO CLAIM", 1.2; return end
        state.credits, state.bounties, state.msg = (state.credits or 0) + pay, {}, string.format("BOUNTIES CLAIMED +%dCR", pay)
    elseif idx == 6 then
        sim.undock(state); return
    end
    state.msg_t = 1.6; sfx.play_sfx(state, "nav_lock"); save.save_game(state)
end

function M.exec_outfit(state, idx)
    local u = economy.UPGRADES[idx]; if not u then return end
    local cur = economy.get_upgrade_tier(state, u.id)
    local nxt = (cur % #u.opts) + 1
    if nxt <= cur then state.msg, state.msg_t = u.name .. " AT MAX TIER", 1.2; return end
    local price = u.prices[nxt] or 0
    if (state.credits or 0) < price then state.msg, state.msg_t = string.format("NEED %dCR FOR %s", price, u.opts[nxt]), 1.4; return end
    state.credits = state.credits - price
    state.upgrades = state.upgrades or {}; state.upgrades[u.id] = nxt
    state.max_fuel, state.shield = economy.get_max_fuel(state), economy.get_max_shield(state)
    state.hull = min(economy.get_max_hull(state), (state.hull or 100) + 20)
    state.msg, state.msg_t = string.format("FITTED %s (-%dCR)", u.opts[nxt], price), 1.6
    sfx.play_sfx(state, "dock"); save.save_game(state)
end

function M.exec_shipyard(state, idx)
    local sid = ships.SHIP_ORDER[idx]; if not sid then return end
    if state.ship_id == sid then state.msg, state.msg_t = "ALREADY PILOTING " .. ships.get_ship(sid).name, 1.2; return end
    local cur_ship, new_ship = ships.get_ship(state.ship_id), ships.get_ship(sid)
    local trade_in = floor((cur_ship.price or 0) * 0.7)
    local net = max(0, (new_ship.price or 0) - trade_in)
    if (state.credits or 0) < net then state.msg, state.msg_t = string.format("NEED %dCR (AFTER %dCR TRADE-IN)", net, trade_in), 1.6; return end
    state.credits, state.ship_id = state.credits - net, sid
    state.max_fuel = economy.get_max_fuel(state)
    state.fuel = min(state.max_fuel, state.fuel or state.max_fuel)
    state.hull, state.shield = economy.get_max_hull(state), economy.get_max_shield(state)
    state.msg, state.msg_t = "NEW SHIP: " .. new_ship.name, 2.0
    sfx.play_sfx(state, "dock"); save.save_game(state)
end

function M.draw_tab(state, tab, cur_row, ox, oy, bw, body_y, sys_info)
    local vdp = _G.vdp
    local fill, draw_rect, draw_text = vdp.fill_rect, vdp.draw_rect, vdp.draw_text

    if tab == 1 then
        local max_h = economy.get_max_hull(state)
        local fuel_need = max(0, (state.max_fuel or 14) - (state.fuel or 0))
        local hull_need = max(0, max_h - (state.hull or max_h))
        local rows = {
            string.format("REFUEL SHIP       (%.1fLY -> %dCR)", fuel_need, fuel_need > 0.05 and max(1, floor(fuel_need * 3 + 0.5)) or 0),
            string.format("REPAIR HULL       (%d/%d -> %dCR)", state.hull or max_h, max_h, hull_need * 4),
            "REARM MISSILES    (SEEKER RACK)",
            "SELL CARTOGRAPHY  (EXPLORATION DATA)",
            "REDEEM BOUNTIES   (SECURITY VOUCHERS)",
            "SAVE & UNDOCK     [C] / SPACE",
        }
        for i = 1, #rows do
            local ry, sel = body_y + (i - 1) * 24, (i == cur_row)
            fill(ox + 12, ry, bw - 24, 20, sel and pal.COL_AZURE_1 or pal.COL_SLATE_1, 2)
            draw_rect(ox + 12, ry, bw - 24, 20, sel and pal.COL_CYAN or pal.COL_SLATE_2, 2)
            draw_text(rows[i], ox + 20, ry + 6, 1, sel and pal.COL_WHITE or pal.COL_SILVER, 2)
        end
    elseif tab == 2 then
        draw_text(string.format("MARKET (%s / %s)", sys_info and sys_info.economy or "-", sys_info and sys_info.gov or "-"), ox + 12, body_y, 1, pal.COL_SILVER, 2)
        draw_text("PRICE  AVG   STK  HOLD  [-/+]", ox + bw - 210, body_y, 1, pal.COL_SLATE_3, 2)
        for i = 1, #economy.COMMODITIES do
            local c = economy.COMMODITIES[i]
            local ry, sel = body_y + 13 + (i - 1) * 18, (i == cur_row)
            local price, delta, stock = economy.get_commodity_price(sys_info, i, 0)
            local held = state.cargo and state.cargo[c.id] or 0
            fill(ox + 10, ry, bw - 20, 16, sel and pal.COL_AZURE_1 or pal.COL_SLATE_0, 2)
            if sel then draw_rect(ox + 10, ry, bw - 20, 16, pal.COL_CYAN, 2) end
            local d_col = (delta < 0) and pal.COL_VERDANT_3 or ((delta > 0) and pal.COL_CRIMSON_3 or pal.COL_SILVER)
            draw_text(string.format("%-11s", c.name), ox + 16, ry + 4, 1, sel and pal.COL_WHITE or pal.COL_SILVER, 2)
            draw_text(string.format("%3dCR %+4d  %2dT   %2dT", price, delta, stock, held), ox + bw - 210, ry + 4, 1, d_col, 2)
            draw_text("[-] [+]", ox + bw - 62, ry + 4, 1, pal.COL_GOLD, 2)
        end
    elseif tab == 3 then
        local list = economy.generate_station_missions(state, state.docked_station)
        draw_text(string.format("CONTRACT BOARD  (ACTIVE:%d/4)", #(state.missions or {})), ox + 12, body_y, 1, pal.COL_SILVER, 2)
        for i = 1, #list do
            local m = list[i]
            local ry, sel = body_y + 16 + (i - 1) * 34, (i == cur_row)
            local accepted = false
            for _, am in ipairs(state.missions or {}) do if am.id == m.id then accepted = true; break end end
            fill(ox + 12, ry, bw - 24, 28, sel and pal.COL_AZURE_1 or pal.COL_SLATE_1, 2)
            draw_rect(ox + 12, ry, bw - 24, 28, sel and pal.COL_CYAN or pal.COL_SLATE_2, 2)
            draw_text(m.title:sub(1, 32), ox + 18, ry + 5, 1, sel and pal.COL_WHITE or pal.COL_SILVER, 2)
            draw_text(accepted and "ACTIVE" or string.format("PAYOUT: %dCR  [ENTER] ACCEPT", m.reward), ox + 18, ry + 16, 1, accepted and pal.COL_VERDANT_3 or pal.COL_GOLD, 2)
        end
    elseif tab == 4 then
        for i = 1, #economy.UPGRADES do
            local u = economy.UPGRADES[i]
            local ry, sel = body_y + (i - 1) * 20, (i == cur_row)
            local cur = economy.get_upgrade_tier(state, u.id)
            local nxt = (cur % #u.opts) + 1
            local is_max = (nxt <= cur)
            fill(ox + 10, ry, bw - 20, 18, sel and pal.COL_AZURE_1 or pal.COL_SLATE_0, 2)
            if sel then draw_rect(ox + 10, ry, bw - 20, 18, pal.COL_CYAN, 2) end
            draw_text(string.format("%-10s: %s", u.name, u.opts[cur]), ox + 16, ry + 5, 1, sel and pal.COL_WHITE or pal.COL_SILVER, 2)
            draw_text(is_max and "MAX" or string.format("UPG %dCR", u.prices[nxt] or 0), ox + bw - 82, ry + 5, 1, is_max and pal.COL_VERDANT_3 or pal.COL_GOLD, 2)
        end
    elseif tab == 5 then
        local order = ships.SHIP_ORDER
        local sid = order[min(#order, max(1, cur_row))]
        local ship, cur_ship = ships.get_ship(sid), ships.get_ship(state.ship_id)
        local net = max(0, (ship.price or 0) - floor((cur_ship.price or 0) * 0.7))
        for i = 1, #order do
            local s = ships.get_ship(order[i])
            local ry, sel, owned = body_y + (i - 1) * 28, (i == cur_row), (state.ship_id == s.id)
            fill(ox + 12, ry, floor(bw * 0.48), 24, sel and pal.COL_AZURE_1 or pal.COL_SLATE_1, 2)
            draw_rect(ox + 12, ry, floor(bw * 0.48), 24, sel and pal.COL_CYAN or pal.COL_SLATE_2, 2)
            draw_text(s.name, ox + 18, ry + 4, 1, sel and pal.COL_WHITE or pal.COL_SILVER, 2)
            draw_text(owned and "ACTIVE HULL" or string.format("%dCR", s.price), ox + 18, ry + 14, 1, owned and pal.COL_VERDANT_3 or pal.COL_GOLD, 2)
        end
        local px, pw = ox + floor(bw * 0.54), bw - floor(bw * 0.54) - 12
        draw_ship_wireframe(state, sid, px, body_y, pw, 92, ship.trim or pal.COL_CYAN)
        draw_text(ship.role:upper(), px, body_y + 98, 1, pal.COL_CYAN, 2)
        draw_text(string.format("SPD:%d  CARGO:%dT", ship.max_speed * 10, ship.cargo_cap), px, body_y + 110, 1, pal.COL_SILVER, 2)
        draw_text(string.format("FUEL:%.0fLY SHD:%d", ship.max_fuel, ship.shield_max), px, body_y + 122, 1, pal.COL_SILVER, 2)
        if state.ship_id ~= sid then draw_text(string.format("[ENTER] BUY %dCR", net), px, body_y + 138, 1, pal.COL_GOLD, 2) end
    end
end

return M
