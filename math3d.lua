-- =============================================================================
-- Astra 6-DOF Orthonormal Vector & Camera Transform Math
-- =============================================================================
local M = {}

function M.v_norm(x, y, z)
    local l = math.sqrt(x * x + y * y + z * z)
    if l < 1e-6 then return 0, 0, 1 end
    return x / l, y / l, z / l
end

function M.v_cross(ax, ay, az, bx, by, bz)
    return ay * bz - az * by, az * bx - ax * bz, ax * by - ay * bx
end

function M.rot_pair(ax, ay, az, bx, by, bz, a)
    local c, s = math.cos(a), math.sin(a)
    local na_x = ax * c + bx * s
    local na_y = ay * c + by * s
    local na_z = az * c + bz * s
    local nb_x = bx * c - ax * s
    local nb_y = by * c - ay * s
    local nb_z = bz * c - az * s
    return na_x, na_y, na_z, nb_x, nb_y, nb_z
end

function M.world_to_cam(state, wx, wy, wz)
    local dx = wx - state.px
    local dy = wy - state.py
    local dz = wz - state.pz
    local cx = dx * state.rx + dy * state.ry + dz * state.rz
    local cy = -(dx * state.ux + dy * state.uy + dz * state.uz) -- screen Y down
    local cz = dx * state.fx + dy * state.fy + dz * state.fz
    return cx, cy, cz
end

-- Rotation-only transform for directional vectors & infinite skybox
function M.dir_to_cam(state, dx, dy, dz)
    local cx = dx * state.rx + dy * state.ry + dz * state.rz
    local cy = -(dx * state.ux + dy * state.uy + dz * state.uz)
    local cz = dx * state.fx + dy * state.fy + dz * state.fz
    return cx, cy, cz
end

return M
