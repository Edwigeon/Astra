# Astra Space Sim — Development Plan & Milestone Tracker

> Grounded in the **Saturnus Cosmos (SC-32)** VDP/APU/Lua architecture ([SC32_GAME_DEV_GUIDE.md](SC32_GAME_DEV_GUIDE.md), [LUA_API_REFERENCE.md](LUA_API_REFERENCE.md)).

### Locked Design Decisions
- **Project**: `Astra` (`user://astra/main.lua`)
- **All 4 Sandbox Pillars**: **Trading**, **Mining**, **Bounty / Combat**, and **Exploration**
- **2.5D Per-Ship Cockpits & Accurate Instrumentation**: Layered 2D perspective-mimicry interiors on Plane 2 (`720×432`) with parallax sway, sun-reactive S144 lighting, and live physics-driven gauges/navball/scanner/hologram
- **Docking**: Iconic Coriolis/Outpost slot-alignment docking **with an Auto-Docking Computer** (automated approach, rotation match, and bay entry, plus manual override)
- **Visual & Rendering Upgrades**: Translucent Bayer-dithered Plane 2 GUI & side drawers, smooth connected 1px Plane 2 orbital lines, and multi-tier render distances & streamed asteroid belts

---

## Milestone Status

| Milestone | Status | Summary |
| :--- | :---: | :--- |
| **M1 — Clean `Astra` Baseline** | **DONE** | Renamed to `user/astra/`, fixed module loader / audio SFX / screen shake, added mouse-wheel throttle, right-click nav lock, gamepad bindings, `[H]` Help & Settings, and persistent save/load (`save.lua`). |
| **M2 — 2.5D Cockpits, Gauges, Orbits & LOD** | **DONE** | Per-ship 2.5D parallax cockpits (`cockpit.lua`), accurate gauges/navball/scanner/target hologram, smooth connected 1px Plane 2 orbital lines & `[1]`/`[2]` translucent drawers (`hud.lua`), Coriolis/Outpost/Atlas/Valkyrie meshes (`meshes.lua`), multi-tier render distances & streamed belts. |
| **M3 — Auto-Dock & Economy Core** | **DONE** | Auto-Docking Computer + Plane 2 alignment corridor (`sim_world.lua`, `hud.lua`), 5-tab Starport Terminal (`starport.lua`: Services, 9-commodity Market, Missions, Outfit, Shipyard with 3D wireframe preview), and Dijkstra multi-hop Galaxy Route Planner (`galaxy.lua`, `overlays.lua`). |
| **M4 — Mining, Combat & Exploration** | **NEXT** | Streamed asteroid mining + cargo scoop, contextual NPC traffic & tactical combat (lead pip, missiles, bounties), star fuel scooping & cartography scanning. |
| **M5 — Soundscape & Hardening** | **PLANNED** | Full Lanthorn-PSG audio + optional `.lpsq` music, cycle/heap profiling (`<420K / 600K`), balance & QA pass. |

---

## Detailed Upcoming Phases

### M3 (Phase 2): Auto-Docking, Starport Terminal & Trading Core
1. **Coriolis Slot Docking & Auto-Docking Computer**:
   - Stations expose a docking slot normal & approach corridor (`~160 u` out along slot axis).
   - **Auto-Docking Computer** (`[C]` within `260 u`): requests clearance → illuminates Plane 2 alignment corridor → flies to staging point in station SOI → matches station roll & nose alignment → glides smoothly into the bay (with Lanthorn-PSG docking chimes). Manual input overrides immediately for hands-on slot landings.
2. **5-Tab Plane 2 Starport Terminal**:
   - **`[1] SERVICES`**: Paid Refuel, Hull Repair, Missile Rearm, Cartography Payout, Bounty Redemption, Save & Undock.
   - **`[2] MARKET`**: 9 commodities (*Food, Raw Ore, Metals, Alloys, Machinery, Electronics, Medicine, Luxuries, Contraband*) priced dynamically by system `economy` & `gov`, with galactic average deltas and cargo hold tracking.
   - **`[3] MISSIONS`**: 3–4 procedural contracts per port (*Cargo Haul*, *Data Courier*, *Pirate Bounty*, *Ore Delivery*).
   - **`[4] OUTFIT`**: Modular upgrades (Pulse / Beam / Mining Laser, Seeker Missile Rack, Shield Generator, Hull Armor, Cargo Rack, Frameshift Drive, **Corona Fuel Scoop**, Auto-Dock Computer).
   - **`[5] SHIPYARD`**: 4 flyable hulls (*Talon*, *Aegis*, *Atlas*, *Valkyrie*) with live 3D wireframe preview — switching ships immediately swaps your **2.5D cockpit interior** and flight feel.
3. **Galaxy Map Multi-Hop Route Planner**:
   - BFS/Dijkstra multi-hop jump pathfinding on `[G]` Galaxy Map, economy/gov filter overlays, and fuel-range jump preview synced with the cockpit fuel gauge.

### M4 (Phase 3): Mining, Combat & Exploration
1. **Pillar 2 — Asteroid Mining & Cargo Scooping**:
   - Streamed belt rocks yield mineral grades (*Iron, Titanium, Platinum*). Fracturing rocks spawns floating **Ore Canisters** scoopable at `< 120 m/s` using a **Plane 2 Cargo Scoop Alignment Reticle**.
2. **Pillar 3 — Living NPC Traffic & Tactical 6-DOF Combat**:
   - System-aware Encounter Director (*Corporate/Democracy*: friendly freighters + System Security patrols; *Anarchy & Belts*: pirate raiders with bounties & salvage).
   - Separate **Shield** (4s recharge delay) + **Hull Integrity** (with station insurance rebuy), **Lead-Indicator Pip**, **Lock-On Seeker Missiles**, and weapon capacitor/heat linkage.
3. **Pillar 4 — Exploration Cartography & Star Fuel Scooping**:
   - **Corona Fuel Scooping**: Skimming a star (`salt < 1200`) with a Fuel Scoop fills the fuel gauge while climbing the cockpit thermal meter (`>85%` triggers `HOT` lamp + thermal damage).
   - **Discovery & Cartography**: Proximity-scanning stars/planets (2.5s HUD scan arc + chime) marks them **Discovered** on the System Orrery and banks cartography data redeemable at distant stations (`>15 LY`).

### M5 (Phase 4): Audio Soundscape, Balance & Performance Hardening
1. **Full Lanthorn-PSG Soundscape**: Complete SFX suite (lasers, mining beam, missile lock/launch, shield/hull hits, explosions, supercruise spool/drop, hyperspace charge/boom, autodock chimes, fuel/cargo scoop, alarms, UI clicks) + optional `.lpsq` ambient/docking/combat music.
2. **Cycle & Memory Stress Testing**: Verify `< 420K / 600K` render cycles/frame and `< 2 MiB / 4 MiB` Lua heap across dense Coriolis docking, cockpit parallax sway, ringed planets, mining, and multi-ship dogfights.
3. **Balance & QA Pass**: Tune economy profit curves, ship prices, jump fuel math, mission payouts, and save/load edge cases.
