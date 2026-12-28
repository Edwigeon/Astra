-- =============================================================================
-- Astra Hybrid Plane 1 (240x144) & Plane 2 (720x432) Frame Orchestrator
-- =============================================================================
local load_mod = _G._astra_load_mod or require
local pal      = load_mod("data/palette.dat")
local math3d   = load_mod("core/math3d")
local meshes   = load_mod("assets/meshes")
local raster3d  = load_mod("render/raster3d")
local planets3d = load_mod("render/planets3d")
local draw2d    = load_mod("render/draw2d")
local hud       = load_mod("render/hud")
local cockpit  = load_mod("render/cockpit")
local overlays = load_mod("ui/overlays")

local M = {}

local floor, min, max = math.floor, math.min, math.max

function M.draw_frame(state, cx, cy, cw, ch)
    if cw < 32 or ch < 32 then return end
    local sys, vdp = _G.sys, _G.vdp
    local c_start = (sys and sys.cycles_remaining) and sys.cycles_remaining() or nil
    local v_start = (sys and sys.vdp_cycles_remaining) and sys.vdp_cycles_remaining() or nil

    local dash_h = max(64, min(84, floor(ch * 0.25)))
    local view_h = ch - dash_h
    vdp.clear_rect(cx, cy, cw, view_h, 2)

    local p1_x0, p1_y0 = max(0, floor(cx / 3)), max(0, floor(cy / 3))
    local p1_x1, p1_y1 = min(239, math.ceil((cx + cw) / 3) - 1), min(143, math.ceil((cy + view_h) / 3) - 1)
    local p1_w, p1_h = max(1, p1_x1 - p1_x0 + 1), max(1, p1_y1 - p1_y0 + 1)

    vdp.fill_rect(p1_x0, p1_y0, p1_w, p1_h, pal.COL_BLACK, 1)

    local cx_p1, cy_p1 = p1_x0 + p1_w * 0.5, p1_y0 + p1_h * 0.5
    local focal = p1_h * 1.15
    local set_px = vdp.set_plane1_pixel

    for _, st in ipairs(state.sky_stars or {}) do
        local sx, sy, sz = math3d.dir_to_cam(state, st.dx, st.dy, st.dz)
        if sz > 0.25 then
            local px, py = floor(cx_p1 + (sx / sz) * focal + 0.5), floor(cy_p1 + (sy / sz) * focal + 0.5)
            if px >= p1_x0 and px <= p1_x1 and py >= p1_y0 and py <= p1_y1 then
                set_px(px, py, st.bright and st.col or pal.shadow_col(st.col))
            end
        end
    end

    local warping = (state.warp_t and state.warp_t > 0) or state.supercruise
    local streak_len = (state.warp_t and state.warp_t > 0) and 6.5 or (state.supercruise and 3.8 or ((state.cur_speed or 0) * 0.04))
    for i = 1, #state.stars do
        local st = state.stars[i]
        local sx, sy, sz = math3d.world_to_cam(state, st.x, st.y, st.z)
        if sz > 0.6 then
            local px, py = floor(cx_p1 + (sx / sz) * focal + 0.5), floor(cy_p1 + (sy / sz) * focal + 0.5)
            if px >= p1_x0 and px <= p1_x1 and py >= p1_y0 and py <= p1_y1 then
                if warping or streak_len > 0.5 then
                    local sx2 = floor(cx_p1 + (sx / (sz + streak_len)) * focal + 0.5)
                    local sy2 = floor(cy_p1 + (sy / (sz + streak_len)) * focal + 0.5)
                    raster3d.draw_line_p1(px, py, sx2, sy2, pal.COL_SILVER, p1_x0, p1_y0, p1_x1, p1_y1)
                else
                    set_px(px, py, pal.COL_SLATE_3)
                end
            end
        end
    end

    hud.draw_orbital_lines_p2(state, cx, cy, cw, view_h, focal, cx_p1, cy_p1)

    local objs = state.obj_sort or {}; state.obj_sort = objs
    local beacons = state.far_beacons or {}; state.far_beacons = beacons
    local circles = state.dist_circles or {}; state.dist_circles = circles
    local oc, bc, cc = 0, 0, 0

    local function push_obj(kind, m, x, y, z, rx, ry, rz, col, edge, sc, rad, self_lit, has_ring, max_dist)
        local cx_o, cy_o, cz = math3d.world_to_cam(state, x, y, z)
        if max_dist and cz > max_dist then return end
        local margin = (rad or 20.0) + 32.0
        if kind == "planet" or kind == "star" then
            if cz > -(rad * 0.92) then
                local dist_3d = math.sqrt(cx_o * cx_o + cy_o * cy_o + cz * cz)
                local cz_eff = max(rad * 0.15, cz)
                local r_p2 = ((rad or 10.0) / max(1.0, cz_eff)) * focal * 3.0
                if r_p2 >= 1.5 then
                    cc = cc + 1
                    local c = circles[cc]; if not c then c = {}; circles[cc] = c end
                    c.kind, c.x, c.y, c.z = kind, x, y, z
                    c.cx_o, c.cy_o, c.cz, c.dist = cx_o, cy_o, cz, dist_3d
                    c.rad, c.col, c.edge = rad or 10.0, col, edge
                    c.self_lit, c.has_ring = self_lit == true, has_ring == true
                    if type(m) == "table" then
                        c.ring_nx, c.ring_ny, c.ring_nz = m.ring_nx, m.ring_ny, m.ring_nz
                        c.ports = m.ports
                        c.pal_idx = m.pal_idx
                    else
                        c.ring_nx, c.ring_ny, c.ring_nz, c.ports, c.pal_idx = nil, nil, nil, nil, nil
                    end
                else
                    bc = bc + 1
                    local b = beacons[bc]; if not b then b = {}; beacons[bc] = b end
                    b.kind, b.cx_o, b.cy_o, b.cz = kind, cx_o, cy_o, max(1.0, cz)
                    b.col = edge or col or pal.COL_WHITE
                end
            end
            return
        end
        if cz > -margin then
            local cz_safe = max(1.0, cz)
            local px_rad = ((rad or 10.0) / cz_safe) * focal
            if px_rad < 1.8 and cz > 40.0 then
                bc = bc + 1
                local b = beacons[bc]; if not b then b = {}; beacons[bc] = b end
                b.kind, b.cx_o, b.cy_o, b.cz = kind, cx_o, cy_o, cz_safe
                b.col = edge or col or pal.COL_WHITE
                return
            end
            oc = oc + 1
            local s = objs[oc]; if not s then s = {}; objs[oc] = s end
            s.kind, s.m, s.x, s.y, s.z = kind, m, x, y, z
            s.rx, s.ry, s.rz, s.col, s.edge, s.sc = rx, ry, rz, col, edge, sc or 1.0
            s.rad, s.cz, s.cx_o, s.cy_o = rad or 10.0, cz, cx_o, cy_o
            s.self_lit, s.has_ring = self_lit == true, has_ring == true
        end
    end

    if state.star then
        push_obj("star", nil, state.star.x, state.star.y, state.star.z, 0, 0, 0, state.star.col, pal.COL_WHITE, 1.0, state.star.radius, true, false, nil)
    end
    for _, pl in ipairs(state.planets or {}) do
        push_obj("planet", pl, pl.x, pl.y, pl.z, 0, 0, 0, pl.col, pl.edge, 1.0, pl.radius, false, pl.has_ring, nil)
    end
    for _, st in ipairs(state.stations or {}) do
        local st_mesh = (st.kind == "outpost") and meshes.OUTPOST or meshes.CORIOLIS
        push_obj("station", st_mesh, st.x, st.y, st.z, 0, 0, state.time * 0.22, nil, nil, 1.0, 12.0, false, false, 14000.0)
    end
    for _, a in ipairs(state.asteroids or {}) do
        push_obj("rock", meshes.ROCK, a.x, a.y, a.z, a.rx, a.ry, 0, nil, nil, 1.0, 4.0, false, false, 1200.0)
    end
    for _, a in ipairs(state.belt_rocks or {}) do
        push_obj("rock", meshes.ROCK, a.x, a.y, a.z, a.rx, a.ry, 0, nil, nil, 1.0, 4.0, false, false, 600.0)
    end
    for _, e in ipairs(state.enemies or {}) do
        push_obj("ship", meshes.TALON, e.x, e.y, e.z, e.pitch, e.yaw, e.roll, (e.flash > 0) and pal.COL_WHITE or nil, nil, 1.0, 3.0, false, false, 3000.0)
    end

    for k = oc + 1, #objs do objs[k] = nil end
    for k = bc + 1, #beacons do beacons[k] = nil end
    for k = cc + 1, #circles do circles[k] = nil end
    table.sort(objs, function(a, b) return a.cz > b.cz end)
    table.sort(circles, function(a, b) return a.cz > b.cz end)

    if vdp.clear_zbuffer and vdp.set_ztest then
        vdp.clear_zbuffer(1)
        vdp.set_ztest(true, 1)
    end

    for i = 1, oc do
        local o = objs[i]
        if o.kind == "station" and o.cz > 350.0 then
            raster3d.render_mesh(state, meshes.STATION_LOW, o.x, o.y, o.z, o.rx, o.ry, o.rz, o.col, o.edge, o.sc, false, focal, cx_p1, cy_p1, p1_x0, p1_y0, p1_x1, p1_y1)
        else
            raster3d.render_mesh(state, o.m, o.x, o.y, o.z, o.rx, o.ry, o.rz, o.col, o.edge, o.sc, o.self_lit, focal, cx_p1, cy_p1, p1_x0, p1_y0, p1_x1, p1_y1)
        end
    end

    for _, b in ipairs(state.bolts) do
        raster3d.draw_3d_segment(state, b.x, b.y, b.z, b.x - b.vx * 0.04, b.y - b.vy * 0.04, b.z - b.vz * 0.04, b.col, focal, cx_p1, cy_p1, p1_x0, p1_y0, p1_x1, p1_y1)
    end
    for _, s in ipairs(state.shards) do
        raster3d.draw_3d_segment(state, s.x, s.y, s.z, s.x + s.dx, s.y + s.dy, s.z + s.dz, s.col, focal, cx_p1, cy_p1, p1_x0, p1_y0, p1_x1, p1_y1)
    end

    planets3d.render_bodies(state, cx, cy, cw, view_h, focal, cx_p1, cy_p1)
    if vdp.set_ztest then vdp.set_ztest(false, 1) end
    draw2d.draw_far_beacons_p2(state, cx, cy, cw, view_h, focal, cx_p1, cy_p1)
    local sway_x, sway_y = cockpit.update_sway(state)
    hud.draw_canopy_hud(state, cx, cy, cw, view_h, focal, cx_p1, cy_p1, sway_x, sway_y)
    cockpit.draw_cockpit(state, cx, cy, cw, ch, sway_x, sway_y)
    hud.draw_side_drawers(state, cx, cy, cw, view_h)
    overlays.draw_overlays(state, cx, cy, cw, ch)

    local p = state.perf
    if c_start and sys and sys.cycles_remaining then
        local used = c_start - sys.cycles_remaining()
        if used >= 0 then
            p.cyc_last = used
            p.cyc_avg = (p.cyc_avg == 0) and used or floor(p.cyc_avg * 0.85 + used * 0.15)
            if used > p.cyc_peak then p.cyc_peak = used end
        end
    end
    local ci = (sys and sys.cycle_info) and sys.cycle_info() or nil
    local cpu_cap = (ci and ci.cpu_cap and ci.cpu_cap > 0) and ci.cpu_cap or 600000
    local vdp_cap = (ci and ci.vdp_cap and ci.vdp_cap > 0) and ci.vdp_cap or 400000
    local scp_cap = (ci and ci.scp_cap and ci.scp_cap > 0) and ci.scp_cap or 250000

    if v_start and sys and sys.vdp_cycles_remaining then
        local vused = v_start - sys.vdp_cycles_remaining()
        if vused >= 0 then
            p.vdp_avg = (p.vdp_avg == 0) and vused or floor(p.vdp_avg * 0.85 + vused * 0.15)
        end
    else
        -- Estimate VDP cycles from Plane 1 clear + Plane 2 clear + 3D tris/bodies
        local v_est = 4000 + floor((p1_w * p1_h) / 4) + floor((cw * view_h) / 4) + oc * 420 + cc * 9200
        p.vdp_avg = (p.vdp_avg == 0) and v_est or floor(p.vdp_avg * 0.85 + v_est * 0.15)
    end
    local scp_rem = (ci and ci.scp_remaining) or ((sys and sys.scp_cycles_remaining) and sys.scp_cycles_remaining() or nil)
    if scp_rem then
        local sused = max(0, scp_cap - scp_rem)
        p.scp_avg = (p.scp_avg == 0) and sused or floor(p.scp_avg * 0.85 + sused * 0.15)
    end
    if sys and sys.uptime then
        local now_ms = sys.uptime()
        if p.last_ms == 0 then p.last_ms = now_ms end
        p.frames = p.frames + 1
        local el = now_ms - p.last_ms
        if el >= 500 then
            p.fps = floor((p.frames * 1000) / el + 0.5)
            p.frames, p.last_ms, p.cyc_peak = 0, now_ms, p.cyc_last
        end
    end
    if sys and sys.memory_used then p.mem_kb = floor(sys.memory_used() / 1024) end
    if state.show_perf then
        local pct = floor((p.cyc_avg * 100) / cpu_cap)
        local v_pct = floor((p.vdp_avg * 100) / vdp_cap)
        local v_lbl = (v_start and "" or "~") .. string.format("%3dK/%dK (%2d%%)", floor(p.vdp_avg / 1000), floor(vdp_cap / 1000), v_pct)
        local s_lbl = scp_rem and string.format("%dK/%dK", floor(p.scp_avg / 1000), floor(scp_cap / 1000)) or "0K"
        local st_3d = tostring(planets3d.get_3d_status()):sub(1, 7)
        vdp.fill_rect(cx + 8, cy + 8, 184, 50, pal.COL_BLACK, 2)
        vdp.draw_rect(cx + 8, cy + 8, 184, 50, pal.COL_SLATE_3, 2)
        vdp.draw_text(string.format("FPS:%2d  MEM:%dK", p.fps, p.mem_kb), cx + 13, cy + 12, 1, pal.COL_CYAN, 2)
        vdp.draw_text(string.format("CPU:%3dK/%dK (%2d%%)", floor(p.cyc_avg / 1000), floor(cpu_cap / 1000), pct), cx + 13, cy + 22, 1, pal.COL_VERDANT_3, 2)
        vdp.draw_text("VDP:" .. v_lbl, cx + 13, cy + 32, 1, pal.COL_SILVER, 2)
        vdp.draw_text("SCP:" .. s_lbl .. "  3D:" .. st_3d, cx + 13, cy + 42, 1, pal.COL_GOLD, 2)
    end
end

return M
