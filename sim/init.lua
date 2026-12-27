-- =============================================================================
-- Astra Simulation Facade
-- =============================================================================
local load_mod = _G._astra_load_mod or require
local world    = load_mod("sim/world")
local docking  = load_mod("sim/docking")
local combat   = load_mod("sim/combat")
local flight   = load_mod("sim/flight")

local M = {}

M.cycle_nav           = world.cycle_nav
M.lock_reticle_target = world.lock_reticle_target
M.clear_nav_target    = world.clear_nav_target
M.enter_system        = world.enter_system
M.reset_game         = world.reset_game
M.continue_game      = world.continue_game
M.try_warp_jump      = world.try_warp_jump
M.try_dock           = docking.try_dock
M.undock             = docking.undock
M.spawn_wave         = combat.spawn_wave
M.fire_lasers        = combat.fire_lasers
M.toggle_supercruise = flight.toggle_supercruise
M.adjust_throttle    = flight.adjust_throttle
M.step_sim           = flight.step_sim

return M
