-- =============================================================================
-- Astra Persistent Commander Save / Load (user://.config/astra_save.lua)
-- =============================================================================
local M = {}

local SAVE_PATH = "user://.config/astra_save.lua"
local SAVE_SLOT = 0

local function serialize_val(v, indent)
    local t = type(v)
    if t == "number" then
        if v ~= v or v == math.huge or v == -math.huge then return "0" end
        return tostring(v)
    elseif t == "boolean" then
        return v and "true" or "false"
    elseif t == "string" then
        return string.format("%q", v)
    elseif t == "table" then
        local pad = string.rep("  ", indent + 1)
        local close_pad = string.rep("  ", indent)
        local parts = { "{\n" }
        for k, val in pairs(v) do
            local ks
            if type(k) == "string" and k:match("^[%a_][%w_]*$") then
                ks = k
            elseif type(k) == "number" then
                ks = "[" .. tostring(k) .. "]"
            else
                ks = "[" .. string.format("%q", tostring(k)) .. "]"
            end
            local vs = serialize_val(val, indent + 1)
            if vs ~= nil then
                parts[#parts + 1] = pad .. ks .. " = " .. vs .. ",\n"
            end
        end
        parts[#parts + 1] = close_pad .. "}"
        return table.concat(parts)
    end
    return nil
end

function M.exists()
    local fs = _G.fs
    if fs and fs.exists and fs.exists(SAVE_PATH) then
        return true
    end
    local storage = _G.storage
    if storage and storage.load then
        local ok, data = pcall(storage.load, SAVE_SLOT)
        if ok and type(data) == "string" and #data > 0 then
            return true
        end
    end
    return false
end

function M.build_snapshot(state)
    return {
        version = 1,
        galaxy_seed = state.galaxy_seed,
        sys_id = state.sys_id or 1,
        target_sys_id = state.target_sys_id or 2,
        docked = (state.phase == "DOCKED"),
        docked_station_name = state.docked_station and state.docked_station.name or nil,
        credits = state.credits or 250,
        fuel = state.fuel or 14.0,
        max_fuel = state.max_fuel or 14.0,
        score = state.score or 0,
        wave = state.wave or 1,
        ship_id = state.ship_id or "talon",
        hull = state.hull or 100,
        shield = state.shield or 100,
        upgrades = state.upgrades or {},
        cargo = state.cargo or {},
        missions = state.missions or {},
        discovered = state.discovered or {},
        bounties = state.bounties or {},
        reputation = state.reputation or {},
        settings = {
            control_mode = (state.settings and state.settings.control_mode) or ((state.settings and state.settings.gamepad) and "GAMEPAD" or "MOUSE"),
            mouse_sens = (state.settings and state.settings.mouse_sens) or 1.0,
            invert_pitch = (state.settings and state.settings.invert_pitch) == true,
            deadzone = (state.settings and state.settings.deadzone) or 0.08,
            gamepad = (state.settings and state.settings.gamepad) == true,
            muted = state.muted == true,
            show_perf = state.show_perf ~= false,
            mouse_flight = state.mouse_flight ~= false,
            orbital_lines = state.orbital_lines ~= false,
            binds = state.settings and state.settings.binds or nil,
        },
    }
end

function M.save_game(state)
    local snap = M.build_snapshot(state)
    local body = "return " .. serialize_val(snap, 0) .. "\n"
    local saved = false

    local fs = _G.fs
    if fs and fs.write then
        if fs.mkdir then pcall(fs.mkdir, "user://.config", true) end
        local ok, err = pcall(fs.write, SAVE_PATH, body)
        if ok and err ~= nil then
            saved = true
        end
    end

    local storage = _G.storage
    if not saved and storage and storage.save then
        local ok = pcall(storage.save, SAVE_SLOT, body)
        if ok then saved = true end
    end

    return saved
end

function M.load_snapshot()
    local raw = nil
    local fs = _G.fs
    if fs and fs.exists and fs.read and fs.exists(SAVE_PATH) then
        local ok, data = pcall(fs.read, SAVE_PATH)
        if ok and type(data) == "string" then raw = data end
    end
    if not raw then
        local storage = _G.storage
        if storage and storage.load then
            local ok, data = pcall(storage.load, SAVE_SLOT)
            if ok and type(data) == "string" then raw = data end
        end
    end
    if not raw or #raw == 0 then return nil end

    local fn = load(raw, "astra_save", "t", {})
    if not fn then return nil end
    local ok, tbl = pcall(fn)
    if ok and type(tbl) == "table" then
        return tbl
    end
    return nil
end

function M.delete_save()
    local fs = _G.fs
    if fs and fs.delete and fs.exists and fs.exists(SAVE_PATH) then
        pcall(fs.delete, SAVE_PATH)
    end
    local storage = _G.storage
    if storage and storage.delete then
        pcall(storage.delete, SAVE_SLOT)
    end
end

return M
