-- =============================================================================
-- Astra Config, Palette Constants & Ship Catalog
-- =============================================================================
local M = {}

M.COL_BLACK     = 40
M.COL_SLATE_0   = 0
M.COL_SLATE_1   = 1
M.COL_SLATE_2   = 2
M.COL_SLATE_3   = 3
M.COL_EARTH_2   = 10
M.COL_CRIMSON_2 = 18
M.COL_CRIMSON_3 = 19
M.COL_AMBER_2   = 22
M.COL_GOLD      = 23
M.COL_VERDANT_2 = 26
M.COL_VERDANT_3 = 27
M.COL_AZURE_1   = 29
M.COL_AZURE_2   = 30
M.COL_CYAN      = 31
M.COL_ARCANE_3  = 35
M.COL_SILVER    = 44
M.COL_WHITE     = 47

M.KEY_HOLD = 0.14
M.NEAR_Z   = 0.35

local SHADOW_LUT, HIGHLIGHT_LUT = {}, {}
local vdp = _G.vdp
for c = 0, 47 do
    SHADOW_LUT[c] = (vdp and vdp.to_shadow) and vdp.to_shadow(c) or c
    HIGHLIGHT_LUT[c] = (vdp and vdp.to_highlight) and vdp.to_highlight(c) or M.COL_WHITE
end

function M.shadow_col(c)
    return SHADOW_LUT[c] or c
end

function M.highlight_col(c)
    return HIGHLIGHT_LUT[c] or M.COL_WHITE
end

-- Playable Ship Archetypes
M.SHIPS = {
    talon = {
        id = "talon",
        name = "TALON MK I",
        role = "Scout Interceptor",
        cockpit = "talon",
        trim = M.COL_CYAN,
        accent = M.COL_GOLD,
        max_speed = 65.0,
        turn_rate = 1.10,
        cargo_cap = 8,
        max_fuel = 14.0,
        shield_max = 100,
        hull_max = 100,
        price = 0,
    },
    aegis = {
        id = "aegis",
        name = "AEGIS MK II",
        role = "Multi-Role Trader",
        cockpit = "aegis",
        trim = M.COL_AZURE_2,
        accent = M.COL_SILVER,
        max_speed = 56.0,
        turn_rate = 0.92,
        cargo_cap = 24,
        max_fuel = 20.0,
        shield_max = 140,
        hull_max = 130,
        price = 1800,
    },
    atlas = {
        id = "atlas",
        name = "ATLAS HAULER",
        role = "Heavy Freighter",
        cockpit = "atlas",
        trim = M.COL_AMBER_2,
        accent = M.COL_GOLD,
        max_speed = 44.0,
        turn_rate = 0.68,
        cargo_cap = 64,
        max_fuel = 24.0,
        shield_max = 160,
        hull_max = 200,
        price = 4200,
    },
    valkyrie = {
        id = "valkyrie",
        name = "VALKYRIE VIPER",
        role = "Heavy Interceptor",
        cockpit = "valkyrie",
        trim = M.COL_CRIMSON_3,
        accent = M.COL_CYAN,
        max_speed = 72.0,
        turn_rate = 1.25,
        cargo_cap = 12,
        max_fuel = 18.0,
        shield_max = 180,
        hull_max = 150,
        price = 6500,
    },
}

function M.get_ship(ship_id)
    return M.SHIPS[ship_id] or M.SHIPS.talon
end

return M
