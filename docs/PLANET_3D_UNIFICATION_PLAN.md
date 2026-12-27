# Unified 3D Planet, Ring & Near-Plane Clipping Plan

> Addresses the ring-spoke `convert_image` padding bug, close-up near-plane triangle drop-out, and 2D-to-3D distant planet inconsistency observed after `79f1348`.

---

## 1. Root Causes Identified

1. **Ring Texture Spokes (`convert_image` Canvas Padding)**
   - Calling `vdp.convert_image(png_p, simg_p)` without native sizing pads small textures (`128×16` `ring_band.png`, `256×128` `planet_eq_*.png`) onto a full plane canvas (`720×432`), leaving most of the UV space transparent.
   - On `ring_band`, that turns each solid ring segment into a thin radial spoke.
2. **Close-Up Planet Hollow Strip (`ALT: 270m`)**
   - `draw_planet_3d_tex` currently drops any triangle where a vertex has `cz < 1.0` (`if not SP_SX[ia] ... then return end`).
   - When `b.cz < b.rad`, the entire front cap crosses `cz = 1.0`, leaving only a thin horizon ring of unclipped triangles.
3. **Distant 2D vs. 3D Planet Pop-In**
   - Distant planets (`ir < 6`) use a separate Plane 2 2D loop with different palette/lighting than Plane 1's `draw_tri_tex` + `ExtendedPaletteRemapLut` bands, creating a visible jump at the `ir = 6` handoff.

---

## 2. Unified Architecture Plan

### Phase 1 — Native Texture Loading (Fix Ring Spokes Immediately)
- **Load `.png` directly via `vdp.load_texture(png_p)`** instead of running `vdp.convert_image(png_p, simg_p)` at runtime.
  - `load_texture` decodes the exact native dimensions (`256×128` for planets, `128×16` for `ring_band`) into VRAM once and caches `tex_id` in `VRAM_TEX`.
- Verify `ring_band.png` fills `u = 0..1` cleanly with only the Cassini gap (`0.44..0.53`) transparent, and `band` shading gives natural silver/shadow contrast instead of pure white.

### Phase 2 — 3D Near-Plane `(x, y, z, u, v)` Clipping
- Add a shared `clip_tri_tex_near(x0,y0,z0,u0,v0, ...)` helper (mirroring `raster3d.lua`'s `clip_tri_near`, plus linear `u, v` interpolation along clipped edges at `nz = 1.0`) for **both** `draw_planet_3d_tex` and `draw_ring_3d_tex`:
  - **0 vertices `>= nz`**: skip triangle.
  - **3 vertices `>= nz`**: project & emit 1 triangle directly (fast path, zero extra work).
  - **1 or 2 vertices `>= nz`**: clip edges against `cz = 1.0` in 3D camera space, interpolate `(x, y, u, v)` at `z = 1.0`, and emit 1 or 2 clipped triangles.
- **Result**: Flying down to `ALT: 270m` or skimming right through planetary rings renders a solid, continuous horizon with zero missing triangles.

### Phase 3 — Unified 3-Tier Distance LOD (Eliminate 2D/3D Pop-In)
Replace the separate Plane 2 2D planet shader with a single **Plane 1 3D continuum** + **Plane 2 far beacons**:

| Tier | Screen Radius (`Plane 1`) | Renderer | Cycle Cost / Body |
| :--- | :--- | :--- | :--- |
| **1. Far Beacon** | `r_p1 < 1.2 px` | Plane 2 `far_beacons` (`2×2` / `3×3`), tinted by `ndotl` lit fraction | ~40 cycles |
| **2. Distant 3D** | `1.2 px <= r_p1 < 7.0 px` | Plane 1 `8×4` (`64`-tri) UV-sphere with same `tex_id` + `shade_band` + Z-buffer | ~1,600 cycles |
| **3. Close 3D** | `r_p1 >= 7.0 px` | Plane 1 `16×10` (`320`-tri) UV-sphere with near-plane clipping + Z-buffer | ~7,500 cycles |

- **Benefits**:
  - **Zero 2D-to-3D pop-in**: Distant planets share the exact same equirectangular texture, axial tilt, spin, star lighting bands, and Plane 1 Z-buffer as close-up planets.
  - **Simpler codebase**: Removes the duplicate Plane 2 analytical scanline/ring fallback paths from `draw2d.lua` (keeping only a minimal `fill_rect` fallback if `vdp.draw_tri_tex` is absent).

### Phase 4 — Z-Buffer & Close-Up Polish
- Keep `Z_SCALE = 0.01` across all Plane 1 geometry (`draw2d.lua` + `raster3d.lua`) so planets, rings, Coriolis stations, ships, and asteroids share one `u16` Z-buffer.
- Clamp `z_zb = max(0.011, z * 0.01)` so near-clipped `z = 1.0` vertices never underflow `depth_16`.
- Hide the center-of-planet target square when `ALT < planet.radius * 0.4` so it doesn't clutter low-altitude flight.
