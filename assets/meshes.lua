-- =============================================================================
-- Astra 3D Meshes Asset Index
-- =============================================================================
local load_mod = _G._astra_load_mod or require

local M = {}

M.TALON       = load_mod("assets/meshes/ships/talon.mesh")
M.AEGIS       = load_mod("assets/meshes/ships/aegis.mesh")
M.ATLAS       = load_mod("assets/meshes/ships/atlas.mesh")
M.VALKYRIE    = load_mod("assets/meshes/ships/valkyrie.mesh")

M.CORIOLIS    = load_mod("assets/meshes/world/coriolis.mesh")
M.OUTPOST     = load_mod("assets/meshes/world/outpost.mesh")
M.STATION     = M.CORIOLIS
M.STATION_LOW = load_mod("assets/meshes/world/station_low.mesh")
M.ROCK        = load_mod("assets/meshes/world/rock.mesh")
M.CANISTER    = load_mod("assets/meshes/world/canister.mesh")
M.PLANET      = load_mod("assets/meshes/world/planet.mesh")
M.RING        = load_mod("assets/meshes/world/ring.mesh")

M.BY_SHIP = {
    talon    = M.TALON,
    aegis    = M.AEGIS,
    atlas    = M.ATLAS,
    valkyrie = M.VALKYRIE,
}

return M
