# Astra

An open-world retro-32-bit space simulation game built for the **Saturnus Cosmos (SC-32)** virtual computing architecture.

## Features
- **6-DOF Spaceflight & Supercruise**: Newtonian (`FA:OFF`) and Flight-Assist (`FA:ON`) kinematics, Supercruise up to `120 km/s` with gravity-well speed ceilings, braking overshoot warnings, Cruise Assist, and Sphere-of-Influence (SOI) orbital locking.
- **64 Seeded Star Systems**: Deterministic procedural galaxy with Keplerian orbiting planets, planetary rings, stations, asteroid belts, and a dual-tab `[G]` Galaxy / System Orrery map.
- **Hybrid Dual-Plane VDP Rendering**:
  - **Plane 1 (`240×144`)**: 3D software-rasterized ships, stations, asteroids, near-clipped polygons, and procedurally shaded planets with day/night terminators.
  - **Plane 2 (`720×432`)**: Crisp 1:1 HD cockpit canopy, avionics, 3D scanner disc, nav computer, and translucent Bayer-dithered overlays.
- **Persistent Commander Log**: Auto-saved progress (`user://.config/astra_save.lua`), `[H]` Flight Manual & Settings, mouse-wheel throttle, right-click nav lock, and gamepad support.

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

## Running in SC-32
1. Clone this repository into your SC-32 `user/astra/` directory:
   ```bash
   git clone https://github.com/Edwigeon/Astra.git user/astra
   ```
2. Launch from SC-32 OS via the shell or desktop launcher (`user://astra/main.lua`).

## Documentation
- [Astra Development Plan & Milestone Tracker](docs/DEVELOPMENT_PLAN.md) — Current progress (`M1` & `M2` done) and roadmap (`M3`–`M5`).
- [SC-32 Game & App Development Guide](docs/SC32_GAME_DEV_GUIDE.md) — Architecture, execution modes, VDP planes, S48/S144 palette, cycle & memory budgets, audio, input, and best practices.
- [SC-32 / SC-OS Lua API Reference](docs/LUA_API_REFERENCE.md) — Complete reference for `vdp`, `input`, `audio`, `fs`, `sys`, `ui`, `task`, `storage`, `net`, `git`, and `dbg`.
