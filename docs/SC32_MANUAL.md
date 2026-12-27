# Saturnus Cosmos (SC-32) — Complete Hardware, OS & Development Manual

> **Canonical Reference** for the **SC-32 Virtual Workstation & Console**, **Spectra-VDP** (with Hardware 3D Rasterizer), **Lanthorn-PSG APU**, **Olympus OS**, and **Lua 5.4.6 Cartridge/App SDK**.

---

## Table of Contents

1. [System Overview & Architecture](#1-system-overview--architecture)
2. [Hardware Specification](#2-hardware-specification)
   - [2.1 Master Clock, Dual-Rate Scheduler & Cycle Metering](#21-master-clock-dual-rate-scheduler--cycle-metering)
   - [2.2 Physical Memory Map & Quotas](#22-physical-memory-map--quotas)
   - [2.3 Spatial Streaming Co-Processor (SCP) & Entity Table](#23-spatial-streaming-co-processor-scp--entity-table)
   - [2.4 Spectra-VDP (2D Compositor & 3D Rasterizer)](#24-spectra-vdp-2d-compositor--3d-rasterizer)
   - [2.5 Lanthorn-PSG Audio Processing Unit (APU)](#25-lanthorn-psg-audio-processing-unit-apu)
   - [2.6 Input & Peripheral Controller](#26-input--peripheral-controller)
   - [2.7 SCART 1.1 & SAPP Container Format](#27-scart-11--sapp-container-format)
   - [2.8 Non-Volatile User Storage (NVRAM)](#28-non-volatile-user-storage-nvram)
3. [Olympus Operating System](#3-olympus-operating-system)
   - [3.1 Kernel Services, Capabilities & Quotas (`sc32-services`)](#31-kernel-services-capabilities--quotas-sc32-services)
   - [3.2 Virtual Filesystem (`sc32-fs`)](#32-virtual-filesystem-sc32-fs)
   - [3.3 Virtual Terminal (`sc32-term`) & Shell (`sh.lua`)](#33-virtual-terminal-sc32-term--shell-shlua)
   - [3.4 Asynchronous Networking, WebEngine & Host Git Bridge](#34-asynchronous-networking-webengine--host-git-bridge)
   - [3.5 Process Lifecycle & IPC (`sc32-app`)](#35-process-lifecycle--ipc-sc32-app)
   - [3.6 Olympus Desktop & Application Suite](#36-olympus-desktop--application-suite)
4. [Lua 5.4.6 API Reference](#4-lua-546-api-reference)
   - [4.1 Global Namespaces & Lifecycle Callbacks](#41-global-namespaces--lifecycle-callbacks)
   - [4.2 `vdp` — Graphics, Palette, 2D, Video & 3D Rasterizer](#42-vdp--graphics-palette-2d-video--3d-rasterizer)
   - [4.3 `input` — Gamepad & Pointer](#43-input--gamepad--pointer)
   - [4.4 `audio` — Synth, Sequencer & PCM](#44-audio--synth-sequencer--pcm)
   - [4.5 `fs` — Virtual Filesystem](#45-fs--virtual-filesystem)
   - [4.6 `sys` — System, Memory, Packaging & Clipboard](#46-sys--system-memory-packaging--clipboard)
   - [4.7 `term`, `proc`, `ipc`, `net`, `web`, `git`](#47-term-proc-ipc-net-web-git)
   - [4.8 `world`, `entity`, `storage`, `memory`, `media`, `dbg`](#48-world-entity-storage-memory-media-dbg)
   - [4.9 ROM Libraries (`task`, `hotkeys`, `ui`, `app`)](#49-rom-libraries-task-hotkeys-ui-app)
5. [Development Guide & Implementation Examples](#5-development-guide--implementation-examples)
   - [5.1 Example: 2D Game Loop with Interpolated Motion & Audio](#51-example-2d-game-loop-with-interpolated-motion--audio)
   - [5.2 Example: True 3D Textured Scene with Hardware Z-Buffer](#52-example-true-3d-textured-scene-with-hardware-z-buffer)
   - [5.3 Example: Olympus Desktop App (`.sapp`) with `ui.create_window`](#53-example-olympus-desktop-app-sapp-with-uicreate_window)
   - [5.4 Example: Async HTTP + Cooperative `task` Coroutine](#54-example-async-http--cooperative-task-coroutine)
   - [5.5 Example: NVRAM Save / Load](#55-example-nvram-save--load)
   - [5.6 Building, Packaging & Testing on Windows (MSVC)](#56-building-packaging--testing-on-windows-msvc)

---

## 1. System Overview & Architecture

The **Saturnus Cosmos (SC-32)** is a fixed-specification 32-bit virtual computer and game console implemented in Rust (`sc32-core`, `sc32-vdp`, `sc32-apu`, `sc32-input`, `sc32-fs`, `sc32-services`, `sc32-app`, `sc32-term`, `sc32-net`, `sc32-scart`, `sc32-script`) running a sandboxed **Lua 5.4.6** virtual machine.

```
+---------------------------------------------------------------------------------+
|                         SC-32 VIRTUAL WORKSTATION                               |
+---------------------------------------------------------------------------------+
|  Lua 5.4.6 VM (4 MiB Heap, Cycle Watchdog)  <--->  Spatial Co-Processor (SCP)   |
|  60 Hz Simulation / 60+ Hz Presentation            64 Chunks | 512 Entities     |
+---------------------------------------------------------------------------------+
|  32 MiB SysRAM Bus  |  12 MiB Spectra-VDP VRAM  |  Lanthorn-PSG APU (22,050 Hz) |
|  Plane 1: 240x144   |  Plane 2: 720x432 + Mask  |  Plane 3: 720x432 + Mask      |
|  16-bit Z-Buffers   |  S144 Palette + 23K LUT   |  8 Voices + 11 kHz PCM Stream |
+---------------------------------------------------------------------------------+
|  Host Scanout: 720x432 RGBA32 (OpenGL)  |  SCART 1.1 (32 MiB) | NVRAM (4 MiB)   |
+---------------------------------------------------------------------------------+
```

### Host Controls & Hotkeys
| Shortcut | Action |
| :--- | :--- |
| `[F1]` | Toggle Hotkey Guide |
| `[F3]` | Toggle Host System Monitor |
| `[F9]` | Save pixel-accurate `720 × 432` PNG screenshot to `user://screenshots/` |
| `[F11]` / `[Alt+Enter]` | Toggle Borderless Fullscreen |
| `[Ctrl+Alt+R]` | Trigger VM Soft Reboot |

---

## 2. Hardware Specification

### 2.1 Master Clock, Dual-Rate Scheduler & Cycle Metering
- **Master Virtual Clock (`MASTER_CLOCK_HZ`):** `36,000,000 Hz` (`36 MHz`, `VirtualClock`).
- **Simulation Tick Rate (`DEFAULT_GUEST_TICK_HZ`):** **`60 Hz`** (`SIM_STEP = 16,667 µs`), calling `sc32_tick()` / `update()`.
  - **Nominal Cycle Slice (`CYCLES_PER_TICK`):** `600,000` cycles per `60 Hz` tick.
  - **Max Carryover (`MAX_CYCLE_CARRYOVER`):** `1,200,000` cycles (`2×` nominal slice).
  - **Init Budget (`INIT_CYCLE_BUDGET`):** `2,400,000` cycles for boot-time script evaluation.
  - **Watchdog:** Soft warning at `14 ms`, hard clamp at `16,667 µs`.
- **Presentation Rate (`sc32_render(alpha)`):** Decoupled `60 Hz+` host refresh rate with `RENDER_CYCLE_BUDGET = 600,000` metering units per frame (isolated from simulation budget).
- **Unified Cycle Metering:**
  - Lua VM hook (`HOOK_INSTRUCTION_STEP = 500`) deducts `500` cycles per `500` Lua VM instructions.
  - Native Rust API calls deduct cycles via `charge_native_cycles`:
    - Memory block ops: `4 + len / 4` | MMIO access: `2`
    - `fill_rect` / `fill_rect_dither`: `8 + (w * h) / 4`
    - `draw_rect` / `draw_panel`: `8 + 2 * (w + h)`
    - `draw_sprite`: `16 + (w * h * scale^2) / 4`
    - `draw_tri` / `draw_tri_tex` / `draw_quad_tex` / `draw_line_z`: `32` / `48` / `80` / `16`
    - `project_verts`: `8 + 2 * count` | Entity radius query: `16`

### 2.2 Physical Memory Map & Quotas
| Address Range | Partition | Capacity / Limit |
| :--- | :--- | :--- |
| `0x0000_0000 .. 0x001F_FFFF` | Kernel / BIOS Reserved SysRAM | `2 MiB` |
| `0x0020_0000 .. 0x01FF_FFFF` | Application Working SysRAM | `30 MiB` (`32 MiB` total SysRAM) |
| `0x0200_0000 .. 0x02BF_FFFF` | Spectra-VDP VRAM Window | `12 MiB` |
| `0x0300_0000 .. 0x03FF_FFFF` | Hardware MMIO Registers | `16 MiB` |
| `0x0400_0000 .. 0x05FF_FFFF` | SCART 1.1 Cartridge ROM Window | `32 MiB` max |
| `0x0600_0000 .. 0x063F_FFFF` | NVRAM Persistent Save Window | `4 MiB` max |
| `0xFF00_0000 .. 0xFFFF_FFFF` | Firmware ROM Window (`rom://`) | `16 MiB` |

- **Lua Heap Ceiling (`DEFAULT_LUA_HEAP_LIMIT`):** `4 MiB` (`4,194,304 bytes`) enforced by custom allocator (`LUA_ERRMEM` on breach).

### 2.3 Spatial Streaming Co-Processor (SCP) & Entity Table
- **Chunk Cache:** Up to `64` resident `16 × 16` tile chunks (`u16 ground_id`, `u16 overlay_id`, `u8 collision_flags`, `u8 height_elevation`) with Chebyshev-distance LRU eviction.
- **6-Stage Chunk Pipeline:** `UNLOADED → QUEUED → LOADING (off-thread) → READY (staging) → RESIDENT → EVICTING`. Staging commits occur deterministically at tick boundaries.
- **Generational Entity Table:** `512` slots (`32-bit` handle = `16-bit` index + `16-bit` generation; stale handles evaluate to `nil`), `128` active AI slots.

### 2.4 Spectra-VDP (2D Compositor & 3D Rasterizer)
All VRAM surfaces store **8-bit S144 palette indices (`0..143`)**.

#### VRAM Layout & Display Planes
| Surface | Dimensions | Format | Size |
| :--- | :--- | :--- | :--- |
| **Plane 1** (`WorldPlane`) | `240 × 144` (3× upscaled) | 8-bit S144 index (Front + Back) | `67.5 KiB` (`34,560 B × 2`) |
| **Plane 2** (`DetailPlane`) | `720 × 432` | 8-bit S144 + 1-bit mask (Front + Back) | `~341.7 KiB` per buffer |
| **Plane 3** (`InterfacePlane`) | `720 × 432` | 8-bit S144 + 1-bit mask (Immediate) | `~341.7 KiB` per buffer |
| **Plane 1 Z-Buffer** | `240 × 144` | `u16` monotonic depth | `67.5 KiB` |
| **Plane 2 Z-Buffer** | `720 × 432` | `u16` monotonic depth | `607.5 KiB` |
| **Resident Tile Bank** | `1024` tiles (`32 × 32`) | 8-bit S144 index | `1.0 MiB` |
| **Palette & Remap LUT** | S144 + `23,328` entries | `144 × 9 bands × 6 tints × 3 strengths` | `1.125 MiB` |
| **3D Resident Textures** | Dynamic VRAM slots | S144 indices + optional 1-bit mask | From `~8.4 MiB` headroom |

#### S144 Palette & Compositing
- **Tiers:** `0..47` Base (`TONE_BASE = 0`), `48..95` Shadow (`TONE_SHADOW = 1`), `96..143` Highlight (`TONE_HIGHLIGHT = 2`). Index `88` (`COLOR_VOID_BLACK`) is pitch black across all bands.
- **Compositor Order:** **Plane 1 → Plane 2 → Plane 3**, applying 16-level opacity (`0..15`) via world-anchored 4×4 Bayer dithering, camera offset, screen shake, global fade, and wipes/transitions into a `720 × 432` RGBA32 scanout buffer.

#### Hardware 3D Rasterizer (`sc32-vdp::raster3d`)
- **Depth Encoding:** Camera-space `z > 0.01` maps monotonically via `z / (z + 16.0)` into `0..65534` (`0xFFFF` = cleared far).
- **Primitives:**
  - `vdp.draw_tri` — Z-buffered flat/band-shaded triangle (`shade_band` `0..8`, `opacity` `0..15`, `cull_ccw`).
  - `vdp.draw_tri_tex` — Perspective-correct (`1/z`, `u/z`, `v/z`) textured triangle with 1-bit mask cutout and optional `wrap_uv`.
  - `vdp.draw_quad_tex` — Z-buffered textured quad (`UV`: `(0,0),(1,0),(1,1),(0,1)`).
  - `vdp.draw_line_z` — Bresenham 3D line with `1/z` depth test.
  - `vdp.project_verts` — Batch 4×4 row-major matrix transform and perspective projection.
  - `vdp.set_depth_fog(z_start, z_end)` — Automatic `ExtendedPaletteRemapLut` shade attenuation over distance.

### 2.5 Lanthorn-PSG Audio Processing Unit (APU)
- **Sample Rate:** `22,050 Hz` (`SAMPLE_RATE = 22050.0`), 16-bit signed stereo (`NYQUIST_FREQ = 11,025 Hz`).
- **Voices (`NUM_VOICES = 8`):** 4 Pulse, 2 Wave, 1 Noise (`16-bit` LFSR), 1 PCM.
- **Buffers:** `ECHO_BUFFER_SIZE = 11,025` samples (`0.5 s`), `PCM_RING_BUFFER_SIZE = 16,384` frames (`~743 ms` at `22,050 Hz` / `~1.48 s` at `11,025 Hz`).
- **Sequencer:** `.lpsq` tracks (up to `65,536` events and `64` patches).

### 2.6 Input & Peripheral Controller
- **Gamepads:** 4 players × 12 virtual buttons (`UP`, `DOWN`, `LEFT`, `RIGHT`, `A`, `B`, `X`, `Y`, `L1`, `R1`, `START`, `SELECT`), latched at `60 Hz`.
- **Pointer:** Absolute `720 × 432` coordinates, `LEFT`/`RIGHT`/`MIDDLE` buttons, scroll wheel, and keyboard modifiers (`shift`, `ctrl`, `alt`, `super`).

### 2.7 SCART 1.1 & SAPP Container Format
Little-endian binary containers up to `32 MiB`:
- **Header (`64 B` at `0x00`):** `magic = b"SCAR"`, `format_version = 0x0101`, `directory_offset`, `auth_offset`, `package_flags`.
- **Manifest (`296 B` at `0x40`):** `game_id` (32 B), `title` (64 B), `author` (64 B), `version` (16 B), `entry_point` (64 B), `section_count`, `flags`.
- **Section Directory:** Entries with FourCC tag (`BMET`, `LSRC`, `LUAB`, `SPRT`, `TILE`, `MAPP`, `LPSQ`, `SFXX`, `PALT`, `FONT`, `DATA`), compression (`0`=Raw, `1`=Zstd, max `64:1` ratio), SHA-256 digest, and virtual path.
- **Auth Record (`1024 B`):** `magic = b"AUTH"`, `content_hash`, Ed25519 public key & signature.

### 2.8 Non-Volatile User Storage (NVRAM)
- **Quota:** `4 MiB` per cartridge UUID (`slots 0..255`), atomic write-flush-rename protocol via `storage.*`.

---

## 3. Olympus Operating System

### 3.1 Kernel Services, Capabilities & Quotas (`sc32-services`)
- Every process owns a `ClientId(u64)`; `ServiceRegistry` and `QuotaTracker` automatically revoke handles and memory on termination/crash.
- **Capabilities:** `FsRead`, `FsWrite`, `NetConnect`, `NetListen`, `AudioDirect`, `GfxDirect`, `RawHardware`, `ProcessSpawn`.
- **Defaults:** `32` concurrent open handles, `4 MiB` private app storage (`user://apps/<app_id>/`).

### 3.2 Virtual Filesystem (`sc32-fs`)
Path normalization blocks `..` traversal above drive roots (`VfsError::PathTraversal`).
| Drive | Backend | Access | Host Mapping |
| :--- | :--- | :--- | :--- |
| `rom://` | `RomBackend` | Read-Only | Embedded firmware, apps, libs, wallpapers |
| `sys://` | `HostDirectory` | Read-Only | `<working_dir>/system/` |
| `user://` | `HostDirectory` | Read/Write | `<working_dir>/user/` (`Desktop/`, `downloads/`, `screenshots/`, `.trash/`) |
| `ram://` | `RamBackend` | Read/Write | Volatile in-memory scratch disk |
| `cart://` | `CartridgeBackend` | Read-Only | Active mounted `.scart` / `.sapp` sections |

### 3.3 Virtual Terminal (`sc32-term`) & Shell (`sh.lua`)
- **Terminal Matrix:** Plane 3 grid (`80×27` at `8×16`, or `90×54` at `8×8`) with S48 ANSI CSI color support.
- **Shell (`rom://bin/sh.lua`):** Quotes, `$VAR` expansion, `>`, `>>`, `|`, `&&`.
  - **Built-ins:** `help`, `ver`, `uptime`, `mounts`/`drives`, `ls [-l]`, `cd`, `pwd`, `cat`, `head`, `tail`, `grep`, `stat`, `touch`, `mkdir [-p]`, `rmdir [-r]`, `rm [-r]`, `cp`, `mv`, `echo`, `clear`, `env`, `export`, `unset`, `alias`, `history`, `edit`, `diag`, `imgconv`, `git`, `run`, `fetch`, `desktop`, `pack`, `hotkeys`, `ps`, `kill`, `reboot`, `exit`.

### 3.4 Asynchronous Networking, WebEngine & Host Git Bridge
- **`sc32-net`:** Worker-thread DNS, HTTP/HTTPS, and UDP; completions are queued and polled deterministically at tick boundaries.
- **`web`:** Offscreen WebEngine session forwarding mouse/wheel/key input and blitting frames + `11,025 Hz` stereo PCM audio.
- **`git`:** Host `git` bridge restricted to host-backed drives (`user://` RW, `sys://` RO for read-only subcommands) with `GIT_CEILING_DIRECTORIES` isolation and `GIT_TERMINAL_PROMPT=0`. `clone`, `fetch`, `pull`, and `push` run asynchronously with in-place progress updates and post-transfer size/elapsed summaries.

### 3.5 Process Lifecycle & IPC (`sc32-app`)
- **States:** `Unloaded → Loaded → Running ↔ Suspended → Terminated / Crashed`.
- **IPC:** Point-to-point async mailboxes (`ipc.send(pid, topic, payload)` / `ipc.recv()`).

### 3.6 Olympus Desktop & Application Suite
| App | Package | Role |
| :--- | :--- | :--- |
| **Olympus Desktop** | `rom://apps/desktop.sapp` | Top panel (`Applications`, `Places`, `System`), workspaces, wallpaper, desktop icons |
| **Hermes Files** | `rom://apps/files.sapp` | File manager (auto-refresh, recursive directory sizes, Properties, Open Terminal Here, drag-move) |
| **Hephaestus Terminal** | `rom://apps/terminal.sapp` | Multi-tab terminal (new windows/tabs default to `user://`), tab completion |
| **Clio Editor** | `rom://apps/edit.sapp` | Code/text editor with syntax highlighting, coroutine debugger (`dbg.*`), `.sapp` packer |
| **Iris Studio** | `rom://apps/iris.sapp` | Art, sprite & frame-animation creation studio (`.simg` / `.png` export) |
| **Helios Viewer** | `rom://apps/imgview.sapp` | Standalone image & `.simg` viewer (zoom/pan, sibling nav, convert, wallpaper, trash) |
| **Apollo Browser** | `rom://apps/browser.sapp` | Web browser (DuckDuckGo, Wikipedia, WebEngine, offline HTML+asset saving) |
| **Orpheus Player** | `rom://apps/player.sapp` | `.svid` video, `.wav`/`.mp3`/`.ogg` audio, and `.lpsq`/`.mid` music player |
| **Argus Monitor** | `rom://apps/sysmon.sapp` | Process manager, memory/CPU telemetry, and top-bar widget |
| **Athena Settings** | `rom://apps/settings.sapp` | Display, font, audio, and wallpaper settings |
| **Pythagoras Calc** | `rom://apps/calc.sapp` | Desktop calculator |

---

## 4. Lua 5.4.6 API Reference

### 4.1 Global Namespaces & Lifecycle Callbacks
- **Callbacks:** `init()`, `update()` (`60 Hz`), `render(alpha)` (`60 Hz+`), `sc32_tick(dt, tick)`, `sc32_render(alpha)`.
- **Globals:** `vdp` (`sc32.vdp`, `gfx`), `input` (`sc32.input`), `audio` (`sc32.audio`, `sfx`), `fs`, `sys`, `term`, `proc`, `ipc`, `net`, `web`, `git`, `world` (`map`), `entity` (`scp`), `storage` (`project`), `memory`, `media`, `dbg`.

### 4.2 `vdp` — Graphics, Palette, 2D, Video & 3D Rasterizer
- **Palette:** `to_shadow(i)`, `to_highlight(i)`, `to_base(i)`, `tone(i, tier)` (`resolve_color`), `get_palette_rgb(i) -> r,g,b`, `S48_PALETTE_SIZE` (`48`), `S144_PALETTE_SIZE` (`144`), `TONE_BASE` (`0`), `TONE_SHADOW` (`1`), `TONE_HIGHLIGHT` (`2`).
- **2D Shapes & Text:** `fill_rect(x,y,w,h,i,[p])`, `fill_rect_dither(x,y,w,h,i,[op],[p])`, `draw_rect(x,y,w,h,i,[p])`, `clear_rect(x,y,w,h,[p])`, `draw_panel(x,y,w,h,b,f,[p])`, `draw_text(s,x,y,sc,[i],[p],[f])`, `set_font(n)`/`get_font()`, `draw_glyph(cp,x,y,sc,i,[p])`, `set_clip(x,y,w,h,[p])`, `clear_clip([p])`.
- **Images, Sprites & Video:** `draw_sprite(id,x,y,sc,[op])`, `draw_image(path,[x],[y],[p],[mode],[dither])`, `draw_thumbnail(path,x,y,w,h,[p])`, `draw_image_rect(path,vx,vy,vw,vh,[p],[zoom],[px],[py])`, `draw_cursor(path,x,y,[p])`, `save_image(path,[p])`, `convert_image(src,dst,[p],[mode],[dither],[comp])`, `get_video_info(path)`, `draw_video_frame(path,x,y,[p],[aud])`, `close_video(path)`.
- **Planes & Presentation:** `set_target_plane(p)`/`get_target_plane()`, `set_plane1_pixel(x,y,i)`/`get_plane1_pixel(x,y)`, `clear_plane1([i])`, `set_camera(x,y)`/`get_camera()`, `set_opacity(t,op)`, `set_plane_opacity(p,op)`/`get_plane_opacity(p)`, `fade_plane(...)`, `fade_sprite(...)`/`get_sprite_opacity(...)`, `set_global_fade(f)`/`get_global_fade()`, `fade_screen(...)`, `shake_screen(int,ms)`, `transition(name,ms,[dir],[ease])`, `start_wipe(opts)`, `cancel_transition()`, `reset_presentation()`, `is_animating()`.
- **Hardware 3D & Z-Buffer:**
  - `clear_zbuffer([plane])`, `set_ztest(enabled, [plane])`, `set_depth_fog(z_start, z_end)`, `clear_depth_fog()`
  - `load_texture(path) -> tex_id | (nil, err)`, `free_texture(tex_id) -> bool`
  - `draw_tri(x0,y0,z0, x1,y1,z1, x2,y2,z2, pal_idx, [shade_band], [plane], [opacity], [cull_ccw])`
  - `draw_tri_tex(x0,y0,z0,u0,v0, x1,y1,z1,u1,v1, x2,y2,z2,u2,v2, tex_id, [shade_band], [plane], [opacity], [wrap_uv], [cull_ccw])`
  - `draw_quad_tex(x0,y0,z0, x1,y1,z1, x2,y2,z2, x3,y3,z3, tex_id, [shade_band], [plane], [opacity], [wrap_uv], [cull_ccw])`
  - `draw_line_z(x0,y0,z0, x1,y1,z1, pal_idx, [shade_band], [plane])`
  - `project_verts(mat4, verts_flat, [half_w], [half_h], [focal], [near_z]) -> table`

### 4.3 `input` — Gamepad & Pointer
`button_down(b,[p])`, `button_pressed` (`button_just_pressed`), `button_released` (`button_just_released`), `pointer_pos([p])`, `pointer_down([mb],[p])`, `pointer_pressed`, `pointer_released`, `pointer_wheel([p])`, `modifiers([p])`, `modifier_down(n,[p])`.

### 4.4 `audio` — Synth, Sequencer & PCM
`play(src,...)`, `play_sfx(name,[freq],[vol],[pan],[prio])`, `play_note(ch,patch,note,dur,[vol],[pan])`, `play_music(path,[loop])`, `stop_music()`, `pause_music()`, `resume_music()`, `is_music_playing()`, `push_pcm(bytes)`, `clear_pcm()`, `pcm_buffered()`, `is_pcm_active()`, `set_master_volume`/`get_master_volume`, `set_music_volume`/`get_music_volume`, `set_sfx_volume`/`get_sfx_volume`, `set_pcm_volume`/`get_pcm_volume`, `set_muted`/`is_muted`.

### 4.5 `fs` — Virtual Filesystem
`read(p)`, `write(p,d)`, `append(p,d)`, `delete(p)`, `exists(p)`, `list(p)`, `mkdir(p,[parents])`, `rmdir(p,[rec])`, `copy(s,d)`, `move(s,d)` (`rename`), `stat(p)`, `mounts()`.

### 4.6 `sys` — System, Memory, Packaging & Clipboard
`version()`, `arch()`, `platform()`, `uptime()`, `time()`, `tick()`, `client_id()`, `exit([code])`, `reboot()`, `cycles_remaining()`, `memory_used()`, `memory_limit()`, `memory_info()`, `gc()`, `unpack_sapp(p,[sec])`, `unpack_slib(p,[sec])`, `pack_sapp(src,[out],[opts])`, `sapp_info(p)`, `get_clipboard()`, `set_clipboard(t)`.

### 4.7 `term`, `proc`, `ipc`, `net`, `web`, `git`
- **`term`:** `write`, `print`, `clear`, `clear_line`, `set_cursor`, `get_cursor`, `get_size`, `set_cursor_visible`, `set_color`, `set_prompt`, `get_prompt`, `print_prompt`, `set_cwd`, `get_cwd`, `set_mode`, `render`, `read_line`, `has_input`, `set_visible`, `is_visible`.
- **`proc` & `ipc`:** `proc.self`, `proc.list`, `proc.spawn`, `proc.suspend`, `proc.resume`, `proc.terminate`, `proc.restart`, `ipc.send`, `ipc.recv`, `ipc.pending`.
- **`net`:** `resolve`, `http_get`, `http_post`, `poll`, `cancel`, `udp_bind`, `udp_send`, `udp_recv`, `udp_close`.
- **`web`:** `is_available`, `open`, `close`, `navigate`, `back`, `forward`, `reload`, `stop`, `resize`, `scroll_to`, `exit_fullscreen`, `mouse`, `wheel`, `key`, `capture_html`, `take_html`, `poll`, `draw_frame`, `pump_audio`.
- **`git`:** `is_available`, `exec`, `spawn`, `poll`, `cancel`.

### 4.8 `world`, `entity`, `storage`, `memory`, `media`, `dbg`
- **`world`:** `set_focus`, `is_resident`, `get_stage`, `get_resident_count`, `get_tile`, `set_tile`, `is_solid`, `get_height`, `set_camera`, `get_camera`.
- **`entity`:** `spawn`, `despawn`, `is_valid`, `get_pos`, `set_pos`, `get_kind`, `count`, `find_in_radius`, `find_in_rect`.
- **`storage`:** `save(slot, data)`, `load(slot)`, `delete(slot)`, `list()`, `get_quota_used()`.
- **`memory`:** `read_u8/16/32`, `write_u8/16/32`, `read_block`, `write_block`, `allocate`, `free`, `get_info`, `copy`.
- **`media`:** `open`, `play`, `pause`, `stop`, `close`, `seek`, `set_loop`, `status`, `render`, `convert`, `start_convert`, `poll_convert`, `has_ffmpeg`.
- **`dbg`:** `attach`, `detach`, `set_breakpoints`, `set_mode`, `status`, `stack`, `locals`.

### 4.9 ROM Libraries (`task`, `hotkeys`, `ui`, `app`)
- **`task`:** `task.spawn(fn, [name])`, `task.yield()`, `task.sleep(ms)`, `task.kill(id)`, `task.kill_user_tasks()`.
- **`hotkeys`:** `hotkeys.register(item_or_list)`, `hotkeys.clear()`, `hotkeys.list()`.
- **`ui`:** `ui.create_window(opts)`, `ui.mark_dirty()`, `ui.alert`, `ui.show_context_menu`, `ui.focus_window`, `ui.list_windows`, `ui.get_clipboard`/`set_clipboard`, `ui.set_cursor`, `ui.set_game_mode`, `ui.set_font`/`get_font_mode`.
- **`app` & `require`:** `app.launch(path, [opts])`, `app.current_sapp()`, `app.read_asset(section)`, `require(mod)` (checks `.sapp` `/<mod>.lua` & `/lib/<mod>.lua` first, then `user://lib/`, `sys://lib/`, `rom://lib/`).

---

## 5. Development Guide & Implementation Examples

### 5.1 Example: 2D Game Loop with Interpolated Motion & Audio
```lua
local px, py = 120, 72
local prev_x, prev_y = px, py

function init()
    vdp.clear_plane1(40)
end

function update()
    prev_x, prev_y = px, py
    local spd = 2
    if input.button_down("LEFT")  then px = px - spd end
    if input.button_down("RIGHT") then px = px + spd end
    if input.button_down("UP")    then py = py - spd end
    if input.button_down("DOWN")  then py = py + spd end

    if input.button_pressed("A") then
        audio.play_sfx("blip", 880, 0.6, 0.0)
    end
end

function render(alpha)
    local rx = prev_x + (px - prev_x) * alpha
    local ry = prev_y + (py - prev_y) * alpha
    vdp.clear_plane1(40)
    vdp.fill_rect(math.floor(rx) - 4, math.floor(ry) - 4, 8, 8, 23, 1)
    vdp.clear_rect(0, 0, 720, 24, 3)
    vdp.draw_text("POS: " .. math.floor(rx) .. "," .. math.floor(ry), 8, 8, 1, 47, 3)
end
```

### 5.2 Example: True 3D Textured Scene with Hardware Z-Buffer
```lua
local tex_id
local angle = 0

-- Unit cube vertices (8 corners)
local CUBE_VERTS = {
    -1,-1,-1,  1,-1,-1,  1, 1,-1, -1, 1,-1,
    -1,-1, 1,  1,-1, 1,  1, 1, 1, -1, 1, 1,
}
local FACES = {
    { 1, 2, 3, 4, 6 }, -- Front (band 6)
    { 6, 5, 8, 7, 4 }, -- Back  (band 4)
    { 5, 1, 4, 8, 5 }, -- Left  (band 5)
    { 2, 6, 7, 3, 5 }, -- Right (band 5)
    { 4, 3, 7, 8, 7 }, -- Top   (band 7)
    { 5, 6, 2, 1, 3 }, -- Bottom(band 3)
}

function init()
    tex_id = assert(vdp.load_texture("rom://icons/apollo.simg"))
    vdp.set_depth_fog(6.0, 20.0)
end

function update()
    angle = angle + 0.04
end

function render(_alpha)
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
Package in Hephaestus Terminal: `pack user://my_app user://apps/hello.sapp`.

### 5.4 Example: Async HTTP + Cooperative `task` Coroutine
```lua
task.spawn(function()
    local req_id, err = net.http_get("https://example.com", 5000)
    if not req_id then print("HTTP ERR: " .. tostring(err)); return end
    while true do
        local st, resp = net.poll(req_id)
        if st == "completed" then
            print("Status: " .. tostring(resp.status_code) .. " | Bytes: " .. #(resp.body or ""))
            break
        elseif st ~= "pending" then
            print("Request failed: " .. tostring(st))
            break
        end
        task.sleep(50)
    end
end, "http_demo")
```

### 5.5 Example: NVRAM Save / Load
```lua
local ok, err = storage.save(0, "level=3;score=12500")
if not ok then print("Save failed: " .. tostring(err)) end

local data = storage.load(0)
if data then print("Loaded save: " .. data) end
```

### 5.6 Building, Packaging & Testing on Windows (MSVC)
Run from **Developer PowerShell for VS 2022** (or initialize `vcvars64.bat` so `cl.exe` is on `PATH` for `zstd-sys`):
```powershell
# 1. Rebuild embedded ROM .sapp / .slib packages after editing rom/bin/*.lua or rom/lib/*.lua
cargo run -p sc32-scart --bin make_rom_apps

# 2. Build & run SC-32 host binary (run from SC-32 root so user:// resolves to ./user)
cargo build --release --bin sc32
.\target\release\sc32.exe

# 3. Run subsystem test suites
cargo test -p sc32-vdp
cargo test -p sc32-core --test git_and_apollo_wallpaper_test
```
