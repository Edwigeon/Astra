-- =============================================================================
-- Astra Config & Palette Constants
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

return M
