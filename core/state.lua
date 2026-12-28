-- =============================================================================
-- Astra Initial State Factory & Starfield Setup
-- =============================================================================
local load_mod = _G._astra_load_mod or require
local pal      = load_mod("data/palette.dat")
local ctrl     = load_mod("data/controls.dat")
local gdefs    = load_mod("data/galaxy_defs.dat")
local save     = load_mod("core/save")

local M = {}

function M.new()
    local state = {
        phase = "TITLE",
        time = 0,
        wave = 1,
        score = 0,
        show_perf = true,
        muted = false,

        px = 0, py = 0, pz = -36,
        rx = 1, ry = 0, rz = 0,
        ux = 0, uy = 1, uz = 0,
        fx = 0, fy = 0, fz = 1,

        speed = 10.0,
        max_speed = 60.0,
        cur_speed = 10.0,
        throttle = 0.16,
        sc_throttle = 0.85,
        supercruise = false,
        flight_assist = true,
        cruise_assist = false,
        orbital_lines = true,
        vx = 0, vy = 0, vz = 10.0,
        stop_dist = 0,
        sc_overshoot = false,
        accel_rate = 0,
        soi_name = nil,
        map_open = false,
        help_open = false,
        menu_sub = nil,
        menu_cursor = 1,
        ctrl_scroll = 0,
        rebinding_action = nil,
        drawer_left = false,
        drawer_right = false,
        has_save = save.exists(),
        map_tab = "GALAXY",
        ship_id = "talon",
        hull = 100,
        upgrades = {},
        cargo = {},
        missions = {},
        discovered = {},
        bounties = {},
        reputation = {},
        settings = {
            control_mode = "MOUSE",
            mouse_sens = 1.0,
            invert_pitch = false,
            deadzone = 0.08,
            gamepad = false,
            binds = ctrl.clone_binds(),
        },
        warp_t = 0,
        fuel = 14.0,
        max_fuel = 14.0,
        credits = 250,
        sys_id = 1,
        target_sys_id = 2,
        galaxy = {},
        planets = {},
        stations = {},
        star = nil,
        nav_list = {},
        nav_idx = 1,
        near_planet = nil,
        planet_alt = 0,
        near_station = nil,
        station_dist = 999999,
        heat = 0,
        vel_x = 0, vel_y = 0, vel_z = 10,
        msg = "",
        msg_t = 0,
        shield = 100,
        energy = 100,
        fire_cd = 0,
        laser_flash = 0,
        hurt_flash = 0,

        mouse_flight = true,
        mouse_yaw = 0,
        mouse_pitch = 0,
        mouse_nx = 0,
        mouse_ny = 0,

        enemies = {},
        asteroids = {},
        bolts = {},
        shards = {},
        stars = {},
        sky_stars = {},

        tx_x = {}, tx_y = {}, tx_z = {},

        k_pu = 0, k_pd = 0, k_yl = 0, k_yr = 0,
        k_rl = 0, k_rr = 0, k_tu = 0, k_td = 0,
        k_sl = 0, k_sr = 0,
        k_boost = 0, k_fire = 0,

        perf = {
            fps = 60, frames = 0, last_ms = 0,
            cyc_last = 0, cyc_avg = 0, cyc_peak = 0, mem_kb = 0,
            vdp_avg = 0, scp_avg = 0,
        },
    }

    for i = 1, 40 do
        state.stars[i] = {
            x = (math.random() - 0.5) * 48,
            y = (math.random() - 0.5) * 48,
            z = (math.random() - 0.5) * 48,
            col = pal.COL_SILVER,
        }
    end

    local cols = gdefs.STAR_COLORS
    for i = 1, 76 do
        local th = math.random() * 6.283185
        local ph = math.acos(2.0 * math.random() - 1.0)
        local sp = math.sin(ph)
        state.sky_stars[i] = {
            dx = sp * math.cos(th),
            dy = math.cos(ph),
            dz = sp * math.sin(th),
            col = cols[(i % #cols) + 1],
            bright = (i % 3 == 0),
        }
    end

    return state
end

return M
