# SC-32 Spectra-VDP 3D Upgrade Guide & Astra Migration Plan

> Companion to [SC32_GAME_DEV_GUIDE.md](SC32_GAME_DEV_GUIDE.md) and [DEVELOPMENT_PLAN.md](DEVELOPMENT_PLAN.md).

---

## 1. Recommended `sc32-vdp` & `sc32-script` Hardware Upgrades

With **~9.1 MiB** of unused VRAM headroom on the 12 MiB bus, adding a lightweight fixed-function 3D rasterizer to `sc32-vdp` gives both **Astra** and general 3D cartridges (dungeon crawlers, racers, flight sims) hardware-speed PS1/Saturn-class 3D while keeping Lua focused on gameplay.

### Tier 1 — Core 3D Rasterizer (Highest Impact)

1. **16-bit Hardware Z-Buffer (`Plane 1` + Optional `Plane 2`)**
   - **Plane 1 (`240 × 144`):** `67.5 KiB` (`34,560 × u16`)
   - **Plane 2 (`720 × 432`):** `607.5 KiB` (`311,040 × u16`) — *highly recommended* so games like Astra can render crisp `720 × 432` 3D planets, rings, and stations on Plane 2 while keeping the HUD/cockpit cleanly isolated on Plane 3 (`720 × 432`).
   - **API:**
     - `vdp.clear_zbuffer([plane])` — Resets depth buffer to `0xFFFF`.
     - `vdp.set_ztest(enabled, [plane])` — Enables/disables per-pixel depth test & write.

2. **Resident VRAM Texture Slots**
   - Pre-decode `.simg` textures once into VRAM (S144 index array + 1-bit transparency mask + power-of-2 or arbitrary `w, h`) to eliminate per-frame Zstd decompression and Lua/FFI overhead.
   - **API:**
     - `vdp.load_texture(path) -> tex_id | (nil, err)`
     - `vdp.free_texture(tex_id)`

3. **Z-Buffered Triangle & Quad Rasterizers**
   - `vdp.draw_tri(x0, y0, z0, x1, y1, z1, x2, y2, z2, pal_idx, [shade_band], [plane])`
     - Flat/Gouraud-band shaded triangle using `ExtendedPaletteRemapLut` (`shade_band` `0..8`).
   - `vdp.draw_tri_tex(x0, y0, z0, u0, v0, x1, y1, z1, u1, v1, x2, y2, z2, u2, v2, tex_id, [shade_band], [plane])`
     - Perspective-correct (`1/z`, `u/z`, `v/z`) textured triangle with 1-bit transparency cutout and `ExtendedPaletteRemapLut` lighting/fog band (`0..8`).
   - `vdp.draw_quad_tex(...)`
     - Saturn VDP1-style 4-vertex textured quad (ideal for dungeon walls, Mode-7 floors, planetary rings, and rotated 3D billboards).

---

### Tier 2 — General 3D & Space-Sim Accelerators

1. **Z-Tested 3D Line Primitive (`vdp.draw_line_z`)**
   - `vdp.draw_line_z(x0, y0, z0, x1, y1, z1, col, [plane])`
   - Essential for Elite-style wireframe edge highlights, orbital lines, and docking corridors so 3D lines occlude naturally behind planets and stations instead of drawing over everything.

2. **Batch Vertex Transform & Clipping (`vdp.project_verts`)**
   - `vdp.project_verts(mat4, verts_flat) -> sx, sy, cz`
   - Offloads per-vertex matrix multiplies and near-plane clipping from Lua to Rust, dramatically reducing Lua cycle usage on high-poly stations and UV-sphere planets.

3. **Bayer-Dithered 3D Triangles (`[dither_opacity]` `0..15`)**
   - Optional opacity parameter on `draw_tri` / `draw_tri_tex` using the existing 4×4 Bayer matrix—great for planetary atmosphere halos, energy shields, laser beams, translucent cockpit canopies, and soft shadow volumes.

4. **Texture Wrap Mode (`wrap_u`, `wrap_v`)**
   - Supporting UV wrapping (repeat) on `draw_tri_tex` / `draw_quad_tex` lets equirectangular planet textures spin continuously around `360°` just by offsetting `u`, and lets shield/water/lava textures scroll without extra VRAM frames.

---

### Tier 3 — General 3D Quality-of-Life

- **Hardware Backface Culling Flag:** Optional `cull_ccw` toggle in `draw_tri*` so Rust skips back-facing triangles before setup.
- **Depth-Band Fog Helper:** Automatic `shade_band` attenuation between `[z_near, z_far]` (`vdp.set_depth_fog(z_start, z_end)`) for corridors, planetary atmospheres, and asteroid fields.
- **Nearest-Neighbor Sampling Default:** Keep point sampling (no bilinear blur) so indexed S144 pixel art stays crisp at both `240 × 144` and `720 × 432`.

---

## 2. Does Astra Need a Full Rewrite After the VDP Upgrade?

**No — a full rewrite is NOT needed.** Because Astra is already cleanly separated into `core/`, `sim/`, `data/`, `ui/`, `assets/`, and `render/`, **~85–90% of the codebase stays completely untouched**:

### Unchanged Modules (Keep As-Is)
- **`core/`** (`state.lua`, `galaxy.lua`, `economy.lua`, `save.lua`, `math3d.lua`) — 6-DOF math, procedural galaxy, economy, and saves do not depend on VDP primitives.
- **`sim/`** (`init.lua`, `flight.lua`, `world.lua`, `docking.lua`, `combat.lua`) — Flight physics, Cruise Assist, Supercruise, Auto-Dock, and combat simulation are purely logical.
- **`data/`** (`controls.dat`, `commodities.dat`, `ships.dat`, `galaxy_defs.dat`, `palette.dat`) — All game tables remain valid.
- **`ui/`** (`input.lua`, `menu.lua`, `map.lua`, `starport.lua`, `starport_tabs.lua`, `overlays.lua`) — All menus, starport tabs, and keybinds stay as-is.
- **`render/cockpit.lua`, `render/cockpit_gauges.lua`, `render/hud.lua`** — Only minor plane-index updates if moving UI/HUD from Plane 2 to Plane 3.

### Targeted Renderer Swap (`~4` Files)
1. **[`render/renderer.lua`](../render/renderer.lua):**
   - Call `vdp.clear_zbuffer()` + `vdp.set_ztest(true)` at frame start.
   - Unify `dist_circles` and `obj_sort` into a single 3D pass—the hardware Z-buffer replaces manual painter's sorting (`table.sort(face_sort)`) and eliminates Plane 2-over-Plane 1 station clipping.
2. **[`render/raster3d.lua`](../render/raster3d.lua):**
   - Replace Lua scanline `fill_tri_p1` and `face_sort` with `vdp.draw_tri` / `vdp.draw_tri_tex` and `vdp.draw_line_z` (when available).
   - Keep `fill_tri_p1` only as a fallback if needed.
3. **[`render/draw2d.lua`](../render/draw2d.lua):**
   - Replace the analytical scanline planet & ring loops (`draw_distant_bodies_p2`, `draw_ring_3d_p2`) with:
     - A shared `~120`-triangle 3D UV-sphere mesh rotated by axial tilt + `state.time` spin, rendered with `vdp.draw_tri_tex` using 5 equirectangular `.simg` planet maps (`vdp.load_texture`) and per-vertex/face `shade_band` (`0..8`) from `state.star`.
     - Textured 3D ring quads (`vdp.draw_quad_tex`) with a transparent Cassini gap texture and star-shadow shading.
4. **[`assets/meshes/`](../assets/meshes/):**
   - Optionally add `uv` coordinates and `tex` paths to ships, Coriolis stations, outposts, and asteroids for textured hulls while keeping wireframe trim via `draw_line_z`.

### Recommended Migration Order
1. Land the `sc32-vdp` extensions (Z-buffer + `load_texture` + `draw_tri` / `draw_tri_tex` + `draw_quad_tex`).
2. Swap [`render/raster3d.lua`](../render/raster3d.lua) first to validate hardware Z-buffering on ships, stations, and asteroids.
3. Swap [`render/draw2d.lua`](../render/draw2d.lua) to UV-sphere textured planets and `draw_quad_tex` rings.
4. Move HUD/cockpit overlays to Plane 3 if Plane 2 hosts high-res 3D.
