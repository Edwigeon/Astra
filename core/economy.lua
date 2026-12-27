-- =============================================================================
-- Astra Economy, Ship Stats, Cargo & Procedural Missions Logic
-- =============================================================================
local load_mod = _G._astra_load_mod or require
local ships    = load_mod("data/ships.dat")
local comm_d   = load_mod("data/commodities.dat")
local galaxy   = load_mod("core/galaxy")

local M = {}

M.COMMODITIES = comm_d.COMMODITIES
M.UPGRADES    = comm_d.UPGRADES

function M.get_upgrade_tier(state, id)
    local u = state.upgrades and state.upgrades[id]
    if u ~= nil then return u end
    if id == "autodock" then return 2 end
    return 1
end

function M.has_autodock(state)
    return M.get_upgrade_tier(state, "autodock") >= 2
end

function M.has_fuel_scoop(state)
    return M.get_upgrade_tier(state, "scoop") >= 2
end

function M.get_cargo_cap(state)
    local ship = ships.get_ship(state.ship_id)
    local tier = M.get_upgrade_tier(state, "cargo")
    local bonus = (tier == 3) and 16 or ((tier == 2) and 8 or 0)
    return (ship.cargo_cap or 8) + bonus
end

function M.get_max_fuel(state)
    local ship = ships.get_ship(state.ship_id)
    local tier = M.get_upgrade_tier(state, "fsd")
    local bonus = (tier >= 2) and 6.0 or 0.0
    return (ship.max_fuel or 14.0) + bonus
end

function M.get_max_shield(state)
    local ship = ships.get_ship(state.ship_id)
    local tier = M.get_upgrade_tier(state, "shield")
    local mult = (tier == 3) and 1.75 or ((tier == 2) and 1.35 or 1.0)
    return math.floor((ship.shield_max or 100) * mult)
end

function M.get_max_hull(state)
    local ship = ships.get_ship(state.ship_id)
    local tier = M.get_upgrade_tier(state, "hull")
    local mult = (tier == 3) and 1.80 or ((tier == 2) and 1.40 or 1.0)
    return math.floor((ship.hull_max or 100) * mult)
end

function M.cargo_used(state)
    local tot = 0
    for _, qty in pairs(state.cargo or {}) do tot = tot + (qty or 0) end
    return tot
end

function M.get_commodity_price(sys_info, comm_idx, station_seed)
    local c = M.COMMODITIES[comm_idx]
    if not c then return 0, 0, 0 end
    local mult = 1.0
    if sys_info then
        if sys_info.economy == c.prod or sys_info.gov == c.prod then
            mult = mult * 0.68
        elseif sys_info.economy == c.dem or sys_info.gov == c.dem then
            mult = mult * 1.42
        end
        if sys_info.gov == "Anarchy" and c.id == "contraband" then
            mult = mult * 0.60
        elseif sys_info.gov == "Corporate" and c.id == "machinery" then
            mult = mult * 1.15
        end
    end
    local h = (((sys_info and sys_info.seed or 1) + (station_seed or 0) + comm_idx * 137) % 21) - 10
    local price = math.max(5, math.floor(c.base * mult * (1.0 + h * 0.012) + 0.5))
    local delta = price - c.base
    local stock = math.max(0, 12 + (((sys_info and sys_info.seed or 1) * comm_idx) % 28) - (mult > 1.2 and 14 or 0))
    return price, delta, stock
end

function M.buy_commodity(state, comm_idx, sys_info)
    local c = M.COMMODITIES[comm_idx]
    if not c then return false, "INVALID" end
    local price, _, stock = M.get_commodity_price(sys_info, comm_idx, 0)
    if stock <= 0 then return false, "OUT OF STOCK" end
    if M.cargo_used(state) >= M.get_cargo_cap(state) then return false, "CARGO HOLD FULL" end
    if (state.credits or 0) < price then return false, "INSUFFICIENT CREDITS" end
    state.credits = state.credits - price
    state.cargo = state.cargo or {}
    state.cargo[c.id] = (state.cargo[c.id] or 0) + 1
    return true, string.format("BOUGHT 1T %s (-%dCR)", c.name, price)
end

function M.sell_commodity(state, comm_idx, sys_info)
    local c = M.COMMODITIES[comm_idx]
    if not c then return false, "INVALID" end
    local held = state.cargo and state.cargo[c.id] or 0
    if held <= 0 then return false, "NONE IN HOLD" end
    local price = M.get_commodity_price(sys_info, comm_idx, 0)
    state.cargo[c.id] = (held > 1) and (held - 1) or nil
    state.credits = (state.credits or 0) + price
    return true, string.format("SOLD 1T %s (+%dCR)", c.name, price)
end

function M.generate_station_missions(state, station)
    local cur_id = state.sys_id or 1
    local cur = state.galaxy and state.galaxy[cur_id]
    if not cur or not state.galaxy then return {} end
    local s = (cur.seed or 123) + (station and station.pl_idx or 1) * 733
    local n_sys = #state.galaxy
    local list = {}

    local dst1 = ((s % (n_sys - 1)) + 1)
    if dst1 >= cur_id then dst1 = (dst1 % n_sys) + 1 end
    local g1 = state.galaxy[dst1]
    local d1 = galaxy.dist_ly(cur, g1)
    list[1] = {
        id = string.format("m_%d_1", cur_id), kind = "COURIER",
        title = "DATA COURIER -> " .. g1.name:upper(),
        target_sys = dst1, target_name = g1.name,
        reward = math.floor(140 + d1 * 28), qty = 0,
    }

    local dst2 = (((s * 3) % (n_sys - 1)) + 1)
    if dst2 >= cur_id then dst2 = (dst2 % n_sys) + 1 end
    local g2 = state.galaxy[dst2]
    local d2 = galaxy.dist_ly(cur, g2)
    local comm = M.COMMODITIES[(s % 5) + 1]
    local qty2 = 2 + (s % 3)
    list[2] = {
        id = string.format("m_%d_2", cur_id), kind = "HAUL",
        title = string.format("HAUL %dT %s -> %s", qty2, comm.name, g2.name:upper()),
        target_sys = dst2, target_name = g2.name,
        comm_id = comm.id, qty = qty2,
        reward = math.floor(210 + d2 * 34 + qty2 * 30),
    }

    list[3] = {
        id = string.format("m_%d_3", cur_id), kind = "BOUNTY",
        title = "PIRATE BOUNTY IN " .. cur.name:upper(),
        target_sys = cur_id, target_name = cur.name,
        kills_req = 2 + (s % 2), kills_done = 0,
        reward = 320 + (s % 4) * 60,
    }

    local ore_qty = 2 + (s % 4)
    list[4] = {
        id = string.format("m_%d_4", cur_id), kind = "ORE",
        title = string.format("DELIVER %dT RAW ORE HERE", ore_qty),
        target_sys = cur_id, target_name = cur.name,
        comm_id = "raw_ore", qty = ore_qty,
        reward = 160 + ore_qty * 65,
    }

    return list
end

function M.check_docked_missions(state)
    local completed, payout = 0, 0
    local active = state.missions or {}
    for i = #active, 1, -1 do
        local m = active[i]
        local done = false
        if (m.kind == "COURIER" or m.kind == "HAUL") and m.target_sys == state.sys_id then
            done = true
        elseif m.kind == "ORE" and m.target_sys == state.sys_id then
            local held = state.cargo and state.cargo[m.comm_id] or 0
            if held >= (m.qty or 1) then
                state.cargo[m.comm_id] = (held > m.qty) and (held - m.qty) or nil
                done = true
            end
        elseif m.kind == "BOUNTY" and (m.kills_done or 0) >= (m.kills_req or 1) then
            done = true
        end
        if done then
            state.credits = (state.credits or 0) + (m.reward or 0)
            payout = payout + (m.reward or 0)
            completed = completed + 1
            table.remove(active, i)
        end
    end
    return completed, payout
end

return M
