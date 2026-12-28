-- =============================================================================
-- Astra Dual-Tab [G] Galaxy Sector Map (Route Planner) & Local System Orrery
-- =============================================================================
local load_mod = _G._astra_load_mod or require
local pal      = load_mod("data/palette.dat")
local galaxy   = load_mod("core/galaxy")
local draw2d   = load_mod("render/draw2d")

local M = {}

local floor, min, max, cos, sin = math.floor, math.min, math.max, math.cos, math.sin

function M.draw(state, cx, cy, cw, view_h)
    if not state.map_open or state.phase ~= "PLAY" or not state.galaxy then return end
    local vdp = _G.vdp
    local fill, draw_rect, draw_text = vdp.fill_rect, vdp.draw_rect, vdp.draw_text
    local nav_tgt = state.nav_list and state.nav_list[state.nav_idx]

    local mw, mh = min(cw - 24, 400), min(view_h - 14, 232)
    local ox, oy = cx + floor((cw - mw) * 0.5), cy + floor((view_h - mh) * 0.5)
    if vdp.fill_rect_dither then vdp.fill_rect_dither(ox, oy, mw, mh, pal.COL_BLACK, 14, 2)
    else fill(ox, oy, mw, mh, pal.COL_BLACK, 2) end
    draw_rect(ox, oy, mw, mh, pal.COL_CYAN, 2)

    local is_gal = (state.map_tab ~= "SYSTEM")
    draw_text(is_gal and "[GALAXY]" or " GALAXY ", ox + 10, oy + 6, 1, is_gal and pal.COL_GOLD or pal.COL_SLATE_3, 2)
    draw_text(is_gal and " ORRERY " or "[ORRERY]", ox + 86, oy + 6, 1, is_gal and pal.COL_SLATE_3 or pal.COL_GOLD, 2)
    draw_text("[M]TAB [G]CLOSE", ox + mw - 126, oy + 6, 1, pal.COL_CYAN, 2)

    local map_x0, map_y0, map_w, map_h = ox + 10, oy + 20, mw - 20, mh - 64
    fill(map_x0, map_y0, map_w, map_h, pal.COL_SLATE_0, 2)
    draw_rect(map_x0, map_y0, map_w, map_h, pal.COL_SLATE_2, 2)

    local cur = state.galaxy[state.sys_id]
    if is_gal then
        local flt = state.map_filter or "ALL"
        local route, total_ly, reachable = galaxy.find_route(state.galaxy, state.sys_id, state.target_sys_id, state.max_fuel or 14.0)
        state.route = route

        if route and #route >= 2 then
            for ri = 1, #route - 1 do
                local sa, sb = state.galaxy[route[ri]], state.galaxy[route[ri + 1]]
                if sa and sb then
                    local ax, ay = map_x0 + floor((sa.gx / 100) * map_w), map_y0 + floor((sa.gy / 100) * map_h)
                    local bx, by = map_x0 + floor((sb.gx / 100) * map_w), map_y0 + floor((sb.gy / 100) * map_h)
                    local leg_col = (ri == 1 and galaxy.dist_ly(sa, sb) <= (state.fuel or 0)) and pal.COL_CYAN or pal.COL_AMBER_2
                    draw2d.draw_line_p2(ax, ay, bx, by, leg_col, map_x0 + 1, map_y0 + 1, map_x0 + map_w - 2, map_y0 + map_h - 2)
                end
            end
        end

        for _, s in ipairs(state.galaxy) do
            local sx, sy = map_x0 + floor((s.gx / 100) * map_w), map_y0 + floor((s.gy / 100) * map_h)
            if s.id == state.sys_id then draw_rect(sx - 4, sy - 4, 8, 8, pal.COL_WHITE, 2)
            elseif s.id == state.target_sys_id then draw_rect(sx - 4, sy - 4, 8, 8, pal.COL_GOLD, 2) end
            if flt ~= "ALL" and (s.economy == flt or s.gov == flt) then
                draw_rect(sx - 3, sy - 3, 6, 6, pal.COL_VERDANT_3, 2)
            end
            if galaxy.dist_ly(cur, s) <= (state.fuel or 0) then
                fill(sx - 1, sy - 1, 3, 3, s.star_col or pal.COL_WHITE, 2)
            else
                fill(sx, sy, 2, 2, pal.COL_SLATE_3, 2)
            end
        end

        local dst = state.galaxy[state.target_sys_id]
        if cur and dst then
            local d_ly = galaxy.dist_ly(cur, dst)
            local ok_col = (d_ly <= (state.fuel or 0) or reachable) and pal.COL_VERDANT_3 or pal.COL_CRIMSON_3
            draw_text(string.format("CUR:%s (%s/%s) FLT:%s", cur.name, cur.economy:sub(1,4), cur.gov:sub(1,4), flt:sub(1,5)), ox + 10, oy + mh - 36, 1, pal.COL_SILVER, 2)
            local r_info = (route and #route > 2) and string.format(" [%d HOPS %.1fLY]", #route - 1, total_ly) or ""
            draw_text(string.format("TGT:%s %.1fLY%s", dst.name, d_ly, r_info), ox + 10, oy + mh - 24, 1, ok_col, 2)
            draw_text("[R]FILTER  ARROWS/CLK:SEL  [J]JUMP HOP", ox + 10, oy + mh - 12, 1, pal.COL_GOLD, 2)
        end
    else
        local ocx, ocy = map_x0 + floor(map_w * 0.5), map_y0 + floor(map_h * 0.5)
        local sc_orr = (min(map_w, map_h) * 0.45) / 60000000.0
        fill(ocx - 3, ocy - 3, 7, 7, state.star and state.star.col or pal.COL_GOLD, 2)
        for _, pl in ipairs(state.planets or {}) do
            local pr = floor(pl.orbit_r * sc_orr)
            local o_col = (nav_tgt == pl or (nav_tgt and nav_tgt.host_planet == pl.name)) and (pl.edge or pal.COL_CYAN) or pal.COL_SLATE_2
            for k = 0, 35 do
                local a = (k / 36) * 6.283185
                local oxp, oyp = ocx + floor(cos(a) * pr + 0.5), ocy + floor(sin(a) * pr + 0.5)
                if oxp >= map_x0 and oxp < map_x0 + map_w and oyp >= map_y0 and oyp < map_y0 + map_h then fill(oxp, oyp, 1, 1, o_col, 2) end
            end
            local px, pz = ocx + floor(pl.x * sc_orr), ocy + floor(pl.z * sc_orr)
            fill(px - 2, pz - 2, 5, 5, pl.edge or pal.COL_CYAN, 2)
            if nav_tgt == pl then draw_rect(px - 4, pz - 4, 9, 9, pal.COL_GOLD, 2) end
        end
        for _, st in ipairs(state.stations or {}) do
            local sx, sz = ocx + floor(st.x * sc_orr), ocy + floor(st.z * sc_orr)
            fill(sx - 1, sz - 1, 3, 3, pal.COL_WHITE, 2)
            if nav_tgt == st then draw_rect(sx - 4, sz - 4, 8, 8, pal.COL_GOLD, 2) end
        end
        local shx = max(map_x0 + 2, min(map_x0 + map_w - 4, ocx + floor(state.px * sc_orr)))
        local shz = max(map_y0 + 2, min(map_y0 + map_h - 4, ocy + floor(state.pz * sc_orr)))
        fill(shx - 1, shz - 1, 3, 3, pal.COL_VERDANT_3, 2)
        draw_text("SYSTEM ORRERY: " .. (cur and cur.name:upper() or ""), ox + 10, oy + mh - 36, 1, pal.COL_CYAN, 2)
        draw_text("LOCK: " .. (nav_tgt and nav_tgt.name:upper() or "NONE"), ox + 10, oy + mh - 24, 1, pal.COL_GOLD, 2)
        draw_text("[V]/CLICK: CYCLE LOCK  [O]ORBITS  [U]ASSIST", ox + 10, oy + mh - 12, 1, pal.COL_SILVER, 2)
    end
end

return M
