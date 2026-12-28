-- =============================================================================
-- Astra Dev Tools: Visual Testing Grounds (Uses Live In-Game Renderers)
-- =============================================================================
local load_mod = _G._astra_load_mod or require
local pal      = load_mod("data/palette.dat")
local math3d   = load_mod("core/math3d")
local meshes   = load_mod("assets/meshes")
local raster3d = load_mod("render/raster3d")
local planets3d= load_mod("render/planets3d")
local draw2d   = load_mod("render/draw2d")
local sfx      = load_mod("assets/audio")

local M = {}

local floor, min, max, sin, cos, pi = math.floor, math.min, math.max, math.sin, math.cos, math.pi

local SUBJECTS = {
    { kind = "planet", name = "PLANET 1 (ROCKY)",   pal_idx = 1, col = pal.COL_AMBER_2,   edge = pal.COL_GOLD },
    { kind = "planet", name = "PLANET 2 (OCEAN)",   pal_idx = 2, col = pal.COL_AZURE_2,   edge = pal.COL_CYAN },
    { kind = "planet", name = "PLANET 3 (GAS)",     pal_idx = 3, col = pal.COL_CRIMSON_2, edge = pal.COL_AMBER_2 },
    { kind = "planet", name = "PLANET 4 (ICE)",     pal_idx = 4, col = pal.COL_CYAN,      edge = pal.COL_WHITE },
    { kind = "planet", name = "PLANET 5 (DESERT)",  pal_idx = 5, col = pal.COL_GOLD,      edge = pal.COL_WHITE },
    { kind = "star",   name = "STAR 1 (YELLOW)",    col = pal.COL_GOLD },
    { kind = "star",   name = "STAR 2 (BLUE)",      col = pal.COL_CYAN },
    { kind = "star",   name = "STAR 3 (RED)",       col = pal.COL_CRIMSON_3 },
    { kind = "mesh",   name = "SHIP: TALON",        mesh = meshes.TALON,       sc = 2.8 },
    { kind = "mesh",   name = "STATION: CORIOLIS",  mesh = meshes.CORIOLIS,    sc = 2.2 },
    { kind = "mesh",   name = "STATION: OUTPOST",   mesh = meshes.OUTPOST,     sc = 2.4 },
    { kind = "mesh",   name = "STATION: LOW-POLY",  mesh = meshes.STATION_LOW, sc = 2.4 },
    { kind = "mesh",   name = "ASTEROID: ROCK",     mesh = meshes.ROCK,        sc = 3.8 },
    { kind = "mesh",   name = "CARGO POD",          mesh = meshes.CARGO,       sc = 4.2 },
}

local function ensure_dev(state)
    if not state.dev then
        state.dev = {
            sub_idx = 1,
            tex_idx = 0,
            rings = false,
            moon_eclipse = false,
            auto_spin = true,
            auto_light = false,
            light_az = 0.75,
            light_el = 0.25,
            rot_x = 0.20,
            rot_y = 0.0,
            zoom = 1.0,
            time = 0.0,
        }
    end
    return state.dev
end

local DEV_CAM = {
    px = 0, py = 0, pz = 0,
    rx = 1, ry = 0, rz = 0,
    ux = 0, uy = 1, uz = 0,
    fx = 0, fy = 0, fz = 1,
    star = { x = 0, y = 0, z = 0 },
    dist_circles = {},
    tx_x = {}, tx_y = {}, tx_z = {},
    time = 0,
}

function M.enter(state)
    ensure_dev(state)
    state.phase = "DEV_TOOLS"
    state.menu_sub = nil
    state.help_open = false
end

function M.exit(state)
    if planets3d and planets3d.free_textures then
        planets3d.free_textures()
    end
    state.phase = "TITLE"
    state.menu_sub = nil
    state.menu_cursor = 1
end

function M.step(state, dt)
    local d = ensure_dev(state)
    d.time = d.time + dt
    if d.auto_spin then
        d.rot_y = (d.rot_y + dt * 0.45) % (pi * 2.0)
    end
    if d.auto_light then
        d.light_az = (d.light_az + dt * 0.70) % (pi * 2.0)
    end
    local input = _G.input
    if input and input.pointer_down and input.pointer_down("LEFT") and input.pointer_pos then
        local px, py = input.pointer_pos()
        if py > 34 and py < 395 then
            d.light_az = ((px / 720.0) - 0.5) * pi * 2.2
            d.light_el = -((py / 432.0) - 0.5) * pi * 0.95
        end
    end
end

function M.draw(state, cx, cy, cw, ch)
    local d = ensure_dev(state)
    local vdp, sys = _G.vdp, _G.sys
    local fill, draw_rect, draw_text = vdp.fill_rect, vdp.draw_rect, vdp.draw_text

    vdp.clear_rect(cx, cy, cw, ch, 2)
    local p1_x0, p1_y0 = max(0, floor(cx / 3)), max(0, floor(cy / 3))
    local p1_x1, p1_y1 = min(239, math.ceil((cx + cw) / 3) - 1), min(143, math.ceil((cy + ch) / 3) - 1)
    vdp.fill_rect(p1_x0, p1_y0, max(1, p1_x1 - p1_x0 + 1), max(1, p1_y1 - p1_y0 + 1), pal.COL_VOID, 1)

    if vdp.clear_zbuffer and vdp.set_ztest then
        vdp.clear_zbuffer(2)
        vdp.set_ztest(true, 2)
    end

    local cx_p1, cy_p1 = cx / 3.0 + (cw / 6.0), cy / 3.0 + (ch / 6.0)
    local focal = (ch / 3.0) * 1.15
    local slx = cos(d.light_el) * sin(d.light_az)
    local sly = -sin(d.light_el)
    local slz = cos(d.light_el) * cos(d.light_az)
    slx, sly, slz = math3d.v_norm(slx, sly, slz)

    local sub = SUBJECTS[d.sub_idx] or SUBJECTS[1]
    DEV_CAM.time = d.auto_spin and d.time or (d.rot_y / 0.06)

    if sub.kind == "mesh" then
        local z_dist = 85.0 / max(0.35, min(3.0, d.zoom))
        DEV_CAM.star.x = slx * 10000.0
        DEV_CAM.star.y = -sly * 10000.0
        DEV_CAM.star.z = z_dist + slz * 10000.0
        raster3d.render_mesh(
            DEV_CAM, sub.mesh, 0, 0, z_dist,
            d.rot_x, d.rot_y, 0,
            nil, nil, sub.sc, false,
            focal * 3.0, cx_p1 * 3.0, cy_p1 * 3.0,
            cx, cy, cx + cw - 1, cy + ch - 1
        )
    else
        local rad = 12000.0
        local z_dist = 36000.0 / max(0.35, min(3.0, d.zoom))
        DEV_CAM.star.x = slx * 1000000.0
        DEV_CAM.star.y = -sly * 1000000.0
        DEV_CAM.star.z = z_dist + slz * 1000000.0

        local pal_idx = (d.tex_idx > 0) and d.tex_idx or (sub.pal_idx or 1)
        local body = {
            kind = sub.kind,
            x = 0, y = 0, z = z_dist,
            cx_o = 0, cy_o = 0, cz = z_dist, dist = z_dist,
            rad = rad,
            col = sub.col, edge = sub.edge,
            pal_idx = pal_idx,
            self_lit = (sub.kind == "star"),
            has_ring = (d.rings and sub.kind ~= "star"),
            ring_nx = 0.14, ring_ny = 0.94, ring_nz = 0.30,
        }
        DEV_CAM.dist_circles[1] = body
        DEV_CAM.dist_circles[2] = nil

        if d.moon_eclipse and sub.kind ~= "star" then
            local ma = d.time * 0.85
            local mr = rad * 2.15
            local mx, my, mz = cos(ma) * mr, sin(ma * 0.7) * 2800.0, z_dist + sin(ma) * mr
            local moon = {
                kind = "planet",
                x = mx, y = my, z = mz,
                cx_o = mx, cy_o = -my, cz = mz,
                dist = math.sqrt(mx * mx + my * my + mz * mz),
                rad = 2600.0,
                col = pal.COL_SILVER, edge = pal.COL_WHITE,
                pal_idx = 1, self_lit = false, has_ring = false,
            }
            if moon.cz > body.cz then
                DEV_CAM.dist_circles[1] = moon
                DEV_CAM.dist_circles[2] = body
            else
                DEV_CAM.dist_circles[2] = moon
            end
        end

        planets3d.render_bodies(DEV_CAM, cx, cy, cw, ch, focal, cx_p1, cy_p1)
    end

    if vdp.set_ztest then vdp.set_ztest(false, 2) end

    -- Light direction widget (top-right)
    local lcx, lcy = cx + cw - 42, cy + 56
    draw_rect(lcx - 24, lcy - 24, 48, 48, pal.COL_SLATE_2, 2)
    fill(lcx - 1, lcy - 1, 3, 3, pal.COL_CYAN, 2)
    local lpx, lpy = lcx + floor(slx * 18 + 0.5), lcy + floor(sly * 18 + 0.5)
    draw2d.draw_line_p2(lcx, lcy, lpx, lpy, pal.COL_GOLD, lcx - 22, lcy - 22, lcx + 22, lcy + 22)
    fill(lpx - 2, lpy - 2, 5, 5, pal.COL_GOLD, 2)
    draw_text("LIGHT", lcx - 20, lcy + 27, 1, pal.COL_GOLD, 2)

    -- Top info bar
    fill(cx, cy, cw, 28, pal.COL_BLACK, 2)
    draw_rect(cx, cy, cw, 28, pal.COL_CYAN, 2)
    draw_text(string.format("DEV TOOLS [%d/%d] %s", d.sub_idx, #SUBJECTS, sub.name), cx + 8, cy + 5, 1, pal.COL_CYAN, 2)
    local ci = (sys and sys.cycle_info) and sys.cycle_info() or nil
    local vdp_k = ci and floor((ci.vdp_cap - ci.vdp_remaining) / 1000) or 0
    draw_text(string.format("LIVE GAME RENDERER  ZOOM:%.1fX  VDP:%dK  3D:%s", d.zoom, vdp_k, planets3d.get_3d_status()), cx + 8, cy + 16, 1, pal.COL_SILVER, 2)

    -- Bottom interactive toolbar
    local by = cy + ch - 34
    fill(cx, by, cw, 34, pal.COL_BLACK, 2)
    draw_rect(cx, by, cw, 34, pal.COL_SLATE_3, 2)
    draw_text("[Q/E]MODEL [T]TEX [R]RING [M]MOON [P]SPIN [L]ORBIT [WASD/DRAG]LIGHT [WHEEL]ZOOM [ESC]BACK", cx + 6, by + 4, 1, pal.COL_GOLD, 2)

    local btns = {
        "< PREV", "NEXT >", "TEX", "RING", "MOON", "SPIN", "LIGHT", "EXIT"
    }
    local bw = floor((cw - 16) / #btns)
    for i = 1, #btns do
        local bx = cx + 8 + (i - 1) * bw
        fill(bx, by + 16, bw - 4, 14, pal.COL_AZURE_1, 2)
        draw_rect(bx, by + 16, bw - 4, 14, pal.COL_CYAN, 2)
        draw_text(btns[i], bx + floor((bw - 4) * 0.5) - (#btns[i] * 4), by + 19, 1, pal.COL_WHITE, 2)
    end
end

function M.handle_key(state, key, is_special)
    local d = ensure_dev(state)
    local k = type(key) == "string" and key:lower() or ""
    if k == "escape" or k == "esc" then M.exit(state); sfx.play_sfx(state, "ui_click"); return true end
    if not is_special then
        if k == "q" then d.sub_idx = ((d.sub_idx - 2) % #SUBJECTS) + 1; d.tex_idx = 0; sfx.play_sfx(state, "ui_click")
        elseif k == "e" then d.sub_idx = (d.sub_idx % #SUBJECTS) + 1; d.tex_idx = 0; sfx.play_sfx(state, "ui_click")
        elseif k == "t" then d.tex_idx = (d.tex_idx + 1) % 6; sfx.play_sfx(state, "ui_click")
        elseif k == "r" then d.rings = not d.rings; sfx.play_sfx(state, "ui_click")
        elseif k == "m" then d.moon_eclipse = not d.moon_eclipse; sfx.play_sfx(state, "ui_click")
        elseif k == "p" then d.auto_spin = not d.auto_spin; sfx.play_sfx(state, "ui_click")
        elseif k == "l" then d.auto_light = not d.auto_light; sfx.play_sfx(state, "ui_click")
        elseif k == "a" then d.light_az = d.light_az - 0.18
        elseif k == "d" then d.light_az = d.light_az + 0.18
        elseif k == "w" then d.light_el = min(1.3, d.light_el + 0.15)
        elseif k == "s" then d.light_el = max(-1.3, d.light_el - 0.15)
        elseif k == "z" or k == "-" then d.zoom = max(0.35, d.zoom - 0.15)
        elseif k == "x" or k == "=" then d.zoom = min(3.0, d.zoom + 0.15) end
    else
        if k == "left" then d.rot_y = d.rot_y - 0.15; d.auto_spin = false
        elseif k == "right" then d.rot_y = d.rot_y + 0.15; d.auto_spin = false
        elseif k == "up" then d.rot_x = min(1.2, d.rot_x + 0.12)
        elseif k == "down" then d.rot_x = max(-1.2, d.rot_x - 0.12)
        elseif k == "backspace" then d.rot_x, d.rot_y, d.zoom, d.light_az, d.light_el = 0.20, 0.0, 1.0, 0.75, 0.25 end
    end
    return true
end

function M.handle_scroll(state, wy)
    local d = ensure_dev(state)
    d.zoom = max(0.35, min(3.0, d.zoom + (wy > 0 and 0.15 or -0.15)))
end

function M.handle_click(state, cw, ch, lx, ly)
    local d = ensure_dev(state)
    if ly >= ch - 20 then
        local bw = floor((cw - 16) / 8)
        local bi = floor((lx - 8) / bw) + 1
        if bi == 1 then d.sub_idx = ((d.sub_idx - 2) % #SUBJECTS) + 1; d.tex_idx = 0
        elseif bi == 2 then d.sub_idx = (d.sub_idx % #SUBJECTS) + 1; d.tex_idx = 0
        elseif bi == 3 then d.tex_idx = (d.tex_idx + 1) % 6
        elseif bi == 4 then d.rings = not d.rings
        elseif bi == 5 then d.moon_eclipse = not d.moon_eclipse
        elseif bi == 6 then d.auto_spin = not d.auto_spin
        elseif bi == 7 then d.auto_light = not d.auto_light
        elseif bi == 8 then M.exit(state) end
        sfx.play_sfx(state, "ui_click")
    end
end

return M
