# Astra

An open-world retro-32-bit space simulation game built for the **Atlas Systems AT-32** virtual workstation and **Logos K36**.

## Features
- **6-DOF Spaceflight & Supercruise**: Newtonian (`FA:OFF`) and Flight-Assist (`FA:ON`) kinematics, Supercruise up to `120 km/s` with gravity-well speed ceilings, braking overshoot warnings, Cruise Assist, and Sphere-of-Influence (SOI) orbital locking.
- **64 Seeded Star Systems**: Deterministic procedural galaxy with Keplerian orbiting planets, planetary rings, stations, asteroid belts, and a dual-tab `[G]` Galaxy / System Orrery map.
- **Hybrid Dual-Plane Prisma VDP Rendering**:
  - **Plane 1 (`240×144`)**: 3D starfield and deep-space backdrop.
  - **Plane 2 (`720×432`)**: Hardware Z-buffered textured planets, analytical terminator shadows, rings, VRAM-resident 3D meshes (`vdp.load_mesh` / `vdp.draw_mesh`), crisp 1:1 HD cockpit canopy, avionics, 3D scanner disc, nav computer, and translucent Bayer-dithered overlays.
- **Persistent Commander Log**: App-scoped non-executable binary save via AT-32 `storage.save_table` / `storage.load_table` (`ASAV` v1 with `app_id` hash & `.bak` backup at `user://.storage/user.astra/commander.sav`), `[H]` Flight Manual & Settings, mouse-wheel throttle, right-click nav lock, and gamepad support.

## Controls
| Input | Action |
| :--- | :--- |
| `Mouse` / `Arrow Keys` | Pitch & Yaw |
| `W` / `S` / `Mouse Wheel` | Throttle Up / Down |
| `A` / `D` | Roll Left / Right |
| `Q` / `E` | Lateral Strafe Left / Right |
| `Z` | Toggle Flight Assist (`FA:ON` / `FA:OFF` Newtonian) |
| `X` | All Stop (Zero Throttle + `FA:ON`) |
| `Tab` / `B` | Toggle Frameshift Supercruise |
| `U` | Toggle Cruise Assist |
| `V` / `Right Click` | Cycle Nav Target |
| `O` | Toggle 3D Orbital Lines |
| `G` | Open Galaxy Map / System Orrery (`M` to switch tabs) |
| `J` | Hyperspace Jump to Selected System |
| `C` | Dock / Undock at Station |
| `Space` / `Left Click` | Fire Lasers (or Launch / Undock) |
| `H` | Flight Manual & Settings |
| `F` / `F11` | Toggle Fullscreen / Game Mode |
| `T` / `N` | Toggle Perf Telemetry / Mute Audio |

## Running in AT-32
1. Pack Astra into a native `.sapp` package (compiles `.lgs` modules directly to Logos K36 `LBC` bytecode; `.dat` and `.mesh` assets stay in native Logos source):
   ```bash
   scpkg pack-sapp . astra.sapp --profile release
   ```
2. Place `astra.sapp` in your AT-32 `user://` directory and launch it from Olympus Desktop or Shell:
   ```
   user://astra.sapp
   ```

## Documentation
- [Atlas Systems AT-32 Hardware, OS & Development Manual](docs/AT32_MANUAL.md) — Canonical reference for the AT-32 workstation, Logos K36 CPU (`ARIC` v1.1), Prisma VDP (2D compositor & hardware 3D rasterizer), Syrinx APU, Olympus OS, `.sapp` packaging, and the Logos SDK.
