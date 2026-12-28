# Saturnus Cosmos (SC-32) — Complete Hardware, OS & Development Manual

> **Canonical Source of Truth** for the **SC-32 Virtual Workstation & Console**, **Spectra-VDP** (2D Compositor & Hardware 3D Rasterizer), **Lanthorn-PSG APU**, **Olympus OS**, **SCART 1.1 / SAPP / SLIB / SIMG / SVID** container formats, and the **Lua 5.4.6 Cartridge & Application SDK**.
>
> Every specification, constant, memory address, API signature, default value, and code example in this manual is verified directly against the Rust & ROM implementation (`crates/sc32-*`).

---

## Table of Contents

1. [System Overview & Architecture](#1-system-overview--architecture)
   - [1.1 Execution Modes: Cartridge Mode vs Olympus OS Mode](#11-execution-modes-cartridge-mode-vs-olympus-os-mode)
   - [1.2 Host Binary CLI & Runtime Configuration (`sc32`)](#12-host-binary-cli--runtime-configuration-sc32)
   - [1.3 Host Controls, Hotkeys & Recovery Keys](#13-host-controls-hotkeys--recovery-keys)
   - [1.4 Host System Requirements](#14-host-system-requirements)
   - [1.5 Firmware, 5-Stage POST, BIOS Setup & Kernel Panic (RSOD)](#15-firmware-5-stage-post-bios-setup--kernel-panic-rsod)
2. [Hardware Specification](#2-hardware-specification)
   - [2.1 Master Clock, Dual-Rate Scheduler & Unified Cycle Metering](#21-master-clock-dual-rate-scheduler--unified-cycle-metering)
   - [2.2 Physical Memory Map, Bus Rules & MMIO Registers](#22-physical-memory-map-bus-rules--mmio-registers)
   - [2.3 Spatial Streaming Co-Processor (SCP) & Generational Entity Table](#23-spatial-streaming-co-processor-scp--generational-entity-table)
   - [2.4 Spectra-VDP (2D Compositor, Palette/LUT, Fonts, Tiles & 3D Rasterizer)](#24-spectra-vdp-2d-compositor-palettelut-fonts-tiles--3d-rasterizer)
   - [2.5 Lanthorn-PSG Audio Processing Unit (APU)](#25-lanthorn-psg-audio-processing-unit-apu)
   - [2.6 Input & Peripheral Controller](#26-input--peripheral-controller)
   - [2.7 Binary Container & Media Formats (`SCART 1.1`, `.sapp`, `.slib`, `.simg`, `.svid`)](#27-binary-container--media-formats-scart-11-sapp-slib-simg-svid)
   - [2.8 Non-Volatile User Storage (NVRAM)](#28-non-volatile-user-storage-nvram)
3. [Olympus Operating System](#3-olympus-operating-system)
   - [3.1 Kernel Services, Capabilities & Quotas (`sc32-services`)](#31-kernel-services-capabilities--quotas-sc32-services)
   - [3.2 Virtual Filesystem (`sc32-fs`)](#32-virtual-filesystem-sc32-fs)
   - [3.3 Virtual Terminal (`sc32-term`) & Shell (`rom://bin/sh.lua`)](#33-virtual-terminal-sc32-term--shell-rombinshlua)
   - [3.4 Asynchronous Networking & Host Git Bridge](#34-asynchronous-networking--host-git-bridge)
   - [3.5 Process Lifecycle & IPC (`sc32-app`)](#35-process-lifecycle--ipc-sc32-app)
   - [3.6 Olympus Desktop, Configuration & Application Suite](#36-olympus-desktop-configuration--application-suite)
4. [Lua 5.4.6 API Reference](#4-lua-546-api-reference)
   - [4.1 Sandbox, Lifecycle Callbacks & Global Namespaces](#41-sandbox-lifecycle-callbacks--global-namespaces)
   - [4.2 `vdp` (`gfx`) — Graphics, Palette, 2D, Video & 3D Rasterizer](#42-vdp-gfx--graphics-palette-2d-video--3d-rasterizer)
   - [4.3 `input` — Gamepad, Pointer & Modifiers](#43-input--gamepad-pointer--modifiers)
   - [4.4 `audio` — Synth, Sequencer & PCM](#44-audio--synth-sequencer--pcm)
   - [4.5 `fs` — Virtual Filesystem](#45-fs--virtual-filesystem)
   - [4.6 `sys` — System, Memory, Packaging & Clipboard](#46-sys--system-memory-packaging--clipboard)
   - [4.7 `term`, `proc`, `ipc`, `net`, `git`](#47-term-proc-ipc-net-git)
   - [4.8 `world` (`map`), `entity` (`scp`), `storage` (`project`), `memory`, `media`, `dbg`](#48-world-map-entity-scp-storage-project-memory-media-dbg)
   - [4.9 Embedded ROM Libraries (`std.lua` & `ui.lua`)](#49-embedded-rom-libraries-stdlua--uilua)
5. [Development Guide & Verified Implementation Examples](#5-development-guide--verified-implementation-examples)
   - [5.1 Example: 2D Cartridge Game Loop with Interpolated Motion & Audio (`.scart`)](#51-example-2d-cartridge-game-loop-with-interpolated-motion--audio-scart)
   - [5.2 Example: True 3D Textured Scene with Hardware Z-Buffer & Depth Fog (Olympus OS)](#52-example-true-3d-textured-scene-with-hardware-z-buffer--depth-fog-olympus-os)
   - [5.3 Example: Olympus Desktop App (`.sapp`) with `ui.create_window`](#53-example-olympus-desktop-app-sapp-with-uicreate_window)
   - [5.4 Example: Async HTTP Request with Cooperative `task` Coroutine](#54-example-async-http-request-with-cooperative-task-coroutine)
   - [5.5 Example: Cartridge NVRAM Save / Load (`storage.*`)](#55-example-cartridge-nvram-save--load-storage)
   - [5.6 Example: Isolated Background Process & IPC Messaging (`proc.*` / `ipc.*`)](#56-example-isolated-background-process--ipc-messaging-proc--ipc)
   - [5.7 Building, Packaging & Testing (Windows MSVC & `scart` Toolchain)](#57-building-packaging--testing-windows-msvc--scart-toolchain)

---

## 1. System Overview & Architecture

The **Saturnus Cosmos (SC-32)** is a fixed-specification 32-bit virtual workstation and game console implemented across 11 Rust workspace crates (`sc32-core`, `sc32-vdp`, `sc32-apu`, `sc32-input`, `sc32-fs`, `sc32-services`, `sc32-app`, `sc32-term`, `sc32-net`, `sc32-scart`, `sc32-script`) executing guest software inside a metered, sandboxed **Lua 5.4.6** virtual machine. The compiled `sc32` host executable embeds the Lua 5.4.6 runtime, all hardware emulators, and all 74 `rom://` firmware/OS assets, and when built with `--features bundle-tools` also embeds LGPL `ffmpeg`/`ffprobe` and `MinGit` (self-extracted once on first launch); otherwise optional host bridges (`git.*`, `media.*` transcoding) invoke adjacent `tools/` or host-installed `git` and `ffmpeg` binaries when available.

```
+-----------------------------------------------------------------------------------+
|                           SC-32 VIRTUAL WORKSTATION                               |
+-----------------------------------------------------------------------------------+
|  Lua 5.4.6 VM (4 MiB Cart / 30 MiB OS Heap) <---> Spatial Co-Processor (SCP)      |
|  60 Hz Simulation / 60+ Hz Presentation            64 Chunks | 512 Entities (128AI)|
+-----------------------------------------------------------------------------------+
|  32 MiB SysRAM Bus  |  12 MiB Spectra-VDP VRAM  |  Lanthorn-PSG APU (22,050 Hz)   |
|  Plane 1: 240x144   |  Plane 2: 720x432 + Mask  |  Plane 3: 720x432 + Mask        |
|  16-bit Z-Buffers   |  S144 Palette + 23K LUT   |  8 PSG Voices + PCM Ring Buffer |
+-----------------------------------------------------------------------------------+
|  Host Scanout: 720x432 RGBA32 (CPU/GL3.3) | SCART 1.1 (32 MiB) | NVRAM (4 MiB)    |
+-----------------------------------------------------------------------------------+
```

### 1.1 Execution Modes: Cartridge Mode vs Olympus OS Mode

SC-32 boots into one of two distinct runtime environments (`ConsoleState::Running` vs `ConsoleState::OperatingSystem`). Understanding which subsystems are bound in each mode is essential:

| Feature / Subsystem | Cartridge Mode (`.scart`) | Olympus OS Mode (Shell / Desktop / `.sapp`) |
| :--- | :--- | :--- |
| **Boot Loader Function** | `start_game_running()` | `start_operating_system()` |
| **Lua Heap Ceiling** | `4 MiB` (`DEFAULT_LUA_HEAP_LIMIT`) | `30 MiB` (`OS_HEAP_LIMIT`); `proc.spawn` children default to `2 MiB` |
| **Entry Execution** | Top-level chunk of `manifest.entry_point` runs once in `_G` | `rom://lib/std.lua`, `rom://lib/ui.lua`, then `sh.lua` or `desktop.lua` |
| **Main Callbacks** | `sc32_tick(dt, tick)` (`60 Hz`), `sc32_render(alpha)` (`60 Hz+`) | `sh.tick()` + `sc32_tick` / `sc32_render`; Desktop apps use `ui` windows / `task` |
| **`vdp`, `input`, `audio`, `memory`, `entity`, `sys`** | Bound | Bound |
| **`world` / `map` (SCP Chunks)** | **Bound** (with auto-loaded `world_tiles.tile`) | Not bound (`nil`/no-op fallbacks) |
| **`storage` / `project` (NVRAM)** | **Bound** (`4 MiB` per `game_id`) | Not bound (use `fs.*` on `user://` instead) |
| **`fs`, `net`, `term`, `proc`, `ipc`, `git`, `media`, `dbg`** | Not bound (`vfs` is null; `vdp.load_texture` requires VFS) | **Bound** (`rom://`, `ram://`, `user://`, `sys://`) |
| **Sprite Sheet Auto-Load** | `/game/data/sprites/bit_sprites.sprt` or `/data/sprites/bit_sprites.sprt` | Not auto-loaded |
| **Tile Bank Auto-Load** | `/game/data/tiles/world_tiles.tile`, `/data/tiles/world_tiles.tile`, or `TILE` | Not auto-loaded |
| **Fault Behavior** | Runtime error or cycle exhaustion triggers **RSOD Kernel Panic** | Logged to boot log; isolated child VMs transition to `Crashed` |

### 1.2 Host Binary CLI & Runtime Configuration (`sc32`)

```powershell
sc32 [cartridge.scart] [OPTIONS]
```

If no positional `<path>` is provided, `sc32` auto-searches `sanctum.scart`, `../../sanctum.scart`, `<exe_dir>/sanctum.scart`, and `<exe_dir>/../../sanctum.scart`. If no cartridge is found, BIOS boots into Olympus Shell (`rom://bin/sh.lua`) or the configured BIOS boot target.

| CLI Flag | Default | Description |
| :--- | :--- | :--- |
| `<path>` | Auto-search | Positional `.scart` cartridge path (any argument not starting with `--`). |
| `--cpu` | **Active** | Use CPU `VdpCompositor` + OpenGL ES 2.0 `SoftwareBlitter` (`GL_NEAREST`). |
| `--gpu` | Off | Use OpenGL 3.3 Core `GpuVdpCompositor`, `ScpChunkGpuMirror`, and `GpuTileRenderer` (automatically falls back to CPU on GL failure). |
| `--no-vsync` | VSync On | Sets `SwapInterval::DontWait`; paces frames via `target_fps` (`60`). |
| `--bench [secs]` / `--benchmark [secs]` | Off | Runs for `secs` (default `60`), prints JSON `VmHealthSnapshot` to stdout, and exits. |
| `--monitor` / `--system-monitor` | Off | Enables the Host System Monitor overlay at startup. |
| `--no-monitor` | Active | Keeps the Host System Monitor overlay hidden at startup. |
| `--headless` | Off | Runs `Bios::execute_post` with `headless_audio = true`, prints report, and exits without opening a window. |
| `--volume <0.0..1.0>` | `1.0` | Sets clamped host master audio volume. |
| `--mute` | Unmuted | Disables host audio output (`audio_config.enabled = false`). |
| `--port <u16>` | Auto | Loopback network POST check on `127.0.0.1:<port>` (also sets `SANCTUM_NET_PORT`). |
| `--online [host[:port]]` | Off | Online TCP POST check (defaults to `SANCTUM_SERVER_ENDPOINT` or `sanctum.schahn.duckdns.org:3000`; default port `3000`). |
| `--require-online` | Off | Makes `--online` mandatory; halts POST with `ERR_NO_LINK` if unreachable. |

- **Window & Viewport:** Default window is `1440 × 864` (`2×` of `720 × 432`), minimum `720 × 432`. On first focus, `HostRunner` switches to borderless fullscreen on the active monitor. Aspect ratio `5:3` (`720 × 432`) is preserved via centered letterbox/pillarbox scaling. Unfocused windows throttle to `~30 Hz`; occluded windows skip rendering while continuing `~30 Hz` simulation stepping.
- **Screenshots:** Saved as pixel-accurate `720 × 432` 8-bit RGBA PNG (`sc32_<unix_secs>_<millis>.png`) to `$SC32_SCREENSHOTS_DIR` if set, otherwise `<cwd>/user/screenshots/`.
- **Auto Server Supervisor:** If neither `--online` nor `--port` is specified and `server/server.js` or `../../server/server.js` exists, `sc32` spawns `ServerSupervisor` and points loopback POST checks at it.

### 1.3 Host Controls, Hotkeys & Recovery Keys

| Shortcut / Input | Scope | Action |
| :--- | :--- | :--- |
| `[F1]` | Global | Toggle Host Shortcuts Guide overlay (`300` frames / `5 s` at 60 FPS; works in both CPU and `--gpu` modes). |
| `[F3]` | Global | Toggle Host System Monitor telemetry overlay (tick/frame times, cycles, heap, audio, backend, SCP/NVRAM stats). |
| `[F9]` | Global | Capture pixel-accurate `720 × 432` PNG screenshot to `user://screenshots/` (plays `"spark"` chime at `1200 Hz`). |
| `[F11]` / `[Alt+Enter]` | Global | Toggle Borderless Fullscreen. When OS terminal is hidden, `[F11]` also forwards `'f11'` to `ui.handle_key`. |
| `[Ctrl+Alt+R]` | Global | Trigger VM Soft Reboot (returns to POST Stage 0). |
| `L1 + R1 + Select + Start` | Gamepad | Trigger VM Soft Reboot chord. |
| `[Tab]` / `[I]` / `[C]` / `Select` | During POST / Splash / Delay | Enter **BIOS Setup** (`ConsoleState::BiosSetup`). |
| `[Tab]` / `[I]` / `[C]` / `Select` | On POST Halt / RSOD Panic | Enter **BIOS Setup**. |
| `[Enter]` / `[Esc]` / `Start` | On POST Halt / RSOD Panic | Trigger VM Soft Reboot. |
| `[Ctrl+C]` | OS Terminal Visible | Clears line editor, prints `^C`, calls `engine.interrupt()` and `sh.interrupt()` (kills user tasks and pending HTTP/git jobs). |

### 1.4 Host System Requirements

| Component | Minimum (Cartridge Mode & Local Olympus OS) | Recommended (Full Olympus Workstation: 3D, Apollo, Media) |
| :--- | :--- | :--- |
| **OS** | Windows 10/11 (64-bit), Linux (X11/Wayland + ALSA + libudev), or macOS 12+ | Windows 11, modern Linux (Mesa 22+ / NVIDIA / AMD), or macOS 13+ |
| **CPU** | Dual-core 64-bit x86_64 or ARM64, `>= 2.0 GHz` (single-thread 60 Hz / `16.67 ms` step) | Quad-core+ x86_64 or ARM64, `>= 3.0 GHz` boost (software 3D + `ffmpeg` transcoding) |
| **Host RAM** | **256 MiB free** (512 MiB system) — core RSS `~80–160 MiB` (`32 MiB` SysRAM + `~30 MiB` OS Lua heap + GL) | **512 MiB+ free** (1 GiB+ system) — accommodates `user://` workspace apps & `ffmpeg` (`30–120 MiB`) |
| **GPU / OpenGL** | **OpenGL 3.0** / ES 3.0 for CPU mode (`~1.2 MiB` VRAM); **OpenGL 3.3 Core** for `--gpu` (`~4.5 MiB` VRAM, 0× MSAA) | OpenGL 3.3+ / 4.x hardware GPU (`~32 MiB` VRAM headroom) |
| **Audio** | Optional (falls back to headless sink); `cpal` DAC supporting `F32`, `I16`, `I32`, or `U16` | Stereo WASAPI / ALSA / CoreAudio DAC (44.1 / 48 kHz) |
| **Disk Space** | **50 MB free** (`~10.3 MB` standard or `~115.8 MB` bundled release executable + up to `4 MiB` NVRAM/cart) | **500 MB+ free** (unpacked bundled tools `~287 MB` in `%LOCALAPPDATA%\sc32\tools\`, `user://` workspace, Git repos, media cache) |
| **Optional Host Tools** | None required (`--features bundle-tools` self-extracts LGPL `ffmpeg`/`ffprobe` + `MinGit` on first launch; native `.simg`/`.svid`/`.lpsq` need no tools) | `ffmpeg` + `ffprobe` (`media.*`), `git` (`git.*`) — resolved via `SC32_FFMPEG_BIN` / `SC32_GIT_BIN`, `<exe_dir>/tools/`, or `PATH` |

### 1.5 Firmware, 5-Stage POST, BIOS Setup & Kernel Panic (RSOD)

- **Boot Entry & 5-Stage Progressive POST:** `HostRuntime` enters `PostChecking` at Stage `0` (advancing substeps every `4` ticks unless `quick_boot = true`):
  - **Stage 0 — SysRAM (16 substeps):** Verifies the **Cartridge Mode** POST ceiling (`BiosConfig::lua_heap_ceiling <= 8 MiB` (`LUA_HEAP_MAX_CEILING`, default `4 MiB`) and `lua_heap_ceiling + 24 MiB <= 32 MiB`), then pattern-tests 16 × `2 MiB` banks (`0xAA`, `0x55`, address hash, zero-clear). *(Olympus OS Mode allocates its `30 MiB` workstation Lua heap post-boot inside `start_operating_system()` rather than via `BiosConfig`.)*
  - **Stage 1 — Spectra-VDP VRAM (8 substeps):** Probes Planes 1/2/3, verifies resident tile bank, builds `PaletteRemapLut`, verifies `720 × 432 × 4` presentation buffer.
  - **Stage 2 — Lanthorn-PSG APU (3+ substeps):** Skipped (`STANDBY`) in `--headless`; otherwise waits up to `180` ticks for boot chime decay and runs `apu.self_test()`.
  - **Stage 3 — Cartridge Slot (2–3 substeps):** Polls slot, parses header/manifest, and runs `cart.verify_integrity()` if inserted.
  - **Stage 4 — Network Interface (2 substeps):** Checks `None` / `Loopback(port)` (`150 ms` TCP timeout) / `Online` (`1500 ms` timeout; halts with `ERR_NO_LINK` if `--require-online`).
  - **PostDelay:** Waits `post_delay_seconds × 60` ticks (default `5 s` = `300` ticks; `0` if `quick_boot`), then boots according to `BootPriority`: `CartridgeFirst` (default; falls back to `rom://bin/sh.lua`), `ShellFirst` (`rom://bin/sh.lua`), or `DesktopFirst` (`rom://bin/desktop.lua`).
- **BIOS Setup (`user/.bios_setup.json`):** 4 tabs (`DpadLeft`/`DpadRight`, confirm with `ActionA`/`Start`): `SystemSpecs`, `BootOptions` (`boot_priority`, `post_delay_seconds` `0/1/2/3/5`, `quick_boot`), `AudioSettings` (`master_volume_pct` `100/75/50/25/0`), and `ExitAndBoot` (Boot Shell, Boot Desktop, Boot Cartridge, Reboot, Discard).
- **Kernel Panic (RSOD) Fault Codes (`firmware/panic.rs`):**
  - `ERR_LUA_TRAP` (`LuaException`)
  - `ERR_CYCLE_WATCHDOG` (`InstructionBudgetExhausted`)
  - `ERR_HEAP_EXHAUSTED` (`MemoryCeilingExhausted`)
  - `ERR_SUBSYSTEM_FAULT` (`NativeSubsystemFailure`)
  - `ERR_KERNEL_PANIC` (`HostPanic`)

---

## 2. Hardware Specification

### 2.1 Master Clock, Dual-Rate Scheduler & Unified Cycle Metering

| Constant | Module | Exact Value | Notes |
| :--- | :--- | :--- | :--- |
| `MASTER_CLOCK_HZ` | `hw::clock`, `metering` | `36,000,000 Hz` (`36 MHz`) | Master CPU virtual clock |
| `VDP_CLOCK_HZ` / `VDP_CYCLES_PER_TICK` | `sc32-script::metering` | `24,000,000 Hz` / `400,000` | Spectra-VDP 24 MHz co-processor (`800,000` carryover, `1,600,000` init) |
| `SCP_CLOCK_HZ` / `SCP_CYCLES_PER_TICK` | `sc32-script::metering` | `15,000,000 Hz` / `250,000` | Spatial Co-Processor 15 MHz (`500,000` carryover, `1,000,000` init) |
| `DEFAULT_GUEST_TICK_HZ` / `SIMULATION_HZ` | `hw::clock` | `60 Hz` | Simulation tick rate (`sc32_tick`) |
| `SIM_STEP` / `WATCHDOG_HARD_CLAMP` | `hw::clock` | `16,667 µs` | Hard tick clamp (`1/60 s`) |
| `WATCHDOG_SOFT_WARN` | `hw::clock` | `14 ms` | Soft watchdog warning threshold |
| `CYCLES_PER_TICK` | `hw::clock` | `600,000` cycles | Nominal 60 Hz simulation slice (`36 MHz / 60`) |
| `MAX_CYCLE_CARRYOVER` | `hw::clock` | `1,200,000` cycles | 2× 60 Hz slice (host clock accrual cap) |
| `TICK_CYCLE_BUDGET` / `DEFAULT_CARRYOVER_CAP` | `sc32-script::metering` | `2,400,000` / `4,800,000` | VM internal defaults (legacy 15 Hz headroom) |
| `INIT_CYCLE_BUDGET` | `sc32-script::metering` | `2,400,000` cycles | Boot-time script evaluation budget |
| `RENDER_CYCLE_BUDGET` | `sc32-script::metering` | `600,000` cycles | Isolated per-frame `sc32_render(alpha)` budget |
| `HOOK_INSTRUCTION_STEP` | `sc32-script::metering` | `500` instructions | `LUA_MASKCOUNT` hook cadence |
| Max catch-up ticks / frame | `hw::clock` | `5` ticks | Spiral-of-death accumulator clamp (`sim_step * 5`) |

- **Presentation Isolation:** `LuaVm::render(alpha)` saves `(cycle_budget, carryover_cap, budget_exceeded, total_cycles_consumed, vdp_budget, vdp_carryover_cap, total_vdp_cycles_consumed)`, runs `sc32_render(alpha)` with `RENDER_CYCLE_BUDGET = 600,000` (CPU) and `VDP_CYCLES_PER_TICK = 400,000` (VDP) as both the remaining budget and `sys.cycle_info()` cap, and restores the saved simulation budgets afterward.
- **3-Domain Cycle Metering:**
  - **CPU (`36 MHz`):** The Lua VM hook deducts `500` cycles every `500` VM instructions, and `memory.read_block`/`write_block`/`copy` charge `4 + len / 4` CPU cycles.
  - **Spectra-VDP (`24 MHz`):** All `vdp.*` drawing/palette/3D calls and `media.render` video blits charge `charge_vdp_cycles` against the independent `24 MHz` VDP budget (`400,000` cycles/frame) — never consuming the `36 MHz` CPU budget.
  - **SCP (`15 MHz`):** `entity.find_in_radius` and `entity.find_in_rect` charge `charge_scp_cycles` (`16` cycles) against the independent `15 MHz` SCP budget (`250,000` cycles/tick).

| Native API Function(s) | Exact Cycle Cost Formula |
| :--- | :--- |
| `vdp.to_shadow`, `to_highlight`, `to_base`, `tone` (`resolve_color`) | `2` |
| `vdp.get_palette_rgb` | `4` |
| `vdp.fill_rect`, `vdp.fill_rect_dither`, `vdp.clear_rect` | `8 + (max(0, w) * max(0, h)) / 4` |
| `vdp.draw_rect` | `8 + 2 * (max(0, w) + max(0, h))` |
| `vdp.draw_panel` | `12 + (max(0, w) * max(0, h)) / 4` |
| `vdp.draw_glyph` | `8 + (64 * min(scale, 8)^2) / 4` |
| `vdp.draw_sprite` | `16 + max(1, (w * h * min(scale, 16)^2) / 4)` |
| `vdp.draw_image`, `vdp.draw_thumbnail`, `vdp.draw_image_rect` | `16 + (drawn_w * drawn_h) / 4` |
| `vdp.draw_cursor` | `16 + (w * h) / 8` |
| `vdp.convert_image` | `32 + encoded_bytes / 8` |
| `vdp.draw_video_frame` *(when a frame is blitted)* | `32 + (vw * vh) / 16` |
| `vdp.draw_tri` / `draw_tri_tex` / `draw_quad_tex` / `draw_line_z` | `32` / `48` / `80` / `16` |
| `vdp.project_verts` | `8 + 2 * vertex_count` |
| `entity.find_in_radius`, `entity.find_in_rect` | `16` |
| `memory.read_block`, `memory.write_block`, `memory.copy` | `4 + len / 4` |
| `media.render` *(when a video frame is blitted)* | `24 + (max(0, dw) * max(0, dh)) / 32` |
| All other Lua API functions (including scalar `memory.read/write_u8/16/32`, `vdp.draw_text`, `fs.*`, `audio.*`, `input.*`) | `0` native cycles (Lua VM instruction metering still applies) |

### 2.2 Physical Memory Map, Bus Rules & MMIO Registers

#### Top-Level 32-Bit Physical Address Space (`hw/bus/map.rs`)

| Address Range | Partition | Capacity | Access / Privilege |
| :--- | :--- | :--- | :--- |
| `0x0000_0000 .. 0x001F_FFFF` | Kernel / BIOS Reserved SysRAM | `2 MiB` | `KERNEL_RW` (`PrivilegeLevel::Kernel`) |
| `0x0020_0000 .. 0x01FF_FFFF` | Application Working SysRAM | `30 MiB` (`32 MiB` total) | `APPLICATION_RW` (`PrivilegeLevel::Application`) |
| `0x0200_0000 .. 0x02BF_FFFF` | Spectra-VDP VRAM Window | `12 MiB` | `APPLICATION_RW` |
| `0x0300_0000 .. 0x03FF_FFFF` | Hardware MMIO Registers | `16 MiB` | `APPLICATION_RW` (per-register R/W) |
| `0x0400_0000 .. 0x05FF_FFFF` | SCART 1.1 Cartridge ROM Window | `32 MiB` max | `APPLICATION_RO` |
| `0x0600_0000 .. 0x063F_FFFF` | NVRAM Persistent Save Window | `4 MiB` max | `SYSTEM_RW` (`PrivilegeLevel::System`) |
| `0xFF00_0000 .. 0xFFFF_FFFF` | Firmware / BIOS ROM Window | `16 MiB` | `KERNEL_RO` (reads `0xFF`) |

Unmapped gaps (`0x02C0_0000..0x02FF_FFFF` and `0x0640_0000..0xFEFF_FFFF`) fault with `MemoryFault::UnmappedAddress`.

#### VRAM Bus Sub-Regions (`0x0200_0000 .. 0x02BF_FFFF`)
- `0x0200_0000` (`34,560 B`): `VRAM_PLANE1_FRONT` | `0x0200_8700` (`34,560 B`): `VRAM_PLANE1_BACK` (ends `0x0201_0DFF`)
- `0x0202_0000` (`311,040 B`): `VRAM_PLANE2_INDICES` | `0x0206_BF40` (`38,880 B`): `VRAM_PLANE2_MASK` (ends `0x0207_571F`)
- `0x0208_0000` (`311,040 B`): `VRAM_PLANE3_INDICES` | `0x020C_BF40` (`38,880 B`): `VRAM_PLANE3_MASK` (ends `0x020D_571F`)
- `0x020E_0000` (`1,048,576 B` = `1 MiB`): `VRAM_TILE_BANK` (ends `0x021D_FFFF`; bus dispatch addresses `tile_id = off / 256, pixel = off % 256`)

#### Hardware MMIO Registers (`0x0300_0000`, `256 B` per subsystem)

| Subsystem Base | Offset | Register | Size / Access | Semantics |
| :--- | :--- | :--- | :--- | :--- |
| **SYS** `0x0300_0000` | `0x00` / `0x04` / `0x08` / `0x0C` | `CYCLE_COUNT` / `CYCLE_BUDGET` / `TICK_COUNT` / `SIM_HZ` | `u32` R | Telemetry (note: MMIO compat budget/Hz report `2_400_000` / `15`) |
| **SYS** `0x0300_0000` | `0x10` | `REG_SYS_RESET` | `u32` W | Writing `0xDEAD_DEAD` requests soft reset |
| **VDP** `0x0300_0100` | `0x00`..`0x02`, `0x03` | `PLANE{1,2,3}_OPACITY` (`0..15`), `ACTIVE_PLANE` (`1..3`) | `u8` RW | Presentation plane controls |
| **VDP** `0x0300_0100` | `0x04` / `0x08`, `0x0C` / `0x0E` | `CAM_X` / `CAM_Y` (`i32` RW), `SHAKE_X` / `SHAKE_Y` (`i16` R) | RW / R | Camera & active shake offsets |
| **VDP** `0x0300_0100` | `0x10` / `0x12` | `STATUS` (bit 0 VBlank), `SCANLINE` (`0..431` active, `432..524` blank) | `u16` R | Bus dispatch reports `1` / `432` |
| **APU** `0x0300_0200` | `0x00`..`0x02`, `0x04` | `MASTER` / `SFX` / `MUSIC` volume (`0..100` RW), `ACTIVE_VOICES` (R bitmask) | `u8` | Audio mixer registers |
| **INPUT** `0x0300_0300` | `0x00` / `0x02`, `0x04` / `0x06`, `0x08` | `P0_BUTTONS` / `P1_BUTTONS` (`u16` R), `PTR_X` / `PTR_Y` (`i16` R), `PTR_DOWN` (`u8` R) | R | `PTR_DOWN`: bit 0 L, bit 1 R, bit 2 M |
| **SCP** `0x0300_0400` | `0x00` / `0x04` / `0x08` | `ACTIVE_ENTITIES` / `MAX_ENTITIES` (`512`) / `RESIDENT_CHUNKS` | `u32` R | Co-processor counters |

#### Bus Rules, SystemRam Allocator & Lua Heap Ceilings
- **Endianness & Alignment:** Little-endian. `Byte` (1 B) unaligned; `HalfWord` (2 B) requires `addr & 1 == 0`; `Word` (4 B) requires `addr & 3 == 0`. Fault check order: `MisalignedAccess` → `UnmappedAddress` → `ReadOnlyViolation` → `PrivilegeViolation`.
- **Lua `memory.*` Bridge:** Scoped strictly to Application Working SysRAM (`0x0020_0000 .. 0x01FF_FFFF`). `memory.allocate(size)` uses a 4-byte-aligned allocator (`(size + 3) & !3`) with a coalescing free-list; `memory.free(handle)` marks the record inactive (double-free errors) and returns the block to the free-list, rewinding `heap_bump` when the top block is freed.
- **Lua Heap Ceilings & GC:** Enforced by custom C allocator (`sc32_lua_alloc`, triggering `LUA_ERRMEM` on breach) with Lua 5.4 Generational GC (`minormul = 15`, `majormul = 25`):
  - **Cartridge Mode VM:** `4 MiB` (`DEFAULT_LUA_HEAP_LIMIT = 4,194,304 B`; validated during POST Stage 0 up to `8 MiB`)
  - **Olympus OS Workstation VM:** `30 MiB` (`OS_HEAP_LIMIT = 31,457,280 B`; allocated post-boot by `start_operating_system()` rather than the Cartridge POST check)
  - **Isolated Child VM (`proc.spawn`):** default `2 MiB` (minimum `256 KiB`)

### 2.3 Spatial Streaming Co-Processor (SCP) & Generational Entity Table

- **Chunk Cache:** Up to `64` resident chunks (`MAX_RESIDENT_CHUNKS = 64`), each `16 × 16` tiles (`256` tiles; `TILE_SIZE = 12 px`, `CHUNK_PIXELS = 192 px`). Default `stream_radius = 2` (clamped `1..=3` in `world.set_focus`, streaming `3×3` to `7×7` chunks).
- **`MapChunk` Binary Layout (`1,544 bytes`, SoA):**
  - `cx: i32`, `cy: i32`
  - `ground: [u16; 256]` (layer `0`)
  - `overlay: [u16; 256]` (layer `1`)
  - `collision: [u8; 256]` (bit `0x01` = solid; unloaded chunks report `is_solid() == true`)
  - `height: [u8; 256]` (unloaded chunks report `0`)
- **6-Stage Lifecycle (`ChunkStage`):** `"unloaded"`, `"queued"`, `"loading"`, `"ready"`, `"resident"`, `"evicting"`. Background worker thread `"sc32-streaming-coprocessor"` loads queued chunks asynchronously; staging commits occur deterministically at `commit_tick_boundary(tick)`.
- **Deterministic Eviction Policy (when resident count `>= 64`):**
  1. Furthest Chebyshev distance `max(|cx - fcx|, |cy - fcy|)` from focus chunk
  2. Smallest `last_accessed_tick` (LRU)
  3. Smallest `insertion_seq` (FIFO)
  4. Lexicographically smallest `(cx, cy)`
- **Generational Entity Table:**
  - Capacity: `512` total entity slots (`MAX_ENTITIES = 512`), `128` AI slots (`MAX_AI_ENTITIES = 128`).
  - Handle encoding: `{ id: u16, gen: u16 }` packed into 32 bits as `packed = (id << 16) | gen`. Generation starts at `1` and increments on despawn (skipping `0`). Stale handles fail `is_valid()` and return `nil`/`false`.
  - Record fields: `kind: u16`, `is_ai: bool`, `persistent: bool`, `x: f32`, `y: f32`, `vx: f32`, `vy: f32`, `health: i16`, `max_health: i16`, `chunk_coord: (i32, i32)`.
  - Chunk eviction despawns non-persistent entities in the evicted chunk while preserving `persistent == true` entities.
  - Spatial queries (`find_in_radius`, `find_in_rect`) use per-chunk spatial buckets when the query spans `<= 25` chunks, falling back to a 512-slot scan for larger regions.

### 2.4 Spectra-VDP (2D Compositor, Palette/LUT, Fonts, Tiles & 3D Rasterizer)

All VRAM planes store **8-bit S144 palette indices (`0..143`)**. Index `0` is an opaque Slate color — transparency on Planes 2 and 3 is carried exclusively by a dedicated **1-bit LSB-first opacity mask** (`1 = opaque`, `0 = transparent`).

#### VRAM Surfaces & Z-Buffers

| Surface | Dimensions | Format & Buffering | Exact Size |
| :--- | :--- | :--- | :--- |
| **Plane 1** (`WorldPlane`) | `240 × 144` (3× upscaled) | 8-bit S144, unmasked, Double-Buffered (`front` + `back`), init `40` | `69,120 B` (`67.5 KiB`) |
| **Plane 2** (`DetailPlane`) | `720 × 432` | 8-bit S144 (`311,040 B`) + 1-bit mask (`38,880 B`), Double-Buffered (`front` + `back`) | `699,840 B` (`~683.4 KiB` total; `349,920 B` / buf) |
| **Plane 3** (`InterfacePlane`) | `720 × 432` | 8-bit S144 + 1-bit mask, Immediate single-buffered (`buffer` sampled directly) | `349,920 B` (`~341.7 KiB`) |
| **Plane 1 Z-Buffer** | `240 × 144` | `u16` monotonic depth (cleared to `0xFFFF` / `65535`) | `69,120 B` (`67.5 KiB`) |
| **Plane 2 Z-Buffer** | `720 × 432` | `u16` monotonic depth (cleared to `0xFFFF` / `65535`) | `622,080 B` (`607.5 KiB`) |
| **Resident Tile Bank** | Up to `2,048` tiles (`12×12` def or `16×16`) | 8-bit S144 + 1-bit mask (`tile 0` = empty void) | Up to `~324 KiB` (`12×12`) or `~576 KiB` (`16×16`); `1 MiB` bus window |
| **S144 Palette & Remap LUTs** | `144` RGB + `23,328` LUT entries | `S144_PALETTE` (`432 B`) + `PaletteRemapLut` (`7,776 B`) + `ExtendedPaletteRemapLut` (`23,328 B`) | `31,536 B` (`~30.8 KiB`) |
| **3D Resident Textures** | Dynamic 1-based slots | S144 indices + optional 1-bit mask | Dynamic heap/VRAM headroom (within `12 MiB` VRAM architecture) |
| **Host Scanout Buffer** | `720 × 432` | RGBA32 (`alpha = 255`) | `1,244,160 B` (`~1.19 MiB`) |

#### S48 / S144 Palette & Remapping LUT
- **Three Tone Tiers (`144` colors total):**
  - `0..47` **Base Tier** (`TONE_BASE = 0`) — authorable S48 baseline.
  - `48..95` **Shadow Tier** (`TONE_SHADOW = 1`) — cool atmospheric shadow shift (`(idx % 48) + 48`).
  - `96..143` **Highlight Tier** (`TONE_HIGHLIGHT = 2`) — warm radiance shift (`(idx % 48) + 96`).
- **Base S48 Groups (`0..47`):**
  - `0..3` Slate (`#171A24`..`#606B70`) | `4..7` Stone (`#302B2A`..`#81735E`) | `8..11` Earth (`#382E2A`..`#9A7956`) | `12..15` Moss (`#293B32`..`#82916A`)
  - `16..19` Crimson (`#682D3B`..`#F18476`) | `20..23` Amber (`#78412F`..`#F4B65E`) | `24..27` Verdant (`#315B3C`..`#A0D783`) | `28..31` Azure (`#245D68`..`#9ADBD0`)
  - `32..35` Arcane (`#303B68`..`#C0C8EB`) | `36..39` Rose (`#783B56`..`#F1B6C7`)
  - `40..47` Neutrals: `40` `COLOR_VOID_BLACK` (`#0D0E12`), `41` Deep Charcoal (`#252831`), `42` Gunmetal (`#3A3E46`), `43` Stone Gray (`#62666D`), `44` Silver Gray (`#92969A`), `45` Pale Slate (`#C1C3BE`), `46` Warm Parchment (`#E5DFC9`), `47` White (`#FFF8E8`).
- **Special Indices:** `40` (`COLOR_VOID_BLACK`) is the default Plane 1 clear/fade backdrop. `88` (`Shadow Void Black`, `#050609`) is the universal pitch-black LUT Band `0` target and image letterbox fill. `143` (`Highlight White`, `#FFFFFF`) is pure white.
- **`ExtendedPaletteRemapLut` (`144 × 9 × 6 × 3 = 23,328 bytes`):**
  - **9 Brightness Bands (`0..8`):** `[0.0, 0.20, 0.38, 0.56, 0.75, 1.00, 1.25, 1.50, 1.80]`. Band `0` always resolves to `88`; Band `5` with Neutral tint / strength `0` is identity.
  - **6 Tint Categories (`0..5`):** `Neutral`, `Warm`, `Red`, `Green`, `Cool`, `Arcane`.
  - **3 Tint Strengths (`0..2`):** `None (0.0)`, `Subtle (0.5)`, `Strong (1.0)`.
  - Nearest S144 match uses weighted RGB distance `2·Δr² + 4·Δg² + 3·Δb²`.

#### World-Anchored 4×4 Bayer Dithering & Built-In Fonts
- **4×4 Bayer Matrix (`BAYER_4X4_INT`):** `[[0,8,2,10],[12,4,14,6],[3,11,1,9],[15,7,13,5]]`.
  - Opacity `0..15`: `0` = invisible, `15` = solid, `1..14` covers pixel when `opacity > BAYER_4X4_INT[y % 4][x % 4]`.
  - World-anchored queries use Euclidean modulo (`rem_euclid(4)`) so dither patterns never swim during camera movement.
- **Built-In VDP Fonts (`font.rs`):** Two `8 × 8` 1-bit bitmap fonts (`1,024 B` each, 128 glyphs covering printable ASCII `32..126` plus custom icons at `1..8`, `11..15`):
  - `FontStyle::Bios` (`"bios"`, default) — classic 8×8 bitmap font.
  - `FontStyle::Ui` (`"ui"`, `"sans"`, `"crisp"`) — crisp 1 px sans-serif overrides for digits, letters, and punctuation.
  - *Implementation notes:* `vdp.draw_text` currently clamps `pal_idx` to S48 base indices `0..47` (values `>= 48` fall back to `47`); use `vdp.draw_glyph` for S144 indices `0..143`.

#### 5-Layer Compositor Pipeline & Presentation Effects
Each presented frame runs `VdpMemory::swap_all()` (copying `Plane 1 back → front` and `Plane 2 back → front`; Plane 3 is immediate) followed by:
1. **Screen Shake:** Adds deterministic 33.3 ms LCG shake offset (decaying linearly) to camera coordinates.
2. **Plane 1 Lighting (`240 × 144`):** Applies world-anchored Bayer illumination dither (`spread = 0.15`) and resolves through `ExtendedPaletteRemapLut`.
3. **3× Upscale & Layer Stack (`720 × 432`):**
   - **Plane 1** (3× integer nearest) with `plane_opacity[0]` (uncovered pixels fall back to `40`).
   - **Plane 2** (`front`, where mask = 1) with `plane_opacity[1]`.
   - **Plane 3** (`buffer`, where mask = 1) with `plane_opacity[2]`.
4. **Transitions / Wipes:** `HorizontalWipe`, `VerticalWipe`, or `MaskedDissolve` (16×16 procedural mask), filling masked regions with `global_fade_color` (progresses from fully masked at `t = 0` to fully revealed at `t = 1`).
5. **Global Fade:** `global_fade_level` (`0..15`) dithers `global_fade_color` (`0..47`, default `40`) over the full frame, then maps indices through `S144_PALETTE` to RGBA32.
- **Easing Curves:** `"linear"` (`t`), `"ease_in"` / `"easein"` (`t²`), `"ease_out"` / `"easeout"` (`t(2 - t)`), `"smooth"` (`t²(3 - 2t)`).

#### Hardware 3D Rasterizer (`sc32-vdp::raster3d`)
- **Depth Encoding:** Camera-space `z` (clamped `>= 0.01`) encodes monotonically to `u16` via:
  $$\text{depth}_{16}(z) = \left\lfloor \frac{\max(z, 0.01)}{\max(z, 0.01) + 16.0} \times 65534 \right\rfloor \in [0, 65534]$$
  Z-buffers clear to `0xFFFF` (`65535`); depth test passes strictly when `z16 < zbuf[idx]`.
- **Winding & Back-Face Culling (`cull_ccw`):** Uses screen-space edge function `(cx - ax)(by - ay) - (cy - ay)(bx - ax)` (`+x` right, `+y` down). Degenerate triangles (`|area| < 1e-4`) are skipped. When `cull_ccw = true`, triangles with `area < 0` (screen-space **CW**) are culled and triangles with `area > 0` (screen-space **CCW**, matching front-facing right-handed Y-up geometry projected with `sy = half_h - cy * focal / cz`) are kept.
- **Perspective & UVs:** `draw_tri_tex` / `draw_quad_tex` interpolate `1/z`, `u/z`, `v/z` at pixel centers `(px + 0.5, py + 0.5)`. UV `(0, 0)` is top-left, `(1, 1)` is bottom-right. 1-bit texture mask bits of `0` discard the pixel without updating the Z-buffer.
- **Depth Fog:** When `z_end > z_start` and `z > z_start`, computes `t = clamp((z - z_start)/(z_end - z_start), 0, 1)` and attenuates `shade_band` by `round(t * band)` down toward Band `0` (`88`, pitch black).
- **`project_verts` Transform:** Takes a 1-based 16-element **row-major** `mat4` (affine top 3 rows `m[1..12]` applied; row 4 ignored) and flat `{x, y, z, ...}` array; projects `cz >= near_z` to `sx = half_w + cx * (focal / cz)`, `sy = half_h - cy * (focal / cz)` (vertices with `cz < near_z` emit `sx = 0, sy = 0, cz`).
- **Plane 1 vs Plane 2 3D Rendering Mechanics:**
  - **Plane 1 (`240×144`, unmasked):** Renders into `plane1_world.back` using `z_plane1` (`240×144`), then swaps `back → front` on scanout (`3×` upscaled and subject to Plane 1 ambient lighting). Default `vdp.project_verts` parameters (`half_w = 120, half_h = 72, focal = 160`) target Plane 1.
  - **Plane 2 (`720×432`, 1-bit masked):** Renders into `plane2_detail.back` using `z_plane2` (`720×432`), then swaps `back → front` on scanout. Every Z-passing pixel (including `draw_tri`, `draw_tri_tex`, `draw_quad_tex`, and `draw_line_z`) sets both `indices[y * 720 + x]` and the 1-bit LSB-first opacity mask (`mask[pi >> 3] |= 1 << (pi & 7)`). Calling `vdp.clear_rect(0, 0, 720, 432, 2)` clears Plane 2's mask to `0` (transparent) so Plane 1 shows through behind 3D geometry. When projecting for Plane 2, pass `half_w = 360, half_h = 216` (and e.g. `focal = 480`) to `vdp.project_verts`.
  - **Plane 3 (`720×432`, UI):** Has **no** Z-buffer — if `plane` is omitted while `vdp.get_target_plane()` is `3` (the default), 3D calls route to **Plane 2** (`back`). Always pass `plane = 1` or `2` explicitly when mixing 3D and UI.
  - **Opacity on 3D primitives:** Keep `opacity = 15` for solid 3D geometry (the 3D surface plotter compares `BayerDither::sample_offset` `[-0.5, +0.4375]` against `opacity / 15.0`, so `opacity >= 8` renders 100% solid and `opacity == 0` still plots 50% of pixels).

### 2.5 Lanthorn-PSG Audio Processing Unit (APU)

- **Sample Rate & Format:** `22,050 Hz` (`SAMPLE_RATE = 22050.0`, `NYQUIST_FREQ = 11,025 Hz`), internal stereo `f32` mixed to interleaved 16-bit signed stereo (`i16`). Host output bridges via a cache-line-padded lock-free `4,096`-frame SPSC ring buffer (`~186 ms`, target latency `551` frames / `~25 ms`) with batched consumer atomics and an adaptive linear resampler (`±0.05%` drift compensation) supporting `F32`, `I16`, `I32`, and `U16` DACs.
- **8 Identical Dual-Oscillator PSG Voices (`NUM_VOICES = 8`):**
  - **Voices `0..5` (6 channels):** Music / Sequencer (`music_volume`, paused by `audio.pause_music()`).
  - **Voices `6..7` (2 channels):** SFX (`sfx_volume`) with priority-aware voice stealing (`priority: 0..255`; prefers idle voice `6` then `7`, steals lower priority or alternates round-robin on tie; rejects if lower priority than both active voices).
  - **6 Waveforms (`WaveType`):** `Sine`, `Triangle`, `Sawtooth`, `Square` (duty `0.1..0.9`, default `0.5`), `Noise` (16-bit Galois LFSR, seed `0xACE1`, tap `0xB400`), `MetallicNoise` (15-bit LFSR feedback `bit0 ^ bit6`).
  - **Per-Patch Synthesis Features (`Patch`):** Optional dual-oscillator `wave_type_2` + `mix`, `AdsrEnvelope` (`attack`, `decay`, `sustain_level`, `release`, min `1 ms`), `PitchSweep`, `LfoSettings` (vibrato + tremolo), `RingMod`, `saturation` (`tanh` overdrive `> 1.0`), and `bit_depth` quantization (`< 16`).
- **Stereo Echo & Master Limiter:** `ECHO_BUFFER_SIZE = 11,025` stereo frames (`0.5 s`; default delay `5,512` frames `~0.25 s`, feedback `0.25`). Master bus applies soft-knee `tanh` limiting above `|sample| > 0.85`.
- **Dedicated PCM Streaming Ring Buffer (Separate from the 8 PSG Voices):**
  - Capacity: `PCM_RING_BUFFER_SIZE = 16,384` stereo frames (`~743 ms` at `22,050 Hz` / `~1.48 s` at `11,025 Hz`), mixed additively after echo and scaled by `pcm_volume`.
  - Accepts `11,025 Hz` stereo (`f32`, unsigned `u8` with `128` silence, or signed `i16 LE` — 2:1 linearly upsampled) and native `22,050 Hz` stereo (`i16 LE`).
- **5 Built-In Standard SFX Patches (`audio.play_sfx`):**
  - `"hit"` (Melee Strike), `"crit"` (Critical Cleave), `"player_hurt"` (Player Hurt), `"spark"` (Arcane Spark), `"potion"` (Potion Chime).
- **`.lpsq` Sequencer Binary Format (`sc32-apu/src/lpsq/`):**
  - **Header (`32 B`, LE):** magic `b"LPSQ"`, `version = 0x0100`, `ticks_per_second` (def `60`), `voice_count` (def `6`), `preset_count` (`<= 64`), `event_count` (`<= 65,536`), `loop_start_tick`, `loop_end_tick`, `total_ticks`, 8 B reserved.
  - **Presets (`17 + name_len B`):** id, name (`<= 16 B`), primary/secondary wave, mix, duty, ADSR (ms / 0..100), saturation, bit depth, vibrato.
  - **Events (`delta_ticks: u16`, `tag: u8`, payload):** `0x01` `NoteOn`, `0x02` `NoteOff`, `0x03` `SetVolume`, `0x04` `SetPan`, `0x06` `SetTempo`, `0xFD` `LoopMarker`, `0xFF` `EndOfTrack`.

### 2.6 Input & Peripheral Controller

- **4 Virtual Gamepads (`MAX_PLAYERS = 4`, indices `0..3`):** Latched at `60 Hz` with **SOCD neutral cancellation** (`UP+DOWN` cancels both; `LEFT+RIGHT` cancels both) and **sub-frame pulse latching** (brief taps shorter than `16.67 ms` are preserved in `latched_press_mask` / `latched_release_mask`).

| Virtual Button | Bitmask | Index | Lua Tokens (case-insensitive) | Host Keyboard (P0) | Gamepad (`gilrs`) |
| :--- | :--- | :---: | :--- | :--- | :--- |
| `DpadUp` | `0x0001` | `0` | `"UP"`, `"DPAD_UP"` | `ArrowUp`, `W` | `DPadUp`, `LeftStickY > 0.5` |
| `DpadDown` | `0x0002` | `1` | `"DOWN"`, `"DPAD_DOWN"` | `ArrowDown`, `S` | `DPadDown`, `LeftStickY < -0.5` |
| `DpadLeft` | `0x0004` | `2` | `"LEFT"`, `"DPAD_LEFT"` | `ArrowLeft`, `A` | `DPadLeft`, `LeftStickX < -0.5` |
| `DpadRight` | `0x0008` | `3` | `"RIGHT"`, `"DPAD_RIGHT"` | `ArrowRight`, `D` | `DPadRight`, `LeftStickX > 0.5` |
| `ActionA` | `0x0010` | `4` | `"A"`, `"ACTION_A"` | `Space` (+ Left Mouse) | `South` |
| `ActionB` | `0x0020` | `5` | `"B"`, `"ACTION_B"` | `Left/Right Shift` (+ Right Mouse) | `East` |
| `ActionX` | `0x0040` | `6` | `"X"`, `"ACTION_X"` | `1` | `West` |
| `ActionY` | `0x0080` | `7` | `"Y"`, `"ACTION_Y"` | `2` | `North` |
| `ButtonL1` | `0x0100` | `8` | `"L1"`, `"LB"`, `"BUTTON_L1"` | `3` | `LeftTrigger`, `LeftTrigger2` |
| `ButtonR1` | `0x0200` | `9` | `"R1"`, `"RB"`, `"BUTTON_R1"` | `4` | `RightTrigger`, `RightTrigger2` |
| `Start` | `0x0400` | `10` | `"START"` | `Enter`, `NumpadEnter`, `Escape` | `Start` |
| `Select` | `0x0800` | `11` | `"SELECT"` | `Tab`, `I`, `C` | `Select`, `Mode` |

- **Pointer & Modifiers:** Clamped screen coordinates `0..719 × 0..431` (`world = camera + screen / 3`), 3 mouse buttons (`0`/`"LEFT"`/`"L"`/`"PRIMARY"`, `1`/`"RIGHT"`/`"R"`/`"SECONDARY"`, `2`/`"MIDDLE"`/`"M"`), accumulated wheel `(dx, dy)` cleared each tick, and **3 keyboard modifiers** (`ctrl`, `shift`, `alt` — `super` is not tracked).

### 2.7 Binary Container & Media Formats (`SCART 1.1`, `.sapp`, `.slib`, `.simg`, `.svid`)

#### SCART 1.1 / `.sapp` / `.slib` Container (`sc32-scart`)
Little-endian archive up to **`32 MiB`** total (`MAX_SECTION_COUNT = 4,096`, `MAX_SECTION_DECOMPRESSED_SIZE = 16 MiB`):
- **Header (`64 B` at `0x00`):** `magic` (`b"SCAR"`, `b"SAPP"`, or `b"SLIB"`), `format_version = 0x0101`, `header_size = 64`, `directory_offset: u64`, `auth_offset: u64`, `auth_reserved_size = 1024`, `package_flags: u32`, `32 B` reserved.
- **Manifest (`296 B` at `0x40`):** `game_id` (`32 B`), `title` (`64 B`), `author` (`64 B`), `version` (`16 B`), `entry_point` (`64 B`), `section_count: u32`, `flags: u32`, `48 B` reserved.
- **Section Payloads (`0x168..`):** Canonical ASCII-sorted normalized paths (leading `/`, no `..`, no duplicates).
- **Section Directory Entry (`66 + path_len B`):** FourCC `section_type`, `flags: u16`, `compression: u16` (`0 = None`, `1 = Zstd` level 3; bomb guard rejects `decompressed_size > stored_size * 250` when `stored_size > 1024`), `file_offset: u64`, `stored_size: u64`, `decompressed_size: u64`, `section_hash: [u8; 32]` (SHA-256 of stored bytes), `path_len: u16`, UTF-8 `virtual_path`.
  - **FourCC Tags:** `BMET` (`BiosMeta` — up to `16 KiB`, includes `64×64` 4bpp RGB444 artwork), `LSRC` (Lua source), `LUAB` (Lua bytecode), `SPRT` (6bpp sprite sheet), `TILE` (tile bank), `MAPP` (map chunk), `LPSQ` (sequencer track), `SFXX` (SFX), `PALT` (palette), `FONT` (font), `DATA` (generic), or `Custom([u8; 4])`.
- **Auth Record (`1,024 B` at `auth_offset`):** `magic = b"AUTH"`, `record_version = 0x0101`, `flags: u16`, `game_id` (`32 B`), `content_hash` (`32 B` SHA-256), `publisher_public_key` (`32 B` Ed25519), `publisher_signature` (`64 B` Ed25519 over the `104 B` canonical prefix), `856 B` reserved. *(Security note: `Cartridge::verify_integrity()` validates `SCAR` magic, per-section SHA-256 digests, and Zstd bounds for data integrity, but neither the BIOS boot loader nor `scart verify` cryptographically verifies `content_hash` or the Ed25519 `publisher_signature` — publisher authentication is currently reserved in the format.)*

#### `.simg` Image & `.svid` Video Formats
- **`.simg` (`16 B` header LE):** `b"SIMG"`, `version = 1`, `target_plane` (`1` or `2`), `width: u16`, `height: u16`, `flags` (`bit 0 = MASKED`, `bit 1 = ZSTD`), `5 B` reserved; payload is `indices[w*h]` + optional `mask[(w*h+7)/8]` (optionally Zstd-compressed).
- **`.svid` (`34 B` header LE):** `b"SVID"`, `version` (`1..5`), `width: u16` (`1..4096`), `height: u16` (`1..4096`), `fps: u8` (`>=1`), `audio_sample_rate: u16`, `audio_channels: u8`, `total_frames: u32`, `audio_format: u8` (`0=U8`, `1=I16`, `2=ImaAdpcm`, `3=Ogg`), `audio_blob_offset: u64`, `audio_blob_len: u64`. Per-frame chunks: `frame_type` (`0=I`, `1=XOR P`, `2=MC P/YCbCr420 v5`, `3=Skip`), `audio_len: u16`, `video_len: u32` (`<= 16 MiB`), PCM bytes, Zstd video bytes.

#### `scart` CLI Tool Subcommands (`cargo run -p sc32-scart --bin scart -- <cmd>`)
1. `inspect <path.scart>` — Dump header, manifest, and section table.
2. `verify <path.scart>` — Validate `SCAR` magic, section SHA-256 digests, and Zstd decompression bounds.
3. `pack --project <dir> --out <game.scart> [--manifest <manifest.toml>]` or `pack --out <path.scart> --title <t> [--entry <e>] <files...>` — Build a `.scart` cartridge.
4. `pack-sapp <file.lua | dir> <out.sapp>` — Build a `.sapp` package (reads `/manifest.lua` if present).
5. `convert-spritesheet <in.png> <out.sprt> [--tile-w 16] [--tile-h 16] [--prefix name]` — Quantize PNG sheet to 6bpp `SPRT`.
6. `convert-tilebank <in.png> <out.tbnk> [--tile-size 16]` — Quantize PNG tiles (`12` or `16`) to `TILE`.
7. `convert-image <in.png> <out.simg> [--plane 1|2] [--width w] [--height h] [--mode fit|cover|stretch|clip|tile] [--no-dither] [--no-compress]` — Convert PNG to `.simg`.
8. `convert-midi <track.mid> <out.lpsq> [--ticks-per-second 60]` — Convert MIDI to `.lpsq`.
9. `import-video <in.mp4> <out.svid> [--width 240] [--height 135] [--fps 30] [--rate 22050] [--no-dither] [--ffmpeg <bin>]` — Transcode video via `ffmpeg` to `.svid`.
10. `upgrade <v1.scart> [--out <v1_1.scart>]` — Upgrade legacy v1 cartridge to SCART 1.1.

### 2.8 Non-Volatile User Storage (NVRAM)

- **Quota & Slots:** `4 MiB` (`4,194,304 B`) total per sanitized `manifest.game_id` (default `"sc32_game"`), across `256` slots (`0..255`). Max single payload is `4,194,252 B` (`4 MiB - 52 B` header).
- **Host Storage Path:** `$SC32_SAVE_DIR/<game_id>/slot_<N>.sav`, or platform default (`%APPDATA%\sc32\saves` on Windows, `~/Library/Application Support/sc32/saves` on macOS, `$XDG_DATA_HOME/sc32/saves` or `~/.local/share/sc32/saves` on Linux).
- **`S32S` Container (`52 B` header LE):** `b"S32S"` (`0x00`), `version = 1` (`0x04`), reserved `u16` (`0x06`), Unix timestamp `u64` (`0x08`), `payload_len: u32` (`0x10`), SHA-256 of payload (`0x14..0x34`), followed by raw payload bytes.
- **Atomicity:** Writes to `slot_<N>.sav.tmp` → `sync_all()` → atomic `rename` to `slot_<N>.sav` (+ directory sync on Unix). Orphaned `.tmp` files are pruned on initialization.

---

## 3. Olympus Operating System

### 3.1 Kernel Services, Capabilities & Quotas (`sc32-services`)

- **Identifiers:** Every client/process owns a **`ClientId(u32)`** (`1` = `system.desktop`, `1..99` reserved for kernel, `100+` allocated to spawned apps) and acquires monotonic `ServiceHandle(u32)` handles via `ServiceRegistry` (which initializes/shuts down services in topological dependency order and automatically revokes all handles and quotas on termination or crash).
- **Capabilities (`Capability` — 8 variants):** `FsRead`, `FsWrite`, `NetConnect`, `NetListen`, `AudioDirect`, `GfxDirect`, `RawHardware`, `ProcessSpawn`.
- **Quota Profiles:**

| Profile | Memory | Storage | Open Handles | Capabilities |
| :--- | :---: | :---: | :---: | :--- |
| `ResourceQuota::default()` | `4 MiB` | `16 MiB` | `64` | `FsRead`, `FsWrite` (`1 MB/s` net cap field) |
| `AppManifest::default_cartridge` | `8 MiB` | `4 MiB` | `32` | `FsRead`, `FsWrite`, `AudioDirect`, `GfxDirect` |
| `proc.spawn` default child | `2 MiB` (min `256 KiB`) | `4 MiB` | `64` | `FsRead`, `FsWrite` (`800,000` cycles/tick, min `50,000`) |
| `AppManifest::system_app` (`system.desktop`) | `30 MiB` | `64 MiB` | `256` | All except `RawHardware` (`2,400,000` cycles/tick) |
| `ResourceQuota::system_unrestricted()` | Unlimited | Unlimited | Unlimited | All 8 |

- **Async I/O Service (`async_io`):** Worker-thread pool capped at `32` pending requests per client, `128` total active requests, draining up to `256` completed results per tick deterministically with strict client ownership checks.

### 3.2 Virtual Filesystem (`sc32-fs`)

- **Path Normalization (`VirtualPath::parse`):** Accepts `scheme://path` or `scheme:/path`, lowercases scheme, converts `\` to `/`, strips leading `/` and `.`, and **strictly rejects any `..` segment or NUL byte with `VfsError::InvalidPath`** (the shell resolves `..` in Lua before invoking VFS). Host-backed drives canonicalize every component and reject symlink escapes.
- **`VfsError` Variants:** `NotFound`, `AccessDenied`, `AlreadyExists`, `NotADirectory`, `IsADirectory`, `InvalidPath`, `UnmountedScheme`, `ReadOnly`, `QuotaExceeded`, `IoError`.

| Drive | Backend | Access | Mapping & Notes |
| :--- | :--- | :--- | :--- |
| `rom://` | `RomBackend` | Read-Only | Compile-time embedded firmware (`etc/`, `lib/`, `bin/`, `apps/`, `doc/`, `cursors/`, `icons/`, `wallpapers/` — 74 embedded files) |
| `sys://` | `HostDirectoryBackend` | Read-Only | `<working_dir>/system/` |
| `user://` | `HostDirectoryBackend` | Read/Write | `<working_dir>/user/` (`Desktop/`, `apps/`, `downloads/`, `screenshots/`, `.config/`, `.trash/`) |
| `ram://` | `RamBackend` | Read/Write | Volatile in-memory scratch disk (used by image transcode cache `ram://.cache/images/`; bounded by client storage quota) |

*(Note: `cart://` is reserved in scheme-completion/unpack syntax, but no `CartridgeBackend` is currently mounted in `VfsManager`; Cartridge Mode accesses `.scart` sections through the cartridge loader directly.)*

### 3.3 Virtual Terminal (`sc32-term`) & Shell (`rom://bin/sh.lua`)

- **Terminal Modes (`term.set_mode`):**
  - `"80x25"` / `"standard"` (default): `80 × 25` grid (`8 × 16` cells, centered at `x = 40, y = 16`, `640 × 400` on Plane 3).
  - `"90x27"` / `"workstation"`: `90 × 27` grid (`8 × 16` cells, full-screen `720 × 432` on Plane 3).
- **Buffers & Line Editor:** `500`-line scrollback (`PageUp`/`PageDown` scroll by `rows / 2`), `100`-entry deduplicated history (`Up`/`Down`), 4-column tab stops, `Left`/`Right`/`Home`/`End`/`Backspace`/`Delete`, `Tab` VFS-aware command & path completion, `Ctrl+L` clear/redraw, `Ctrl+C` interrupt.
- **ANSI CSI Escape Support (`ESC [`):**
  - Cursor: `A`, `B`, `C`, `D`, `H`/`f` (CUP), `G` (CHA), `s`/`u` (save/restore), `?25h`/`?25l` (cursor visibility).
  - Erase: `0J`/`1J`/`2J`/`3J`, `0K`/`1K`/`2K`.
  - SGR (`m`): `0` reset, `1`/`22` bold, `4`/`24` underline, `7`/`27` inverse, `38;5;N`/`48;5;N` (S48 `N % 48`), `39`/`49` default FG (`47`) / BG (`0`).
  - Standard S48 SGR mapping: FG `30..37` → `[0, 20, 18, 22, 17, 21, 19, 47]`; BG `40..47` → `[0, 4, 2, 6, 1, 5, 3, 46]`; Bright `90..97` / `100..107` → `[8, 28, 26, 30, 25, 29, 27, 47]`.
- **Shell Syntax (`rom://bin/sh.lua`):**
  - `#` full-line comments, `'...'` literal quotes, `"..."` quotes with `\n`, `\t`, `\<char>`, `$VAR` / `${VAR}` expansion, unquoted `\` escapes, `|` pipelines, `>` overwrite / `>>` append redirection, `&&` conditional chaining, 1-level aliases (`cls=clear`, `dir=ls`), scheme shorthands (`cd rom`, `cd user`), `user://.sh_history` persistence, and `user://.shrc` startup script.
  - Unrecognized commands resolve via `cwd` then `PATH` (`user://bin;user://apps;sys://bin;sys://apps;rom://bin;rom://apps`) for `.sapp` or `.lua`.
- **All 48 Shell Built-In Commands:**
  - **System & Process (21):** `help [cmd]`, `hotkeys`, `ver`, `uptime`, `mounts`, `drives` (alias), `tasks`, `ps`, `spawn <path> [id]`, `suspend <id>`, `resume <id>`, `restart <id>`, `kill <app_id|task_#>`, `clear`, `env`, `export [K=V ...]`, `unset <VAR ...>`, `alias [k=v|k]`, `history`, `reboot`, `exit`.
  - **Filesystem & Text (15):** `pwd`, `cd [path]`, `ls [-l] [path]`, `stat <path>`, `cat [file...]`, `head [-n N|-N] [file]`, `tail [-n N|-N] [file]`, `grep [-i] <pat> [file]`, `echo [text...]`, `touch <file>`, `mkdir [-p] <path>`, `rmdir [-r|-rf] <path>`, `rm [-r|-rf|-fr] <path>`, `cp <src> <dst>`, `mv <src> <dst>`.
  - **Apps, Converters & Network (12):** `run <script.lua|app.sapp> [args...]`, `fetch <url>`, `edit <file>`, `sysmon`, `player [file]`, `play [file]` (alias), `imgconv <src> <dst> [--plane 1|2] [--mode ...] [--no-dither] [--no-compress]`, `vidconv <src> <dst.svid> [--width 240] [--height 135] [--fps 20] [--rate 22050] [--audio adpcm|ogg|pcm] [--no-dither]`, `audconv <src> <dst> [--rate 22050] [--tps 60]`, `git <cmd> [args...]`, `desktop`, `pack <file.lua|dir> [out.sapp] [title]`.
  - *(Note: `diag` appears in `help` text, but has no registered command handler in `cmds_sys.lua`.)*

### 3.4 Asynchronous Networking & Host Git Bridge

- **`sc32-net`:**
  - **DNS:** Synchronous `net.resolve` with `300 s` TTL cache (`Capability::NetConnect`).
  - **HTTP/HTTPS (`ureq`):** Async via `AsyncIoService`, default timeout `10,000 ms` (`timeout_ticks = ceil(timeout_ms * 60 / 1000)` = `600` ticks at `60 Hz`), max `5` redirects, `16 MiB` response body cap (`MAX_HTTP_BODY_BYTES`), non-2xx responses return normally with `status`. Charset transcoding (UTF-8 / ISO-8859-1 / Windows-1252) exposed via `net.transcode`.
  - **UDP:** Non-blocking sockets (`4,096 B` receive buffer). Ephemeral bind (`*:0`) requires `NetConnect`; explicit ports require `NetListen`.
  - **TCP:** Implemented in Rust `sc32-net`, intentionally **not** exposed to Lua `net.*`.
- **Host Git Bridge (`git.*`):** Resolves `git` via `SC32_GIT_BIN` / `GIT_PATH`, `<exe_dir>` / `<exe_dir>/tools/mingit/cmd/git` (including the `--features bundle-tools` first-launch cache), `PATH`, or standard install paths, and confines execution to host-backed drives (`user://` RW; `sys://` RO allowing only read-only subcommands: `blame`, `cat-file`, `describe`, `diff`, `help`, `log`, `ls-files`, `ls-tree`, `rev-parse`, `shortlog`, `show`, `status`, `version`, single-arg `branch`). Isolates with `GIT_CEILING_DIRECTORIES`, `GIT_TERMINAL_PROMPT=0`, `GIT_PAGER=cat`, `GIT_EDITOR=true`, `-c color.ui=never`, and supplies fallback identity `SC-32 User <user@sc32.workstation>` when unconfigured. `git.spawn` auto-injects `--progress` for `clone`/`fetch`/`pull`/`push`.

### 3.5 Process Lifecycle & IPC (`sc32-app`)

- **States (`AppState`):** `Unloaded`, `Loaded`, `Running`, `Suspended`, `Terminated(exit_code)`, `Crashed(reason)`.
  - Legal transitions: `Unloaded → Loaded|Running`; `Loaded → Running|Terminated|Crashed`; `Running ↔ Suspended`; `Running|Suspended → Terminated|Crashed`; `Terminated|Crashed → Loaded|Running` (re-launch).
- **App IDs:** Normalized ASCII lowercase `[a-z0-9_.-]`, non-empty, no `".."`. `"system.desktop"` is protected from overwrite or termination via `proc.*`.
- **Child VM Scheduler:** Round-robin across running non-system `AppContext`s. `MAX_AUTO_RESTARTS = 3` when `restart_on_crash = true`. On exit/crash, `"system.desktop"` receives an IPC notification with topic `"proc.exited"` or `"proc.crashed"`.
- **IPC Mailboxes (`sc32-services::ipc`):** Addressed by normalized **app ID string** (e.g., `"system.desktop"`), NOT numeric PID. FIFO queue with `MAX_MAILBOX_DEPTH = 128` messages, `MAX_IPC_PAYLOAD_BYTES = 64 KiB`, topic length `1..128` bytes.

### 3.6 Olympus Desktop, Configuration & Application Suite

#### Embedded `.sapp` Applications & `.slib` Libraries (`rom://`)

| App / Library | Package Path | Manifest `id` | Role |
| :--- | :--- | :--- | :--- |
| **Olympus Desktop** | `rom://apps/desktop.sapp` | `system.desktop` | Top panel (`Applications`, `Places`, `System`), 4 virtual workspaces, volume/clock/sysmon widgets, wallpaper, `.link` icons |
| **Hermes Files** | `rom://apps/files.sapp` | `system.files` | File manager (auto-refresh, multi-select, copy/cut/paste, drag-move, trash/restore, properties, Open Terminal Here) |
| **Hephaestus Terminal** | `rom://apps/terminal.sapp` | `system.terminal` | Multi-tab windowed terminal defaulting to `user://`, tab completion |
| **Clio Editor** | `rom://apps/edit.sapp` | `system.edit` | Code/text editor with syntax highlighting, `dbg.*` coroutine debugger, `.sapp` packer |
| **Iris Studio** | `rom://apps/iris.sapp` | `system.iris` | Pixel art, sprite & frame-animation studio (`.simg` / `.png` export) |
| **Helios Viewer** | `rom://apps/imgview.sapp` | `system.imgview` | Standalone image & `.simg` viewer (zoom/pan, sibling nav, convert, set wallpaper, trash) |
| **Apollo Browser** | `rom://apps/browser.sapp` | `system.browser` | Multi-tab retro browser (DuckDuckGo, `wiki://` Wikipedia reader, multi-source Photo Search: Web Photos/Openverse/NASA/Commons/Archive, Readability, offline HTML+asset saving) |
| **Orpheus Player** | `rom://apps/player.sapp` | `system.player` | `.svid`/ffmpeg video, `.wav`/`.mp3`/`.ogg` audio, `.lpsq`/`.mid` music player |
| **Argus Monitor** | `rom://apps/sysmon.sapp` | `system.sysmon` | Process/task manager, 2×2 hardware telemetry (`CPU 36 MHz`, `VDP 24 MHz`, `SCP 15 MHz` EMA-smoothed; instantaneous `Memory 32 MiB`), top-bar widget config |
| **Athena Settings** | `rom://apps/settings.sapp` | `system.settings` | Display, font, audio, input, and wallpaper settings |
| **Pythagoras Calc** | `rom://apps/calc.sapp` | `system.calc` | Desktop calculator |
| **Pulsar Pong** | `rom://apps/pong.sapp` | `system.pong` | Arcade cyber-synth Pong game (with embedded `/icon.simg` & `rom://icons/pong.simg`) |
| **Standard Library** | `rom://lib/std.slib` | `system.lib.std` | Packed copy of `rom://lib/std.lua` |
| **UI Framework** | `rom://lib/ui.slib` | `system.lib.ui` | Packed copy of `rom://lib/ui.lua` |

#### Desktop Shortcuts, `.link` Format & `user://.config/*`
- **Active UI Keybindings (`ui/input.lua`):** `Ctrl+1`..`Ctrl+4` (switch workspace), `F11` (toggle window fullscreen), `Esc` (dismiss alert / menu / taskview / context menu / fullscreen / blur text input), text-input editing (`Ctrl+A/C/X/V`, `Shift+Arrows`, `Home`/`End`).
- **Desktop `.link` Format (`user://Desktop/*.link`):** Plain `key=value` lines:
  ```ini
  name=My App
  target=user://apps/my_app.sapp
  kind=app
  ```
  (`kind`: `link`, `app`, `browser`, `term`, `folder`, `file`).
- **Configuration Files (`user://.config/`):** `wallpaper.path`, `wallpaper.mode` (`cover|fit|tile|stretch|clip`), `desktop_icons.pos`, `desktop_seeded_v6`, `trash.meta`, `font.mode` (`ui|bios`), `clock.cfg`, `audio.cfg`, `input.cfg`, `topbar_sysmon.cfg`, `files.show_hidden`, `files.view_mode`, `bookmarks.txt`, `browser_history.txt`, `apollo_weather.json`.

---

## 4. Lua 5.4.6 API Reference

### 4.1 Sandbox, Lifecycle Callbacks & Global Namespaces

- **Lua Engine:** Lua **5.4.6** (`LUA_COMPAT_5_3`). Chunk loader enforces **text chunks only** (`mode = "t"`; binary bytecode is rejected).
- **Enabled Standard Libraries:** `base`, `coroutine`, `table`, `string`, `math`, `utf8`.
- **Disabled / Removed:** `io`, `os`, `package`, `debug`, `dofile`, `loadfile` are `nil` (not compiled into the VM). In Olympus OS, `require` is provided by `rom://lib/std.lua` and gated debugging by `dbg.*`.
- **`print(text)` Caveat:** Global `print` is bound directly to `term.print`, which outputs **only its first string/number argument** (it does not concatenate multiple arguments with tabs like stock Lua `print`). Use `print("a " .. tostring(b))`.
- **Exact Lifecycle Callbacks Invoked by `LuaVm`:**
  1. **Top-level chunk:** Executed once when the cartridge/script loads.
  2. **`sc32_tick(dt, tick)`:** Invoked at `60 Hz` (`dt` in seconds, `tick` integer counter).
  3. **`sc32_render(alpha)`:** Invoked at `60 Hz+` presentation rate (`alpha` interpolation factor `[0.0, 1.0]`) with an isolated `600,000`-cycle budget.
  4. **`sh.tick()`:** Invoked every tick in Olympus OS mode when global `sh.tick` is a function (drives `task.tick()`).
  *(Note: `init()`, `update()`, and `render()` are **not** called by `LuaVm` — always define `sc32_tick` and `sc32_render`.)*
- **Global Namespaces & Aliases:**
  - `vdp` = `gfx` = `sc32.vdp` = `sc32.gfx`
  - `input` = `sc32.input` | `audio` = `sc32.audio` *(no `sfx` alias)*
  - `world` = `map` = `sc32.world` = `sc32.map`
  - `entity` = `scp` = `sc32.entity` = `sc32.scp`
  - `storage` = `project` = `sc32.storage` = `sc32.project`
  - `memory` = `sc32.memory` | `fs` = `sc32.fs` | `sys` = `sc32.sys` | `term` = `sc32.term`
  - `proc` = `sc32.proc` | `ipc` = `sc32.ipc` | `net` = `sc32.net` | `git` = `sc32.git` | `media` = `sc32.media` | `dbg` = `sc32.dbg`
  - Legacy top-level helpers also aliased directly on `sc32.*`: `get_cycles_remaining`, `get_memory_used`, `button_down`, `pointer_pos`, `draw_text`, `set_font`, `get_font`, `fill_rect`, `fill_rect_dither`, `draw_rect`, `clear_rect`, `draw_panel`, `set_clip`, `clear_clip`, `draw_sprite`, `draw_image`, `draw_thumbnail`, `draw_image_rect`, `draw_cursor`, `save_image`, `convert_image`.

### 4.2 `vdp` (`gfx`) — Graphics, Palette, 2D, Video & 3D Rasterizer

**Constants:** `vdp.S48_PALETTE_SIZE = 48`, `vdp.S144_PALETTE_SIZE = 144`, `vdp.TONE_BASE = 0`, `vdp.TONE_SHADOW = 1`, `vdp.TONE_HIGHLIGHT = 2`.
*(All pixel coordinates are 0-based. Optional `[plane]` defaults to `vdp.get_target_plane()`, initially `3`.)*

#### Palette
| Function | Signature & Defaults | Returns |
| :--- | :--- | :--- |
| `vdp.to_shadow` | `(pal_idx)` | `int` (`48..95`) |
| `vdp.to_highlight` | `(pal_idx)` | `int` (`96..143`) |
| `vdp.to_base` | `(pal_idx)` | `int` (`0..47`) |
| `vdp.tone` / `vdp.resolve_color` | `(pal_idx, [tier = 0])` — `tier`: `0`/`"base"`, `1`/`"shadow"`, `2`/`"highlight"` | `int` (`0..143`) |
| `vdp.get_palette_rgb` | `(pal_idx)` — modulo `144` | `r, g, b` (`0..255`) |

#### 2D Shapes, Text & Clipping
| Function | Signature & Defaults | Notes |
| :--- | :--- | :--- |
| `vdp.fill_rect` | `(x, y, w, h, pal_idx, [plane])` | `pal_idx` `0..143`; supports Planes 1, 2, 3 |
| `vdp.fill_rect_dither` | `(x, y, w, h, pal_idx, [opacity = 8], [plane])` | `opacity` `0..15`; masked Planes 2, 3 only |
| `vdp.draw_rect` | `(x, y, w, h, pal_idx, [plane])` | 1 px outline; supports Planes 1, 2, 3 |
| `vdp.clear_rect` | `(x, y, w, h, [plane])` | Plane 1 fills `40`; Planes 2/3 clear mask + index `0` |
| `vdp.draw_panel` | `(x, y, w, h, border_idx, bg_idx, [plane])` | Masked Planes 2, 3 only; `0..143` |
| `vdp.draw_text` | `(text, x, y, scale, [pal_idx = 47], [plane], [font])` | `scale >= 1`; `pal_idx` `0..47` (`>=48` falls back to `47`); `font`: `"ui"`/`"sans"`/`"crisp"` else `"bios"`; Planes 2, 3 only |
| `vdp.draw_glyph` | `(ascii, x, y, scale, pal_idx, [plane])` | `ascii % 128`, `scale >= 1`, `pal_idx` `0..143`; Planes 2, 3 only |
| `vdp.set_font` / `vdp.get_font` | `set_font(name)` / `get_font() -> "ui"\|"bios"` | `"ui"`/`"sans"`/`"crisp"` → UI, else BIOS |
| `vdp.set_clip` / `vdp.clear_clip` | `set_clip(x, y, w, h, [plane])` / `clear_clip([plane])` | Clamped to `720×432`; masked Planes 2, 3 only |

#### Sprites, Images & Video
Valid fit `mode` strings: `"fit"` (default for images), `"cover"`/`"fill"`/`"crop"` (default for thumbnails), `"stretch"`, `"clip"`/`"center"`, `"tile"`/`"repeat"`. Supported inputs: `.simg`, `.png`, `.gif`, `.jpg`, `.jpeg`.

| Function | Signature & Defaults | Returns |
| :--- | :--- | :--- |
| `vdp.draw_sprite` | `(name, x, y, scale, [opacity = 15], [plane])` | none (`scale` `1..16`, `opacity` `0..15`, Planes 2/3) |
| `vdp.draw_image` | `(path, [x = 0], [y = 0], [plane], [mode = "fit"], [dither = true])` | `true` or `(false, err)` *(note: `x, y` ignored; blits full plane by `mode`)* |
| `vdp.draw_thumbnail` | `(path, x, y, w, h, [plane], [mode = "cover"])` | `true` or `(false, err)` (`w: 8..360`, `h: 8..240`, Planes 2/3) |
| `vdp.draw_image_rect` | `(path, vx, vy, vw, vh, [plane], [zoom_pct = 0], [pan_x = 0], [pan_y = 0])` | `(true, img_w, img_h)` or `(false, err)` (`zoom_pct <= 0` fits; `>0` scales `0.1..8.0×`) |
| `vdp.draw_cursor` | `(path, x, y, [plane = 3])` | `true` or `(false, err)` (`.simg` only, cached) |
| `vdp.save_image` | `(path, [plane])` | `true` or `(false, err)` (writes RGBA8 PNG via VFS) |
| `vdp.convert_image` | `(src, dst, [plane = 2], [mode = "fit"], [dither = true], [compress = true])` | `true` or `(false, err)` (writes `.simg` or `.png`) |
| `vdp.get_video_info` | `(path)` | `{ width, height, fps, total_frames, audio_rate, channels, audio_format, duration_ms }` or `(nil, err)` |
| `vdp.draw_video_frame` | `(path, [x = 0], [y = 0], [plane = 2], [push_audio = true])` | `bool` (`true` if frame drawn, `false` on EOF/error; auto-rewinds on EOF) |
| `vdp.close_video` | `(path)` | none |

#### Planes, Camera & Presentation
| Function | Signature & Defaults | Returns / Notes |
| :--- | :--- | :--- |
| `vdp.set_target_plane` / `get_target_plane` | `(plane)` / `() -> int` | Accepts `1..3` (default `3`) |
| `vdp.set_plane1_pixel` / `get_plane1_pixel` | `(x, y, pal_idx)` / `(x, y) -> int\|nil` | `0 <= x < 240`, `0 <= y < 144` |
| `vdp.clear_plane1` | `([pal_idx = 40])` | Fills Plane 1 back buffer |
| `vdp.set_camera` / `get_camera` | `(x, y)` / `() -> x, y` | Also aliased on `world` / `map` |
| `vdp.set_opacity` | `(target, opacity)` | `target`: plane int, sprite string, or table (`name`/`id`/`plane`; updates `target.opacity`) |
| `vdp.set_plane_opacity` / `get_plane_opacity` | `(plane, opacity)` / `(plane) -> int` | `opacity` `0..15`; setter cancels active plane fade |
| `vdp.fade_plane` | `(plane, from, to, ms, [easing="linear"])` **or** `(plane, { from=0, to=15, duration=1000, easing="linear" })` | Time-based plane opacity animation |
| `vdp.fade_sprite` / `get_sprite_opacity` | `(name_or_tbl, from, to, ms, [easing])` or `(name_or_tbl, opts)` / `(name_or_tbl) -> int` | Default sprite opacity `15` |
| `vdp.set_global_fade` / `get_global_fade` | `(level, [color=40])` or `({ opacity=15, color=40 })` / `() -> int` | `color` clamped to S48 `0..47` else `40` |
| `vdp.fade_screen` | `(from, to, ms, [easing="linear"], [color=40])` **or** `({ from, to, duration, easing, color })` | Global screen fade animation |
| `vdp.shake_screen` | `(intensity, ms)` **or** `({ intensity=4, duration=500 })` | `intensity >= 1`, `duration >= 1` |
| `vdp.transition` | `(name, [opts_table])` | `name`: `"wipe_h"`/`"horizontal_wipe"`, `"wipe_v"`/`"vertical_wipe"`, else dissolve. **`opts_table` ONLY:** `{ duration=1000, direction="in"\|"out", easing="linear" }` |
| `vdp.start_wipe` | `(horizontal: bool, forward: bool, duration_ms, [easing="linear"])` | 4 **positional** arguments |
| `vdp.cancel_transition` / `is_animating` | `()` / `() -> bool` | Cancel or query active presentation animations |
| `vdp.reset_presentation` | `()` | Resets opacities/fades/shake/transition/target plane `3` and clears Planes 2 & 3 (keeps camera) |

#### Hardware 3D & Z-Buffer
> **Plane Warning:** Only Plane `1` (`240×144`) and Plane `2` (`720×432`) have Z-buffers. Plane `3` has **no** Z-buffer; if `[plane]` is omitted while `vdp.get_target_plane()` is `3` (default), 3D calls route to Plane `2`'s back buffer. Pass `plane = 1` or `2` explicitly.

| Function | Signature & Defaults | Returns / Notes |
| :--- | :--- | :--- |
| `vdp.clear_zbuffer` | `([plane])` | `1`, `2`, or `nil` (clears both to `65535`) |
| `vdp.set_ztest` | `([enabled = true], [plane])` | `1`, `2`, or `nil` (both) |
| `vdp.set_depth_fog` / `clear_depth_fog` | `([z_start = 10.0], [z_end = 200.0])` / `()` | `z_end <= z_start` disables fog |
| `vdp.load_texture` | `(path)` | `tex_id: int (>=1)` or `(nil, err)` (requires VFS — Olympus OS mode) |
| `vdp.free_texture` | `(tex_id)` | `bool` |
| `vdp.draw_tri` | `(x0,y0,z0, x1,y1,z1, x2,y2,z2, pal_idx, [band=5], [plane], [opacity=15], [cull_ccw=false])` | `pal_idx: 0..143`, `band: 0..8`; pass `plane = 1` or `2` |
| `vdp.draw_tri_tex` | `(x0,y0,z0,u0,v0, x1,y1,z1,u1,v1, x2,y2,z2,u2,v2, tex_id, [band=5], [plane], [opacity=15], [wrap_uv=false], [cull_ccw=false])` | Perspective-correct textured triangle with 1-bit mask cutout; pass `plane = 1` or `2` |
| `vdp.draw_quad_tex` | `(x0,y0,z0, x1,y1,z1, x2,y2,z2, x3,y3,z3, tex_id, [band=5], [plane], [opacity=15], [wrap_uv=false], [cull_ccw=false])` | 2 triangles `(0,1,2)` & `(0,2,3)` with UVs `(0,0),(1,0),(1,1),(0,1)`; pass `plane = 1` or `2` |
| `vdp.draw_line_z` | `(x0,y0,z0, x1,y1,z1, pal_idx, [band=5], [plane])` | Integer endpoints, float `z`, `1/z` depth-tested; pass `plane = 1` or `2` |
| `vdp.project_verts` | `(mat4, verts_flat, [half_w=120], [half_h=72], [focal=160], [near_z=0.1])` | `{ sx0, sy0, cz0, ... }` (defaults target Plane 1 `240×144`; pass `360, 216, 480` for Plane 2 `720×432`) |

### 4.3 `input` — Gamepad, Pointer & Modifiers

| Function | Aliases | Signature & Defaults | Returns |
| :--- | :--- | :--- | :--- |
| `input.button_down` | `sc32.button_down` | `(btn = "A", player = 0)` | `bool` (`player` clamped `0..3`) |
| `input.button_pressed` | `input.button_just_pressed` | `(btn = "A", player = 0)` | `bool` (rising edge / latched tap) |
| `input.button_released` | `input.button_just_released` | `(btn = "A", player = 0)` | `bool` (falling edge / latched release) |
| `input.pointer_pos` | `sc32.pointer_pos` | `(player = 0)` | `x, y` (`0..719`, `0..431`) |
| `input.pointer_down` | — | `(mb = "LEFT")` | `bool` (always reads Player 0) |
| `input.pointer_pressed` | `input.pointer_just_pressed` | `(mb = "LEFT")` | `bool` (Player 0 rising edge) |
| `input.pointer_released` | `input.pointer_just_released` | `(mb = "LEFT")` | `bool` (Player 0 falling edge) |
| `input.pointer_wheel` | — | `()` | `dx, dy` (Player 0 wheel delta) |
| `input.modifiers` | — | `()` | `{ ctrl: bool, shift: bool, alt: bool }` |
| `input.modifier_down` | — | `(name)` | `bool` (`"ctrl"`/`"control"`, `"shift"`, `"alt"`) |

### 4.4 `audio` — Synth, Sequencer & PCM

Volume setters accept `0.0..1.0` **or** `0..100` (values `> 1.0` are automatically divided by `100.0`). `play`, `play_sfx`, `play_music` enforce `Capability::AudioDirect`.

| Function | Signature & Defaults | Returns / Notes |
| :--- | :--- | :--- |
| `audio.play` | `(src, ...)` | `bool` — routes `.lpsq` to `play_music`, otherwise `play_sfx` |
| `audio.play_sfx` | `(name, [freq = nil], [vol = 1.0], [pan = 0.0], [priority = 0])` | `bool` — built-ins: `"hit"`, `"crit"`, `"player_hurt"`, `"spark"`, `"potion"` |
| `audio.play_note` | `(channel, patch_name, note_str, [duration = 0.2], [vol = 1.0], [pan = 0.0])` | none — `note_str` e.g. `"C-4"`, `"A#3"` |
| `audio.play_music` | `(path, [loop = true])` | `bool` — loads `.lpsq` from cartridge virtual files or VFS |
| `audio.stop_music` / `pause_music` / `resume_music` / `is_music_playing` | `()` | `is_music_playing() -> bool` |
| `audio.push_pcm` | `(bytes, [fmt = "u8"])` | `bool` — binary-safe; `"i16"` → 11 kHz stereo `i16 LE`, else 11 kHz stereo `u8` |
| `audio.clear_pcm` / `pcm_buffered` / `is_pcm_active` | `()` | `pcm_buffered() -> int` (frames), `is_pcm_active() -> bool` |
| `audio.set_master_volume` / `get_master_volume` | `(vol)` / `() -> number` | Also `music`, `sfx`, `pcm` getter/setter pairs |
| `audio.set_muted` / `is_muted` | `(muted)` / `() -> bool` | Master mute toggle |

### 4.5 `fs` — Virtual Filesystem

Available in Olympus OS mode (binary-safe `read`/`write`/`append`). Enforces `FsRead`/`FsWrite` and storage quotas.

| Function | Signature & Defaults | Returns |
| :--- | :--- | :--- |
| `fs.read` | `(path)` | `bytes: string` or `(nil, err)` |
| `fs.write` / `fs.append` | `(path, [data = ""])` | `true` or `(nil, err)` |
| `fs.delete` | `(path)` | `true` or `(nil, err)` (files only) |
| `fs.exists` | `(path)` | `bool` |
| `fs.list` | `(path)` | `{ { name, is_dir, size }, ... }` or `(nil, err)` |
| `fs.mkdir` | `(path, [parents = false])` | `true` or `(nil, err)` |
| `fs.rmdir` | `(path, [recursive = false])` | `true` or `(nil, err)` |
| `fs.copy` | `(src, dst)` | `true` or `(nil, err)` (recursive for dirs) |
| `fs.move` / `fs.rename` | `(src, dst)` | `true` or `(nil, err)` (fast atomic rename on same host mount) |
| `fs.stat` | `(path)` | `{ size, is_dir, readonly }` or `(nil, err)` |
| `fs.mounts` | `()` | `string[]` (e.g., `{"ram", "rom", "sys", "user"}`) |

### 4.6 `sys` — System, Memory, Packaging & Clipboard

| Function | Signature & Defaults | Returns / Notes |
| :--- | :--- | :--- |
| `sys.version` / `arch` / `platform` | `()` | `"1.0.0"` / `"sc32-vm"` / `"olympus"` |
| `sys.uptime` / `tick` / `client_id` | `()` | `sim_time_ms: number` / `tick: int` / `client_id: int` |
| `sys.time` | `()` | `epoch_secs: number, { year, month, day, hour, min, sec }` (UTC) |
| `sys.exit` / `sys.reboot` | `([code = 0])` / `()` | `reboot` requires `Capability::ProcessSpawn` |
| `sys.cycles_remaining` / `vdp_cycles_remaining` / `scp_cycles_remaining` | `()` | `int` — remaining cycles in active CPU (`36 MHz`), VDP (`24 MHz`), or SCP (`15 MHz`) budget |
| `sys.cycle_info` | `()` | `{ cpu_remaining, cpu_cap, cpu_total, vdp_remaining, vdp_cap, vdp_total, scp_remaining, scp_cap, scp_total }` |
| `sys.memory_used` / `memory_limit` / `gc` | `()` | `int` (`gc` runs full collection and returns new `memory_used`) |
| `sys.memory_info` | `()` | `{ heap_used, heap_peak, heap_limit, sysram_total, sysram_app_total, sysram_used }` |
| `sys.unpack_sapp` / `sys.unpack_slib` | `(vfs_path, [section_name])` | `data: string` or `(nil, err)` (default: `manifest.entry_point` or `"/main.lua"`) |
| `sys.pack_sapp` | `(src_path, [out_path], [opts])` | `(true, { path, bytes, sections, entry, title })` or `(nil, err)` (`opts`: `{ id, title, author, version, entry }`; default out: `user://apps/<stem>.sapp`) |
| `sys.sapp_info` | `(path)` | `{ id, title, author, version, entry, description, has_icon }` or `(nil, err)` |
| `sys.get_clipboard` / `set_clipboard` | `()` / `(text)` | `string` / `bool` |

### 4.7 `term`, `proc`, `ipc`, `net`, `git`

- **`term`:** `write(s)`, `print(s)`, `clear()`, `clear_line()`, `set_cursor(col, row)`, `get_cursor() -> col, row`, `get_size() -> cols, rows`, `set_cursor_visible(bool)`, `set_color(fg, bg)`, `set_prompt(s)`, `get_prompt() -> s`, `print_prompt()`, `set_cwd(s)`, `get_cwd() -> s`, `set_mode("80x25"|"standard"|"90x27"|"workstation") -> bool`, `read_line() -> string|nil`, `has_input() -> bool`, `render()`, `set_visible(bool)`, `is_visible() -> bool`.
- **`proc`:**
  - `proc.self() -> { id, client_id, state, mem_used, mem_limit, cycles_total, ticks }`
  - `proc.list() -> { { id, name, client_id, state, mem_used, mem_limit, storage_used, storage_limit, cycles_total, cycles_last_tick, ticks, crash_count, background, is_system }, ... }`
  - `proc.spawn(path, [opts]) -> app_id | (nil, err)` — requires `ProcessSpawn`; `opts`: `{ id, name, mem_limit, storage_limit, cycle_quota, restart_on_crash, background, capabilities }`. Capability tokens: `"FsRead"`/`"fs_read"`, `"FsWrite"`/`"fs_write"`, `"NetConnect"`/`"net_connect"`, `"NetListen"`/`"net_listen"`, `"AudioDirect"`/`"audio"`, `"GfxDirect"`/`"gfx"`, `"RawHardware"`/`"raw"`, `"ProcessSpawn"`/`"proc"`.
  - `proc.suspend(app_id)`, `proc.resume(app_id)`, `proc.terminate(app_id, [exit_code = 0])`, `proc.restart(app_id)` → `true | (nil, err)`.
- **`ipc`:**
  - `ipc.send(target_app_id, topic, [payload = ""]) -> msg_id | (nil, err)`
  - `ipc.recv() -> { id, from, from_client, topic, payload, timestamp } | nil`
  - `ipc.pending() -> int`
- **`net`:**
  - `net.resolve(host) -> ip_list | (nil, err)`
  - `net.http_get(url, [timeout_ms = 10000], [headers]) -> req_id | (nil, err)`
  - `net.http_post(url, [body = ""], [timeout_ms = 10000], [headers]) -> req_id | (nil, err)`
  - `net.poll(req_id) -> status, [resp_or_err]` — `status`: `"pending"`, `"completed"` (`resp = { status, status_text, url, body, headers }`), `"failed"`, `"timed_out"`, `"cancelled"`.
  - `net.cancel(req_id) -> true | (nil, err)`
  - `net.udp_bind([addr = "0.0.0.0:0"]) -> sock_id | (nil, err)`, `net.udp_send(sock_id, target, [data]) -> bytes | (nil, err)`, `net.udp_recv(sock_id) -> (data, sender) | nil`, `net.udp_close(sock_id) -> true | nil | (nil, err)`
  - `net.transcode(bytes, [charset]) -> utf8_string`
- **`git`:**
  - `git.is_available() -> bool, version_or_err`
  - `git.exec(cwd, [args], [stdin]) -> ok, stdout, stderr, exit_code` (`args`: string or `string[]`)
  - `git.spawn(cwd, [args], [stdin]) -> job_id | (nil, err)`
  - `git.poll(job_id) -> status ("running"|"completed"|"failed"), stdout_chunk, stderr_chunk, progress_str|nil, exit_code|nil`
  - `git.cancel(job_id) -> bool`

### 4.8 `world` (`map`), `entity` (`scp`), `storage` (`project`), `memory`, `media`, `dbg`

- **`world` / `map` (Cartridge Mode):**
  - `set_focus(wx, wy, [radius = 2])`, `is_resident(cx, cy) -> bool`, `get_stage(cx, cy) -> string`, `get_resident_count() -> int`, `get_tile(wx, wy, [layer = 0]) -> int | nil`, `set_tile(wx, wy, tile, [layer = 0]) -> bool`, `is_solid(wx, wy) -> bool`, `get_height(wx, wy) -> int`, `set_camera(x, y)`, `get_camera() -> x, y`.
- **`entity` / `scp`:**
  - Handles are tables `{ id, gen, packed }` (`packed = (id << 16) | gen`); functions accept either the table or the packed integer.
  - `spawn(kind, x, y, [is_ai = false], [persistent = false]) -> handle | (nil, err)`, `despawn(h) -> bool`, `is_valid(h) -> bool`, `get_pos(h) -> (x, y) | nil`, `set_pos(h, x, y) -> bool`, `get_kind(h) -> int | nil`, `count() -> total, ai`, `find_in_radius(x, y, r) -> handle[]`, `find_in_rect(min_x, min_y, max_x, max_y) -> handle[]`.
- **`storage` / `project` (Cartridge Mode NVRAM):**
  - `save(slot, data) -> ok: bool, status: string` (`true, "OK"` on success; `slot` `0..255`)
  - `load(slot) -> data: string | nil, status: string`
  - `delete(slot) -> bool`
  - `list() -> { { slot, size, timestamp, valid }, ... }`
  - `get_quota_used()` / `storage.quota()` `-> int` (bytes)
- **`memory` (Application Working SysRAM `0x0020_0000..0x01FF_FFFF`):**
  - `read_u8/16/32(addr) -> int | (nil, err)`, `write_u8/16/32(addr, val) -> true | (false, err)`
  - `read_block(addr, len) -> bytes | (nil, err)`, `write_block(addr, data) -> true | (false, err)`, `copy(src, dst, len) -> true | (false, err)`
  - `allocate(size) -> (handle, addr) | (nil, nil, err)`, `free(handle) -> true | (false, err)`, `get_info(handle) -> (addr, size, is_active) | nil`
- **`media` (Olympus OS Unified Video/Audio/Music Engine):**
  - `open(path) -> status | (nil, err)`, `play(path) -> bool`, `pause(path) -> bool`, `stop(path) -> bool`, `close(path)`, `seek(path, ms) -> bool`, `set_loop(path, bool)`, `status(path) -> status | nil`, `render(path, x, y, w, h, [plane = 2], [push_audio = true]) -> status | nil`
  - Status table fields: `{ kind ("video"|"audio"|"music"), format, width, height, fps, total_frames, frame_idx, audio_rate, duration_ms, position_ms, playing, paused, loop, eof, bars (int[16] 0..100) }`.
  - `convert(src, dst, [opts]) -> ok, msg_or_err`, `start_convert(src, dst, [opts]) -> job_id | (nil, err)`, `poll_convert(job_id) -> { done, ok, progress, message, output_path, bytes } | nil`, `has_ffmpeg() -> bool`.
  - Convert `opts`: `{ width (16..720, def 240), height (16..432, def 135), fps (1..60, def 20), rate (11025|22050, def 22050), dither (def true), tps (1..240, def 60), audio_format ("ima_adpcm"|"ogg"|"vorbis"|"i16"|"pcm"|"u8", def "ima_adpcm") }`.
- **`dbg` (Gated Coroutine Debugger):**
  - `attach(co, [source_filter = ""]) -> true | (false, err)`, `detach() -> true`, `set_breakpoints(lines_tbl) -> bool`, `set_mode("continue"|"step_into"|"step_over"|"step_out"|"pause") -> bool`, `status() -> { enabled, paused_line, paused_source, call_depth }`, `stack(co) -> { { level, name, what, source, line }, ... }` (up to 16), `locals(co, [level = 0]) -> { { name, value, type }, ... }` (up to 32), `upvalues(co, [level = 0]) -> { { name, value, type }, ... }` (up to 32).

### 4.9 Embedded ROM Libraries (`std.lua` & `ui.lua`)

Preloaded automatically in Olympus OS mode:
- **Helpers (`std.lua`):** `SCOS = { version = "1.0", rom = true, arch = "sc32-vm" }`, `string.split(str, [delim = "%s"])`, `string.trim(s)`.
- **`task`:** `task.spawn(fn, [name]) -> id`, `task.yield()`, `task.sleep(ms)`, `task.kill(id)`, `task.kill_user_tasks() -> killed_count`, `task.count() -> int`, `task.list() -> { { id, name, state }, ... }`, `task.tick()`.
- **`hotkeys`:** `hotkeys.register(item_or_list)` (`{ key = "...", desc = "..." }`), `hotkeys.clear()`, `hotkeys.list()` (returns 7 immutable system hotkeys + app hotkeys).
- **`app` & `require`:**
  - `app.launch(path, [opts]) -> bool, [err_or_app_id]` — if `opts.isolated` is truthy, spawns an isolated VM via `proc.spawn`; otherwise runs cooperatively inside `task.spawn` (if the entry chunk returns a table with `.tick`, polls `ret.tick()` each frame until `ret.running == false` and invokes `ret.on_close()`).
  - `app.current_sapp() -> path | nil`, `app.set_active_dir(dir)`, `app.read_asset(section_path) -> data | (nil, err)`.
  - **`require(mod_name)` Exact Search Order:**
    1. Active `.sapp` bundle: `/<mod/path>.lua`, then `/lib/<mod/path>.lua`
    2. Active loose script directory: `<dir><mod/path>.lua`, then `<dir>lib/<mod/path>.lua`
    3. Global module cache (`loaded_modules[mod_name]`)
    4. Library roots (`.lua` then `.slib`): `user://lib/`, `sys://lib/`, `rom://lib/`.
- **`ui` (`rom://lib/ui.lua`):**
  - Core: `ui.create_window(opts)`, `ui.remove_window(id)`, `ui.focus_window(id)`, `ui.has_window(id)`, `ui.list_windows()` (each entry: `{ id, title, visible, minimized, maximized, fullscreen, active, workspace, sticky, w, h, perf_cyc, perf_mem_kb, win }`), `ui.sample_system_metrics([force])` (`{ cpu_pct, cpu_avg_cyc, vdp_pct, vdp_avg_cyc, scp_pct, scp_avg_cyc, mem_pct, mem_used_kb, mem_limit_kb, heap_peak_kb, proc_count, task_count, win_count }` using delta/EMA smoothing on cycle loads and instantaneous live `sys.memory_info()` + child process memory), `ui.mark_dirty()`, `ui.mark_canvas_dirty()`, `ui.alert(title, msg, [type="info"|"warning"|"danger"])`, `ui.show_context_menu(x, y, items)`, `ui.set_cursor(kind)` (`arrow|hand|ibeam|move|resize_nwse|wait`), `ui.set_game_mode(enable, [win])`, `ui.set_font(mode, persist)` / `ui.get_font_mode()`, `ui.switch_workspace(1..4)`, `ui.get_clipboard()` / `ui.set_clipboard(text)`.
  - **`ui.create_window(opts)` Options:** `title`, `x` (`60`), `y` (`60`), `w` (`320`), `h` (`200`), `min_w` (`160`), `min_h` (`100`), `closable` (`true`), `resizable` (`true`), `workspace`, `sticky`, `frameless`, `skip_taskbar`, `close_on_blur`, `game_mode`, `live_canvas` (`false`; opt-in for periodic 15 Hz `on_draw` polling without `on_60hz_frame`).
  - **Window Callbacks:** `on_draw(win, cx, cy, cw, ch)`, `on_60hz_frame(win)`, `on_background_tick(win)`, `on_resize(win, nw, nh)`, `on_click(win, lx, ly)`, `on_mouse_down(win, lx, ly, "left")`, `on_mouse_move(win, lx, ly, captured)`, `on_mouse_up(win, lx, ly, "left")`, `on_hover(win, lx, ly) -> cursor?`, `on_scroll(win, wx, wy, lx, ly)`, `on_right_click(win, lx, ly, px, py)`, `on_key(win, key, is_special)`, `on_close(win)`, `on_exit_fullscreen(win)`.
  - **Window Methods & Widgets:** `win:client_rect()`, `win:fit_rect(sw, sh, mode)`, `win:apply_layout()`, `win:set_fullscreen(bool)`, `win:toggle_fullscreen()`, `win:snap("left"|"right"|"max")`, `win:maximize()`, `win:resize(nw, nh)`, `win:close()` *(invokes `on_close`, clears window/cache state, and runs `sys.gc()` on non-frameless windows)*, `win:add_button(label, x, y, w, h, on_click)` *(note: `on_click` receives `win`)*, `win:add_label(text, x, y, col, max_w)`, `win:add_text_input(text, x, y, w, h, on_change, on_submit)`, `win:add_scroll_text(text, x, y, w, h, col)`, `win:add_panel(x, y, w, h, border, bg)`, `win:add_scrollbar(opts)`.

---

## 5. Development Guide & Verified Implementation Examples

All examples below are verified end-to-end by automated integration tests in [manual_examples_verification.rs](../crates/sc32-core/tests/manual_examples_verification.rs).

### 5.1 Example: 2D Cartridge Game Loop with Interpolated Motion & Audio (`.scart`)

Save as `/main.lua` inside a `.scart` cartridge (top-level code runs once on boot; `sc32_tick` runs at `60 Hz`; `sc32_render` runs at `60 Hz+` with interpolation factor `alpha`):

```lua
local px, py = 120, 72
local prev_x, prev_y = px, py

-- Top-level initialization runs once when the cartridge boots
vdp.clear_plane1(40)

function sc32_tick(_dt, _tick)
    prev_x, prev_y = px, py
    local spd = 2
    if input.button_down("LEFT")  then px = px - spd end
    if input.button_down("RIGHT") then px = px + spd end
    if input.button_down("UP")    then py = py - spd end
    if input.button_down("DOWN")  then py = py + spd end

    if input.button_pressed("A") then
        audio.play_sfx("spark", 880, 0.6, 0.0)
    end
end

function sc32_render(alpha)
    local rx = prev_x + (px - prev_x) * alpha
    local ry = prev_y + (py - prev_y) * alpha
    vdp.clear_plane1(40)
    vdp.fill_rect(math.floor(rx) - 4, math.floor(ry) - 4, 8, 8, 23, 1)
    vdp.clear_rect(0, 0, 720, 24, 3)
    vdp.draw_text("POS: " .. math.floor(rx) .. "," .. math.floor(ry), 8, 8, 1, 47, 3)
end
```

### 5.2 Example: True 3D Textured Scene with Hardware Z-Buffer & Depth Fog (Olympus OS)

Because `vdp.load_texture(path)` loads images from VFS (`rom://`, `user://`, `ram://`), textured 3D scenes run in **Olympus OS mode** (save as `user://cube3d.lua` and launch from the shell with `run user://cube3d.lua`; note `_G.sc32_tick` / `_G.sc32_render` are assigned on `_G` because `run` executes scripts in a sandboxed `_ENV`). In Cartridge Mode (`.scart`), use flat/band-shaded `vdp.draw_tri` and `vdp.draw_line_z` with `vdp.project_verts`.

```lua
local tex_id = assert(vdp.load_texture("rom://icons/apollo.simg"))
local angle = 0

-- Unit cube vertices (8 corners, right-handed Y-up)
local CUBE_VERTS = {
    -1,-1,-1,  1,-1,-1,  1, 1,-1, -1, 1,-1,
    -1,-1, 1,  1,-1, 1,  1, 1, 1, -1, 1, 1,
}
-- Screen-space CCW faces (front-facing when cull_ccw = true)
local FACES = {
    { 1, 2, 3, 4, 6 }, -- Front  (shade band 6)
    { 6, 5, 8, 7, 4 }, -- Back   (shade band 4)
    { 5, 1, 4, 8, 5 }, -- Left   (shade band 5)
    { 2, 6, 7, 3, 5 }, -- Right  (shade band 5)
    { 4, 3, 7, 8, 7 }, -- Top    (shade band 7)
    { 5, 6, 2, 1, 3 }, -- Bottom (shade band 3)
}

vdp.set_depth_fog(6.0, 20.0)
term.set_visible(false)

_G.sc32_tick = function(_dt, _tick)
    angle = angle + 0.04
end

_G.sc32_render = function(_alpha)
    vdp.clear_plane1(88)
    vdp.clear_zbuffer(1)
    vdp.set_ztest(true, 1)

    local c, s = math.cos(angle), math.sin(angle)
    local mat4 = {
        c, 0,  s, 0,
        0, 1,  0, 0,
       -s, 0,  c, 4.5,
        0, 0,  0, 1,
    }
    local proj = vdp.project_verts(mat4, CUBE_VERTS, 120, 72, 140, 0.5)

    for _, f in ipairs(FACES) do
        local i0, i1, i2, i3, band = (f[1]-1)*3, (f[2]-1)*3, (f[3]-1)*3, (f[4]-1)*3, f[5]
        local z0, z1, z2, z3 = proj[i0+3], proj[i1+3], proj[i2+3], proj[i3+3]
        if z0 > 0.5 and z1 > 0.5 and z2 > 0.5 and z3 > 0.5 then
            vdp.draw_quad_tex(
                proj[i0+1], proj[i0+2], z0,
                proj[i1+1], proj[i1+2], z1,
                proj[i2+1], proj[i2+2], z2,
                proj[i3+1], proj[i3+2], z3,
                tex_id, band, 1, 15, false, true
            )
        end
    end
end
```

### 5.3 Example: Olympus Desktop App (`.sapp`) with `ui.create_window`

Directory layout (`user://my_app/`):

- `manifest.lua`:
  ```lua
  return {
      id = "user.hello_app",
      title = "Hello App",
      author = "Developer",
      version = "1.0.0",
      entry = "/main.lua",
  }
  ```
- `main.lua`:
  ```lua
  local ui = require("ui")
  local count = 0

  local win = ui.create_window({
      title = "Counter",
      x = 120, y = 80, w = 240, h = 120,
  })
  win:add_button("Increment", 16, 44, 100, 22, function()
      count = count + 1
      ui.mark_dirty()
  end)
  win.on_draw = function(_w, cx, cy, _cw, _ch)
      vdp.draw_text("Count: " .. tostring(count), cx + 16, cy + 16, 1, 47, 2)
  end
  ```

Package and launch in Hephaestus Terminal (Olympus Desktop):
```sh
pack user://my_app user://apps/hello.sapp
run user://apps/hello.sapp
```

### 5.4 Example: Async HTTP Request with Cooperative `task` Coroutine

Runs in Olympus OS mode (shell or desktop app). Note that the HTTP response status code field is **`resp.status`** (along with `resp.status_text`, `resp.url`, `resp.body`, and `resp.headers`):

```lua
task.spawn(function()
    local req_id, err = net.http_get("https://example.com", 5000)
    if not req_id then print("HTTP ERR: " .. tostring(err)); return end
    while true do
        local st, resp = net.poll(req_id)
        if st == "completed" then
            print("Status: " .. tostring(resp.status) .. " | Bytes: " .. #(resp.body or ""))
            break
        elseif st ~= "pending" then
            print("Request failed: " .. tostring(st))
            break
        end
        task.sleep(50)
    end
end, "http_demo")
```

### 5.5 Example: Cartridge NVRAM Save / Load (`storage.*`)

Runs in **Cartridge Mode (`.scart`)**. (Olympus OS applications should persist files in `user://` using `fs.write` / `fs.read` instead.)

```lua
local ok, status = storage.save(0, "level=3;score=12500")
if not ok then print("Save failed: " .. tostring(status)) end

local data, load_status = storage.load(0)
if data then
    print("Loaded save (" .. load_status .. "): " .. data)
end

print("NVRAM bytes used: " .. tostring(storage.get_quota_used()))
```

### 5.6 Example: Isolated Background Process & IPC Messaging (`proc.*` / `ipc.*`)

Runs in **Olympus OS Mode**. Spawns an isolated Lua VM worker (`user://worker.lua`) and exchanges messages by normalized app ID:

- `user://worker.lua`:
  ```lua
  function sc32_tick(_dt, _tick)
      local msg = ipc.recv()
      if msg and msg.topic == "ping" then
          ipc.send(msg.from, "pong", "ack:" .. msg.payload)
          sys.exit(0)
      end
  end
  ```
- Caller (shell or desktop app):
  ```lua
  local app_id, err = proc.spawn("user://worker.lua", {
      id = "demo.worker",
      background = true,
      capabilities = { "FsRead" },
  })
  assert(app_id, err)
  ipc.send(app_id, "ping", "hello")
  -- On a subsequent tick, ipc.recv() returns:
  -- { from = "demo.worker", topic = "pong", payload = "ack:hello", ... }
  ```

### 5.7 Building, Packaging & Testing (Windows MSVC & `scart` Toolchain)

Run from **Developer PowerShell for VS 2022** (or initialize `vcvars64.bat` so `cl.exe` is on `PATH` for `zstd-sys` and `sc32-script`'s embedded Lua 5.4.6 C build):

```powershell
# 1. Rebuild embedded ROM .sapp / .slib packages after editing crates/sc32-fs/assets/rom/
cargo run -p sc32-scart --bin make_rom_apps

# 2. Package a cartridge using the scart CLI
cargo run -p sc32-scart --bin scart -- pack --out mygame.scart --title "My Game" --entry /main.lua main.lua

# 3. Build & run the SC-32 host binary (run from repo root so user:// resolves to ./user)
cargo build --release --bin sc32
.\target\release\sc32.exe                 # Boots cartridge if present, else Olympus OS
.\target\release\sc32.exe mygame.scart    # Boots a specific cartridge
.\target\release\sc32.exe --gpu --monitor # GPU compositor + System Monitor overlay

# 3b. Optional: Build a self-contained single sc32.exe with bundled LGPL FFmpeg/FFprobe + MinGit
powershell -ExecutionPolicy Bypass -File scripts\build_bundled_release.ps1

# 4. Run test suites (including live verification of every example in this manual)
cargo test -p sc32-vdp
cargo test -p sc32-core --test manual_examples_verification
cargo test -p sc32-core --test boot_scart_cartridge
cargo test -p sc32-core --test process_model_phase1
cargo test -p sc32-core --test os_shell_and_hotkeys_verification
```
