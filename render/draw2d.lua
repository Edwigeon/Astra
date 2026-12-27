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
local function get_span(ir, dy)
    if ir <= 64 then
        local sp = CIRCLE_SPANS[ir]
        if not sp then
            sp = {}
            local r2 = ir * ir
            for d = -ir, ir do sp[d + ir + 1] = floor(sqrt(max(0, r2 - d * d)) + 0.5) end
            CIRCLE_SPANS[ir] = sp
        end
        return sp[dy + ir + 1]
    end
    return floor(sqrt(max(0, ir * ir - dy * dy)) + 0.5)
end

local function draw_ring_half_p2(sx, sy, ir, col, edge_col, front_half, min_x, min_y, max_x, max_y)
    local segs = (ir >= 36) and 24 or 14
    local r_in, r_out = ir * 1.32, ir * 2.08
    local tilt_y = 0.30
    local rot = 0.28
    local cr, sr = math.cos(rot), math.sin(rot)
    local a_start = front_half and 0 or math.pi
    local a_end   = front_half and math.pi or (math.pi * 2.0)
    local step = (a_end - a_start) / segs

    local px_i, py_i, px_o, py_o
    for s = 0, segs do
        local a = a_start + s * step
        local ca, sa = math.cos(a), math.sin(a)
        local xi, yi = ca * r_in, sa * r_in * tilt_y
        local xo, yo = ca * r_out, sa * r_out * tilt_y
        local rx_i, ry_i = sx + xi * cr - yi * sr, sy + xi * sr + yi * cr
        local rx_o, ry_o = sx + xo * cr - yo * sr, sy + xo * sr + yo * cr
        if s > 0 then
            M.draw_line_p2(px_i, py_i, rx_i, ry_i, col, min_x, min_y, max_x, max_y)
            M.draw_line_p2(px_o, py_o, rx_o, ry_o, edge_col, min_x, min_y, max_x, max_y)
            if ir >= 20 and s % 2 == 0 then
                M.draw_line_p2(rx_i, ry_i, rx_o, ry_o, col, min_x, min_y, max_x, max_y)
            end
        end
        px_i, py_i, px_o, py_o = rx_i, ry_i, rx_o, ry_o
    end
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
        local r_raw = (b.rad / b.cz) * focal * 3.0
        local ir = max(2, min(320, floor(r_raw + 0.5)))
        if sx + ir * 2 >= min_x and sx - ir * 2 <= max_x and sy + ir >= min_y and sy - ir <= max_y then
            local base_col = b.col or pal.COL_AZURE_1
            local hi_col, sh_col = pal.highlight_col(base_col), pal.shadow_col(base_col)
            local rim_col = b.edge or pal.COL_CYAN
            local step_y = (ir > 140) and 3 or ((ir > 48) and 2 or 1)
            local y0 = max(min_y, sy - ir)
            local y1 = min(max_y, sy + ir)
            -- Align y0 to step_y grid relative to sy - ir
            if step_y > 1 then
                local off = (y0 - (sy - ir)) % step_y
                if off ~= 0 then y0 = y0 - off end
            end

            if b.self_lit then
                local core_r = max(1, floor(ir * 0.62))
                for y = y0, y1, step_y do
                    local dy = max(-ir, min(ir, y - sy))
                    local hw = get_span(ir, dy)
                    local lx, rx = max(min_x, sx - hw), min(max_x, sx + hw)
                    local bh = min(step_y, y1 - y + 1)
                    if rx >= lx and bh > 0 then
                        fill(lx, y, rx - lx + 1, bh, base_col, 2)
                        if abs(dy) <= core_r then
                            local chw = get_span(core_r, dy)
                            local clx, crx = max(min_x, sx - chw), min(max_x, sx + chw)
                            if crx >= clx then fill(clx, y, crx - clx + 1, bh, pal.COL_WHITE, 2) end
                        end
                    end
                end
            else
                if b.has_ring and ir >= 5 then
                    draw_ring_half_p2(sx, sy, ir, pal.COL_SLATE_3, rim_col, false, min_x, min_y, max_x, max_y)
                end

                local sdx, sdy, sdz = math3d.v_norm(-b.x, -b.y, -b.z)
                local slx, sly, slz = math3d.dir_to_cam(state, sdx, sdy, sdz)
                local bands = (ir >= 48) and 10 or ((ir >= 16) and 6 or 4)
                local band_seed = floor((b.rad or 200) % 7)

                for y = y0, y1, step_y do
                    local dy = max(-ir, min(ir, y - sy))
                    local ny = dy / max(1.0, r_raw)
                    local cw_f = sqrt(max(0.0, 1.0 - ny * ny))
                    local hw = get_span(ir, dy)
                    local bh = min(step_y, y1 - y + 1)
                    if hw >= 1 and bh > 0 then
                        local x_l, x_r = sx - hw, sx + hw
                        if x_r >= min_x and x_l <= max_x then
                            local is_polar = (ir >= 18) and (abs(ny) > 0.84)
                            local lat_stripe = (ir >= 18) and (floor((ny + 1.0) * 5.0 + band_seed) % 2 == 0)
                            local seg_w = (hw * 2 + 1) / bands
                            for seg = 0, bands - 1 do
                                local bx0 = max(min_x, floor(x_l + seg * seg_w))
                                local bx1 = min(max_x, floor(x_l + (seg + 1) * seg_w) - 1)
                                if seg == bands - 1 then bx1 = min(max_x, x_r) end
                                if bx1 >= bx0 then
                                    local u = (((seg + 0.5) / bands) * 2.0 - 1.0) * cw_f
                                    local nz_f = -sqrt(max(0.0, 1.0 - u * u - ny * ny))
                                    local ndotl = u * slx + ny * sly + nz_f * slz
                                    local col
                                    if ndotl > 0.44 then col = is_polar and pal.COL_WHITE or hi_col
                                    elseif ndotl > 0.10 then col = (is_polar and pal.COL_SILVER) or (lat_stripe and base_col or hi_col)
                                    elseif ndotl > -0.18 then col = sh_col
                                    else col = pal.COL_BLACK end
                                    fill(bx0, y, bx1 - bx0 + 1, bh, col, 2)
                                end
                            end
                            local nz_l = -sqrt(max(0.0, 1.0 - cw_f * cw_f - ny * ny))
                            if (-cw_f * slx + ny * sly + nz_l * slz) > 0.02 and x_l >= min_x and x_l <= max_x then
                                fill(x_l, y, 1, bh, rim_col, 2)
                            end
                            if (cw_f * slx + ny * sly + nz_l * slz) > 0.02 and x_r >= min_x and x_r <= max_x then
                                fill(x_r, y, 1, bh, rim_col, 2)
                            end
                        end
                    end
                end

                if b.has_ring and ir >= 5 then
                    draw_ring_half_p2(sx, sy, ir, pal.COL_SLATE_3, rim_col, true, min_x, min_y, max_x, max_y)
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
