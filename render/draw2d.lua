-- =============================================================================
-- Astra Plane 2 (720x432) Primitives: Clipped Lines, Formatters & Distant Circles
-- =============================================================================
local load_mod = _G._astra_load_mod or require
local pal      = load_mod("data/palette.dat")
local math3d   = load_mod("core/math3d")

local M = {}

local floor, abs, min, max, sqrt = math.floor, math.abs, math.min, math.max, math.sqrt

function M.fmt_dist(d)
    local m = d * 10.0
    if m >= 1000000.0 then return string.format("%.2fMm", m / 1000000.0)
    elseif m >= 1000.0 then return string.format("%.1fkm", m / 1000.0)
    else return string.format("%dm", floor(m)) end
end

function M.fmt_spd(u)
    local mps = u * 10.0
    if mps >= 1000.0 then return string.format("%.1fkm/s", mps / 1000.0)
    else return string.format("%dm/s", floor(mps + 0.5)) end
end

local INSIDE, LEFT, RIGHT, BOTTOM, TOP = 0, 1, 2, 4, 8
local function outcode(x, y, x0, y0, x1, y1)
    local c = INSIDE
    if x < x0 then c = c + LEFT elseif x > x1 then c = c + RIGHT end
    if y < y0 then c = c + TOP  elseif y > y1 then c = c + BOTTOM end
    return c
end

function M.draw_line_p2(ax, ay, bx, by, col, min_x, min_y, max_x, max_y)
    local c0 = outcode(ax, ay, min_x, min_y, max_x, max_y)
    local c1 = outcode(bx, by, min_x, min_y, max_x, max_y)
    for _ = 1, 8 do
        if (c0 == 0 and c1 == 0) then break end
        local both_l = (c0 % 2 == 1) and (c1 % 2 == 1)
        local both_r = (floor(c0 / 2) % 2 == 1) and (floor(c1 / 2) % 2 == 1)
        local both_t = (floor(c0 / 8) % 2 == 1) and (floor(c1 / 8) % 2 == 1)
        local both_b = (floor(c0 / 4) % 2 == 1) and (floor(c1 / 4) % 2 == 1)
        if both_l or both_r or both_t or both_b then return end

        local co = (c0 ~= 0) and c0 or c1
        local x, y = 0, 0
        local dx, dy = bx - ax, by - ay
        if floor(co / 8) % 2 == 1 then x = ax + dx * (min_y - ay) / (dy ~= 0 and dy or 1); y = min_y
        elseif floor(co / 4) % 2 == 1 then x = ax + dx * (max_y - ay) / (dy ~= 0 and dy or 1); y = max_y
        elseif floor(co / 2) % 2 == 1 then y = ay + dy * (max_x - ax) / (dx ~= 0 and dx or 1); x = max_x
        elseif co % 2 == 1 then y = ay + dy * (min_x - ax) / (dx ~= 0 and dx or 1); x = min_x end
        if co == c0 then ax, ay = x, y; c0 = outcode(ax, ay, min_x, min_y, max_x, max_y)
        else bx, by = x, y; c1 = outcode(bx, by, min_x, min_y, max_x, max_y) end
    end

    local ix0, iy0 = floor(ax + 0.5), floor(ay + 0.5)
    local ix1, iy1 = floor(bx + 0.5), floor(by + 0.5)
    local fill = _G.vdp.fill_rect

    if iy0 == iy1 then fill(min(ix0, ix1), iy0, abs(ix1 - ix0) + 1, 1, col, 2); return
    elseif ix0 == ix1 then fill(ix0, min(iy0, iy1), 1, abs(iy1 - iy0) + 1, col, 2); return end

    local dx, dy = abs(ix1 - ix0), abs(iy1 - iy0)
    local sx, sy = (ix0 < ix1) and 1 or -1, (iy0 < iy1) and 1 or -1

    if dx >= dy then
        local err, run_x, run_len, x, y = dx - dy, ix0, 1, ix0, iy0
        for _ = 1, dx do
            local e2 = 2 * err
            if e2 > -dy then err = err - dy; x = x + sx end
            if e2 < dx then
                fill(sx > 0 and run_x or (run_x - run_len + 1), y, run_len, 1, col, 2)
                err = err + dx; y = y + sy; run_x = x; run_len = 1
            else run_len = run_len + 1 end
        end
        fill(sx > 0 and run_x or (run_x - run_len + 1), y, run_len, 1, col, 2)
    else
        local err, run_y, run_len, x, y = dy - dx, iy0, 1, ix0, iy0
        for _ = 1, dy do
            local e2 = 2 * err
            if e2 > -dx then err = err - dx; y = y + sy; run_len = run_len + 1 end
            if e2 < dy then
                fill(x, sy > 0 and run_y or (run_y - run_len + 1), 1, run_len, col, 2)
                err = err + dy; x = x + sx; run_y = y; run_len = 1
            end
        end
        fill(x, sy > 0 and run_y or (run_y - run_len + 1), 1, run_len, col, 2)
    end
end

local CIRCLE_SPANS = {}
local function get_circle_spans(ir)
    local sp = CIRCLE_SPANS[ir]
    if sp then return sp end
    sp = {}
    local r2 = ir * ir
    for dy = -ir, ir do sp[dy + ir + 1] = floor(sqrt(max(0, r2 - dy * dy)) + 0.5) end
    CIRCLE_SPANS[ir] = sp
    return sp
end

function M.draw_distant_bodies_p2(state, cx, cy, cw, view_h, focal, cx_p1, cy_p1)
    local list = state.dist_circles
    if not list or #list == 0 then return end
    local fill = _G.vdp.fill_rect
    local min_x, min_y = cx + 2, cy + 2
    local max_x, max_y = cx + cw - 3, cy + view_h - 3

    for i = 1, #list do
        local b = list[i]
        local sx = floor((cx_p1 + (b.cx_o / b.cz) * focal) * 3.0 + 0.5)
        local sy = floor((cy_p1 + (b.cy_o / b.cz) * focal) * 3.0 + 0.5)
        local ir = max(2, min(48, floor((b.rad / b.cz) * focal * 3.0 + 0.5)))
        if sx + ir >= min_x and sx - ir <= max_x and sy + ir >= min_y and sy - ir <= max_y then
            local spans = get_circle_spans(ir)
            local base_col = b.col or pal.COL_AZURE_1
            local hi_col, sh_col = pal.highlight_col(base_col), pal.shadow_col(base_col)

            if b.self_lit then
                local core_r = max(1, floor(ir * 0.62))
                local core_sp = get_circle_spans(core_r)
                for dy = -ir, ir do
                    local y = sy + dy
                    if y >= min_y and y <= max_y then
                        local hw = spans[dy + ir + 1]
                        local lx, rx = max(min_x, sx - hw), min(max_x, sx + hw)
                        if rx >= lx then
                            fill(lx, y, rx - lx + 1, 1, base_col, 2)
                            if abs(dy) <= core_r then
                                local chw = core_sp[dy + core_r + 1]
                                local clx, crx = max(min_x, sx - chw), min(max_x, sx + chw)
                                if crx >= clx then fill(clx, y, crx - clx + 1, 1, pal.COL_WHITE, 2) end
                            end
                        end
                    end
                end
            else
                local sdx, sdy, sdz = math3d.v_norm(-b.x, -b.y, -b.z)
                local slx, _, slz = math3d.dir_to_cam(state, sdx, sdy, sdz)
                local lit_right = (slx >= 0)
                local term_frac = max(-0.85, min(0.85, -slz * 0.75))
                for dy = -ir, ir do
                    local y = sy + dy
                    if y >= min_y and y <= max_y then
                        local hw = spans[dy + ir + 1]
                        local lx, rx = max(min_x, sx - hw), min(max_x, sx + hw)
                        if rx >= lx then
                            fill(lx, y, rx - lx + 1, 1, sh_col, 2)
                            local split = sx + floor((lit_right and -hw or hw) * term_frac)
                            if lit_right then
                                local hlx = max(lx, split)
                                if rx >= hlx then fill(hlx, y, rx - hlx + 1, 1, hi_col, 2) end
                            else
                                local hrx = min(rx, split)
                                if hrx >= lx then fill(lx, y, hrx - lx + 1, 1, hi_col, 2) end
                            end
                        end
                    end
                end
                if b.has_ring and ir >= 5 then
                    local rw, rh = floor(ir * 1.85), max(1, floor(ir * 0.35))
                    M.draw_line_p2(sx - rw, sy + rh, sx + rw, sy - rh, b.edge or pal.COL_SILVER, min_x, min_y, max_x, max_y)
                end
            end
        end
    end
end

function M.draw_far_beacons_p2(state, cx, cy, cw, view_h, focal, cx_p1, cy_p1)
    local beacons = state.far_beacons
    if not beacons or #beacons == 0 then return end
    local vdp = _G.vdp
    local fill, draw_rect = vdp.fill_rect, vdp.draw_rect
    local min_x, min_y = cx + 8, cy + 8
    local max_x, max_y = cx + cw - 10, cy + view_h - 6

    for i = 1, #beacons do
        local b = beacons[i]
        local sx = floor((cx_p1 + (b.cx_o / b.cz) * focal) * 3.0 + 0.5)
        local sy = floor((cy_p1 + (b.cy_o / b.cz) * focal) * 3.0 + 0.5)
        if sx >= min_x and sx <= max_x and sy >= min_y and sy <= max_y then
            if b.kind == "star" then
                fill(sx - 2, sy, 5, 1, pal.COL_WHITE, 2)
                fill(sx, sy - 2, 1, 5, pal.COL_WHITE, 2)
                fill(sx - 1, sy - 1, 3, 3, b.col or pal.COL_GOLD, 2)
            elseif b.kind == "station" then
                draw_rect(sx - 2, sy - 2, 5, 5, pal.COL_CYAN, 2)
                fill(sx, sy, 1, 1, pal.COL_WHITE, 2)
            elseif b.kind == "ship" then
                fill(sx - 1, sy - 1, 2, 2, b.col or pal.COL_CRIMSON_3, 2)
            else
                fill(sx - 1, sy - 1, 3, 3, b.col or pal.COL_CYAN, 2)
                fill(sx, sy, 1, 1, pal.COL_WHITE, 2)
            end
        end
    end
end

return M
