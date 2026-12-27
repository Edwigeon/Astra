# SC-32 / SC-OS Lua API Reference

Comprehensive reference for all native Lua APIs (`sc32.*` and global aliases) and resident ROM libraries (`task`, `hotkeys`, `ui`) available to cartridges, desktop apps, and user scripts on the **Saturnus Cosmos (SC-32)**.

---

## 1. Execution Model & Globals

### Global Namespace Aliases
All native subsystems are exposed both under the root `sc32` table and as top-level globals:

| Global | `sc32` Path | Subsystem |
| :--- | :--- | :--- |
| `vdp`, `gfx` | `sc32.vdp`, `sc32.gfx` | Video Display Processor (2D shapes, text, images, video, palette, transitions) |
| `input` | `sc32.input` | Virtual controller buttons, pointer/mouse, and keyboard modifiers |
| `audio` | `sc32.audio` | Lanthorn APU (SFX, `.lpsq` music, note synth, PCM streaming, mixer) |
| `fs` | `sc32.fs` | Virtual Filesystem (`rom://`, `sys://`, `user://`, `ram://`, `cart://`) |
| `sys` | `sc32.sys` | System telemetry, cycle/memory accounting, clipboard, lifecycle |
| `term`, `print` | `sc32.term` | Plane 3 text terminal I/O and cursor control |
| `proc`, `ipc` | `sc32.proc`, `sc32.ipc` | Isolated process management and inter-process mailboxes |
| `net` | `sc32.net` | Async HTTP/DNS, UDP sockets, media transcoding |
| `web` | `sc32.web` | Host offscreen WebEngine browser bridge |
| `git` | `sc32.git` | Host Git CLI bridge (sync & async) |
| `media` | `sc32.media` | Unified audio/video playback & FFmpeg conversion engine |
| `world`, `map` | `sc32.world`, `sc32.map` | Tilemap & chunk residency bridge |
| `entity`, `scp` | `sc32.entity`, `sc32.scp` | Spatial coprocessor (SCP) entity registry & spatial queries |
| `storage`, `project` | `sc32.storage`, `sc32.project` | Slot-based persistent save storage (`0..255`) |
| `memory` | `sc32.memory` | Virtual SysRAM read/write/allocate/copy bridge |
| `task` | — | Cooperative coroutine scheduler (`rom://lib/std.lua`) |
| `hotkeys` | — | System & app hotkey registry (`rom://lib/std.lua`) |
| `ui` | — | SC-OS Desktop window manager & widget toolkit (`rom://lib/ui.lua`) |

### Cartridge / Process Callbacks
When running as a standalone cartridge or isolated process:
- `sc32_tick(dt, tick)` — Called at the simulation tick rate (15 Hz). `dt` is delta seconds (`number`), `tick` is the monotonic tick counter (`integer`).
- `sc32_render(alpha)` — Called on render frames with interpolation factor `alpha` (`0.0..1.0`), using an isolated per-frame render cycle budget.

---

## 2. Video Display Processor (`vdp` / `gfx`)

### Display Planes & Resolution
- **Plane 1 (`240 × 144`)**: Retro / world pixel plane (upscaled 3× during compositing).
- **Plane 2 (`720 × 432`)**: High-definition detail / desktop window plane.
- **Plane 3 (`720 × 432`)**: High-definition interface / overlay / terminal plane.

### Palette & Color Constants
The hardware uses the **S144** palette (`0..143`), divided into three 48-color tiers:
- **Tier 0 (`0..47`)**: Base S48 Palette (`vdp.TONE_BASE = 0`)
- **Tier 1 (`48..95`)**: Shadow Tier (`vdp.TONE_SHADOW = 1`)
- **Tier 2 (`96..143`)**: Highlight / Radiance Tier (`vdp.TONE_HIGHLIGHT = 2`)
- **Constants**: `vdp.S48_PALETTE_SIZE` (`48`), `vdp.S144_PALETTE_SIZE` (`144`)

Common S48 base indices:
- `40`: Void Black, `41`: Deep Charcoal, `42`: Gunmetal, `43`: Stone Gray, `44`: Silver Gray, `45`: Pale Slate, `46`: Warm Parchment, `47`: White
- `16..19`: Crimson, `20..23`: Amber, `24..27`: Verdant, `28..31`: Azure, `32..35`: Arcane, `36..39`: Rose

| Function | Description |
| :--- | :--- |
| `vdp.to_shadow(pal_idx) -> integer` | Maps a base S48 index (`0..47`) to its Tier 1 shadow index (`48..95`). |
| `vdp.to_highlight(pal_idx) -> integer` | Maps a base S48 index (`0..47`) to its Tier 2 highlight index (`96..143`). |
| `vdp.to_base(pal_idx) -> integer` | Maps any S144 index (`0..143`) back to its Tier 0 base index (`0..47`). |
| `vdp.tone(pal_idx, tone) -> integer` | Alias `vdp.resolve_color`. Applies `tone` (`0`=Base, `1`=Shadow, `2`=Highlight). |
| `vdp.get_palette_rgb(pal_idx) -> r, g, b` | Returns 8-bit RGB values (`0..255`) for `pal_idx % 144`. |

### 2D Shapes, Text & Clipping
*(Unless specified, `plane` defaults to the current target plane.)*

| Function | Description |
| :--- | :--- |
| `vdp.fill_rect(x, y, w, h, pal_idx, [plane])` | Draws a filled rectangle using palette index `0..143`. |
| `vdp.fill_rect_dither(x, y, w, h, pal_idx, [opacity], [plane])` | Draws a Bayer-dithered filled rectangle (`opacity` `0..15`, default `8`). |
| `vdp.draw_rect(x, y, w, h, pal_idx, [plane])` | Draws a 1px outline rectangle. |
| `vdp.clear_rect(x, y, w, h, [plane])` | Clears a rectangle to transparent (or Plane 1 clear). |
| `vdp.draw_panel(x, y, w, h, border_col, fill_col, [plane])` | Draws a bordered UI panel. |
| `vdp.draw_text(text, x, y, scale, [pal_idx], [plane], [font])` | Draws text (`scale >= 1`, `pal_idx` `0..47` default `47`, `font` `"ui"` or `"bios"`). |
| `vdp.set_font(name)` / `vdp.get_font() -> string` | Sets or gets default font style (`"ui"` / `"sans"` / `"crisp"` or `"bios"`). |
| `vdp.draw_glyph(codepoint, x, y, scale, pal_idx, [plane])` | Draws a single glyph by codepoint. |
| `vdp.set_clip(x, y, w, h, [plane])` | Sets the clipping rectangle on the target plane. |
| `vdp.clear_clip([plane])` | Clears the clipping rectangle on the target plane. |

### Sprites, Images & Video

| Function | Description |
| :--- | :--- |
| `vdp.draw_sprite(id, x, y, scale, [opacity])` | Draws a loaded sprite (`opacity` `0..15`, default `15`). |
| `vdp.draw_image(path, [x], [y], [plane], [mode], [dither]) -> bool, err` | Draws a `.simg`/`.png`/`.jpg`/`.gif` image (`mode`: `"fit"`, `"cover"`, `"stretch"`, `"tile"`, `"clip"`). |
| `vdp.draw_thumbnail(path, x, y, w, h, [plane]) -> bool, err` | Draws an image scaled into `(x, y, w, h)`. |
| `vdp.draw_image_rect(path, vx, vy, vw, vh, [plane], [zoom_pct], [pan_x], [pan_y]) -> bool, err` | Draws a panned/zoomed image inside a viewport rect. |
| `vdp.draw_cursor(path, x, y, [plane]) -> bool, err` | Draws a cursor image at `(x, y)`. |
| `vdp.save_image(path, [plane]) -> bool, err` | Saves a plane framebuffer to an image file. |
| `vdp.convert_image(src, dst, [plane], [mode], [dither], [compress]) -> bool, err` | Converts an image between formats (e.g., PNG to `.simg`). |
| `vdp.get_video_info(path) -> table \| (nil, err)` | Returns metadata table for a `.svid` video. |
| `vdp.draw_video_frame(path, x, y, [plane], [push_audio]) -> has_more, frame_idx` | Decodes and draws the next `.svid` frame. |
| `vdp.close_video(path)` | Closes and resets a `.svid` video stream. |

### Presentation, Planes & Camera

| Function | Description |
| :--- | :--- |
| `vdp.set_target_plane(plane)` / `vdp.get_target_plane() -> integer` | Sets or gets default target plane (`1`, `2`, or `3`). |
| `vdp.set_plane1_pixel(x, y, pal_idx)` / `vdp.get_plane1_pixel(x, y) -> integer` | Direct `240 × 144` Plane 1 pixel read/write. |
| `vdp.clear_plane1([pal_idx])` | Clears Plane 1 to `pal_idx` (default `40`). |
| `vdp.set_camera(x, y)` / `vdp.get_camera() -> x, y` | Sets or gets camera offset. |
| `vdp.set_opacity(target, opacity)` | Sets opacity (`0..15`) on a plane (`1..3`), sprite name, or sprite table. |
| `vdp.set_plane_opacity(plane, opacity)` / `vdp.get_plane_opacity(plane) -> integer` | Sets or gets plane opacity (`0..15`). |
| `vdp.fade_plane(plane, from, to, duration_ms, [easing])` | Animates plane opacity (also accepts options table `{from, to, duration, easing}`). |
| `vdp.fade_sprite(name_or_tbl, from, to, duration_ms, [easing])` | Animates sprite opacity. |
| `vdp.get_sprite_opacity(name_or_tbl) -> integer` | Gets sprite opacity (`0..15`). |
| `vdp.set_global_fade(fade)` / `vdp.get_global_fade() -> integer` | Sets or gets global screen fade level. |
| `vdp.fade_screen(from, to, duration_ms, [easing])` | Animates global screen fade. |
| `vdp.shake_screen(intensity, duration_ms)` | Triggers screen shake (also accepts `{intensity, duration}`). |
| `vdp.transition(name, duration_ms, [direction], [easing])` | Starts a named screen transition. |
| `vdp.start_wipe(opts)` / `vdp.cancel_transition()` / `vdp.reset_presentation()` | Wipe transition, cancel active transition, or reset presentation state. |
| `vdp.is_animating() -> boolean` | Returns `true` if any presentation fade/transition is active. |

---

## 3. Input (`input`)

### Virtual Buttons
Button names (case-insensitive) or indices (`0..11`):
- `"UP"` / `"DPAD_UP"` (`0`), `"DOWN"` / `"DPAD_DOWN"` (`1`), `"LEFT"` / `"DPAD_LEFT"` (`2`), `"RIGHT"` / `"DPAD_RIGHT"` (`3`)
- `"A"` / `"ACTION_A"` (`4`), `"B"` / `"ACTION_B"` (`5`), `"X"` / `"ACTION_X"` (`6`), `"Y"` / `"ACTION_Y"` (`7`)
- `"L1"` / `"LB"` (`8`), `"R1"` / `"RB"` (`9`), `"START"` (`10`), `"SELECT"` (`11`)

`player_idx` is optional (`0..3`, default `0`).

| Function | Description |
| :--- | :--- |
| `input.button_down(btn, [player_idx]) -> boolean` | `true` while held. |
| `input.button_pressed(btn, [player_idx]) -> boolean` | Alias `button_just_pressed`. `true` on the tick pressed. |
| `input.button_released(btn, [player_idx]) -> boolean` | Alias `button_just_released`. `true` on the tick released. |
| `input.pointer_pos([player_idx]) -> x, y` | Screen coordinates (`0..720`, `0..432`). |
| `input.pointer_down([mouse_btn], [player_idx]) -> boolean` | `mouse_btn`: `"LEFT"`, `"RIGHT"`, `"MIDDLE"` (default `"LEFT"`). |
| `input.pointer_pressed([mouse_btn], [player_idx]) -> boolean` | Alias `pointer_just_pressed`. |
| `input.pointer_released([mouse_btn], [player_idx]) -> boolean` | Alias `pointer_just_released`. |
| `input.pointer_wheel([player_idx]) -> dx, dy` | Scroll wheel delta. |
| `input.modifiers([player_idx]) -> table` | Returns active modifier state (`shift`, `ctrl`, `alt`, `super`). |
| `input.modifier_down(name, [player_idx]) -> boolean` | Checks a specific modifier key. |

---

## 4. Audio (`audio`)

| Function | Description |
| :--- | :--- |
| `audio.play(src, ...)` | Dispatches to `play_music` if `src` ends with `.lpsq`, otherwise `play_sfx`. |
| `audio.play_sfx(name, [freq], [vol], [pan], [priority]) -> boolean` | Plays synthesized SFX (e.g. `"blip"`). `vol` `0..1`, `pan` `-1..1`, `priority` `0..255`. |
| `audio.play_note(channel, patch, note, duration, [vol], [pan]) -> boolean` | Plays a musical note (e.g. `"C4"`, `"A#3"`) on a synth channel. |
| `audio.play_music(path, [loop]) -> boolean` | Plays an `.lpsq` music track (`loop` default `true`). |
| `audio.stop_music()` / `audio.pause_music()` / `audio.resume_music()` | Controls `.lpsq` music playback. |
| `audio.is_music_playing() -> boolean` | Returns `true` if music is currently playing. |
| `audio.push_pcm(bytes)` / `audio.clear_pcm()` | Pushes stereo `i16` LE PCM bytes or clears the PCM buffer. |
| `audio.pcm_buffered() -> integer` / `audio.is_pcm_active() -> boolean` | Queries buffered PCM samples/bytes and active state. |
| `audio.set_master_volume(v)` / `audio.get_master_volume() -> number` | Master volume (`0.0..1.0`). |
| `audio.set_music_volume(v)` / `audio.get_music_volume() -> number` | Music volume (`0.0..1.0`). |
| `audio.set_sfx_volume(v)` / `audio.get_sfx_volume() -> number` | SFX volume (`0.0..1.0`). |
| `audio.set_pcm_volume(v)` / `audio.get_pcm_volume() -> number` | PCM stream volume (`0.0..1.0`). |
| `audio.set_muted(bool)` / `audio.is_muted() -> boolean` | Global audio mute toggle. |

---

## 5. Virtual Filesystem (`fs`)

Paths use drive prefixes: `rom://` (read-only firmware), `sys://` (read-only system), `user://` (read/write persistent), `ram://` (read/write volatile), `cart://` (mounted cartridge).

| Function | Description |
| :--- | :--- |
| `fs.read(path) -> string \| (nil, err)` | Reads entire file contents. |
| `fs.write(path, data) -> true \| (nil, err)` | Writes/overwrites file. |
| `fs.append(path, data) -> true \| (nil, err)` | Appends data to file. |
| `fs.delete(path) -> true \| (nil, err)` | Deletes a file. |
| `fs.exists(path) -> boolean` | Checks if path exists. |
| `fs.list(path) -> table \| (nil, err)` | Returns array of `{ name, is_dir, size }`. |
| `fs.mkdir(path, [parents]) -> true \| (nil, err)` | Creates a directory. |
| `fs.rmdir(path, [recursive]) -> true \| (nil, err)` | Removes a directory. |
| `fs.copy(src, dst) -> true \| (nil, err)` | Copies a file. |
| `fs.move(src, dst) -> true \| (nil, err)` | Alias `fs.rename`. Moves/renames a file or directory. |
| `fs.stat(path) -> table \| (nil, err)` | Returns file metadata (`size`, `is_dir`, etc.). |
| `fs.mounts() -> table` | Lists mounted virtual drives. |

---

## 6. System & Telemetry (`sys`)

| Function | Description |
| :--- | :--- |
| `sys.version() -> string` | OS/firmware version (`"1.0.0"`). |
| `sys.arch() -> string` / `sys.platform() -> string` | Architecture and host platform strings. |
| `sys.uptime() -> number` | Simulation uptime in milliseconds. |
| `sys.time() -> integer` | Host wall-clock Unix timestamp (seconds). |
| `sys.tick() -> integer` | Current simulation tick counter. |
| `sys.client_id() -> integer` | Current process `ClientId`. |
| `sys.exit([code])` / `sys.reboot()` | Terminates script/process or triggers VM soft reboot. |
| `sys.cycles_remaining() -> integer` | Remaining virtual CPU cycles in current tick budget. |
| `sys.memory_used() -> integer` / `sys.memory_limit() -> integer` | Lua heap usage and ceiling in bytes. |
| `sys.memory_info() -> table` | `{ heap_used, heap_peak, heap_limit, sysram_total, sysram_app_total, sysram_used }`. |
| `sys.gc() -> integer` | Runs a full Lua garbage collection cycle and returns `heap_used`. |
| `sys.unpack_sapp(path, [section])` / `sys.unpack_slib(path, [section])` | Unpacks a section (default `entry_point` / `/main.lua`) from a `.sapp` or `.slib` container. |
| `sys.pack_sapp(src_path, [out_path], [opts]) -> true, info \| (nil, err)` | Packages a single `.lua` file or a project directory (recursively) into a Zstd-compressed `.sapp` (`out_path` defaults to `user://apps/<name>.sapp`). Reads optional `manifest.lua` in directory mode; `opts`: `{ id, title, author, version, entry }`. |
| `sys.sapp_info(path) -> table \| (nil, err)` | Reads `.sapp` metadata `{ id, title, author, version, entry, description, has_icon }` (including `/manifest.lua` `description` and `/icon.simg` presence). |
| `sys.get_clipboard() -> string` / `sys.set_clipboard(text)` | Reads or writes the system clipboard. |

---

## 7. Terminal (`term` & `print`)

| Function | Description |
| :--- | :--- |
| `term.write(text)` / `term.print(text)` | Writes text to the terminal (global `print` aliases `term.print`). |
| `term.clear()` / `term.clear_line()` | Clears screen or current line. |
| `term.set_cursor(col, row)` / `term.get_cursor() -> col, row` | Sets or gets cursor position. |
| `term.get_size() -> cols, rows` | Terminal grid dimensions. |
| `term.set_cursor_visible(bool)` / `term.set_color(fg, [bg])` | Toggles cursor visibility and sets S48 text colors. |
| `term.set_prompt(str)` / `term.get_prompt() -> string` / `term.print_prompt()` | Manages shell prompt string. |
| `term.set_cwd(path)` / `term.get_cwd() -> string` | Gets or sets terminal working directory. |
| `term.set_mode(mode)` / `term.render()` | Sets terminal mode and forces terminal render. |
| `term.read_line() -> string \| nil` / `term.has_input() -> boolean` | Non-blocking line input polling. |
| `term.set_visible(bool)` / `term.is_visible() -> boolean` | Shows or hides the Plane 3 terminal overlay. |

---

## 8. Processes & IPC (`proc`, `ipc`)

| Function | Description |
| :--- | :--- |
| `proc.self() -> table` | Info about the current process (`pid`, `name`, etc.). |
| `proc.list() -> table` | Lists active processes. |
| `proc.spawn(path, [opts]) -> pid \| (nil, err)` | Spawns an isolated `.lua` or `.sapp` process. |
| `proc.suspend(pid)` / `proc.resume(pid)` | Suspends or resumes a process. |
| `proc.terminate(pid)` / `proc.restart(pid)` | Terminates or restarts a process. |
| `ipc.send(target_pid, topic, payload) -> boolean` | Sends an asynchronous message to a process mailbox. |
| `ipc.recv() -> table \| nil` | Pops next message `{ from, topic, payload }` from mailbox. |
| `ipc.pending() -> integer` | Number of unread messages in mailbox. |

---

## 9. Networking, WebEngine & Git (`net`, `web`, `git`)

### `net` (Async HTTP, DNS, UDP)
| Function | Description |
| :--- | :--- |
| `net.resolve(host) -> table \| (nil, err)` | Resolves hostname to IP address list. |
| `net.http_get(url, [timeout_ms], [headers]) -> req_id \| (nil, err)` | Starts async HTTP GET request. |
| `net.http_post(url, body, [timeout_ms]) -> req_id \| (nil, err)` | Starts async HTTP POST request. |
| `net.poll(req_id) -> status, response_or_err` | `status`: `"pending"`, `"completed"`, `"failed"`, `"timed_out"`, `"cancelled"`. |
| `net.cancel(req_id) -> true \| (nil, err)` | Cancels an in-flight request. |
| `net.udp_bind(addr) -> sock_id \| (nil, err)` | Binds a UDP socket (default `"0.0.0.0:0"`). |
| `net.udp_send(sock_id, addr, data)` / `net.udp_recv(sock_id)` / `net.udp_close(sock_id)` | UDP datagram I/O. |
| `net.transcode(src, dst, ...)` | Network/media transcoding helper. |

### `web` (Offscreen WebEngine)
| Function | Description |
| :--- | :--- |
| `web.is_available([path]) -> bool, info` | Checks if host WebEngine helper is available. |
| `web.open(w, h, [path], [sw], [sh]) -> session_id` / `web.close(id)` | Opens/closes an offscreen browser session. |
| `web.navigate(id, url)` / `web.back(id)` / `web.forward(id)` / `web.reload(id)` / `web.stop(id)` | Page navigation controls. |
| `web.resize(id, w, h, [sw], [sh])` / `web.scroll_to(id, y)` / `web.exit_fullscreen(id)` | Viewport control. |
| `web.mouse(id, kind, x, y, [btn])` / `web.wheel(id, x, y, dx, dy)` / `web.key(id, key, [special])` | Input forwarding. |
| `web.capture_html(id)` / `web.take_html(id) -> string \| nil` | Captures rendered page HTML. |
| `web.poll(id) -> table \| nil` | Polls browser events/status. |
| `web.draw_frame(id, x, y, w, h, [plane])` / `web.pump_audio(id) -> integer` | Renders browser framebuffer & pumps 11,025 Hz stereo PCM audio. |

### `git` (Host Git Bridge)
| Function | Description |
| :--- | :--- |
| `git.is_available() -> bool, ver_or_err` | Checks host `git` availability. |
| `git.exec(cwd, args, [stdin]) -> ok, stdout, stderr, code` | Runs a synchronous git command. |
| `git.spawn(cwd, args, [stdin]) -> job_id \| (nil, err)` | Spawns an async git job. |
| `git.poll(job_id) -> status, out_chunk, err_chunk, progress, code` | Polls an async git job. |
| `git.cancel(job_id) -> boolean` | Terminates a spawned git job. |

---

## 10. World, Entities, Storage, Memory & Media

### `world` / `map`
- `set_focus(cx, cy)`, `is_resident(cx, cy) -> bool`, `get_stage(cx, cy) -> string`, `get_resident_count() -> int`
- `get_tile(wx, wy, [layer]) -> int`, `set_tile(wx, wy, tile, [layer])`, `is_solid(wx, wy) -> bool`, `get_height(wx, wy) -> int`
- `set_camera(x, y)`, `get_camera() -> x, y`

### `entity` / `scp`
- `spawn(kind, x, y, [is_ai], [is_solid]) -> handle`, `despawn(handle)`, `is_valid(handle) -> bool`
- `get_pos(handle) -> x, y`, `set_pos(handle, x, y) -> bool`, `get_kind(handle) -> int`, `count() -> total, ai`
- `find_in_radius(x, y, r) -> handles`, `find_in_rect(min_x, min_y, max_x, max_y) -> handles`

### `storage` / `project` (Slots `0..255`)
- `save(slot, string_data) -> bool, err`
- `load(slot) -> string_data \| (nil, err)`
- `delete(slot) -> bool`, `list() -> table`, `get_quota_used()` / `quota() -> integer`

### `memory` (Virtual SysRAM)
- `read_u8(addr)`, `write_u8(addr, v)`, `read_u16(addr)`, `write_u16(addr, v)`, `read_u32(addr)`, `write_u32(addr, v)`
- `read_block(addr, len) -> string, err`, `write_block(addr, data) -> bool, err`
- `allocate(size) -> handle, addr, err`, `free(handle) -> bool, err`, `get_info(handle) -> addr, size, active`, `copy(src, dst, len) -> bool, err`

### `media` (Unified Playback & Conversion)
- `open(path) -> status_tbl \| (nil, err)`, `play(path)`, `pause(path)`, `stop(path)`, `close(path)`
- `seek(path, ms)`, `set_loop(path, bool)`, `status(path) -> status_tbl \| nil`, `render(path, x, y, w, h, [plane])`
- `convert(src, dst, [opts]) -> bool, summary`, `start_convert(src, dst, [opts]) -> job_id`, `poll_convert(job_id)`, `has_ffmpeg() -> bool`

---

## 11. ROM Standard Libraries (`task`, `hotkeys`, `ui`)

### `task` (`rom://lib/std.lua`)
- `task.spawn(fn, [name]) -> task_id`: Spawns a cooperative coroutine ticked by `sh.tick()`.
- `task.yield()`: Yields execution until the next tick.
- `task.sleep(ms)`: Yields for `ms` milliseconds (via `sys.uptime()`).
- `task.kill(task_id)` / `task.kill_user_tasks() -> count`: Terminates tasks.

### `hotkeys` (`rom://lib/std.lua`)
- `hotkeys.register({ key = "[Ctrl+S]", desc = "Save" })` (or list of items)
- `hotkeys.clear()` / `hotkeys.list() -> table`

### `ui` (`rom://lib/ui.lua`, Desktop Window Toolkit)
- `ui.create_window(opts) -> win`: Creates a managed Plane 2 window.
  - `opts`: `{ title, x, y, w, h, min_w, min_h, closable, resizable, frameless, skip_taskbar, close_on_blur, workspace, sticky }`
  - Methods: `win:client_rect() -> cx, cy, cw, ch`, `win:fit_rect(sw, sh, mode)`, `win:add_button(...)`, `win:close()`, `win:resize(w, h)`
  - Callbacks: `win.on_draw(w, cx, cy, cw, ch)`, `win.on_60hz_frame(w)`, `win.on_background_tick(w)`, `win.on_key(w, key, is_special)`, `win.on_click(w, lx, ly)`, `win.on_mouse_down`, `win.on_mouse_move`, `win.on_mouse_up`, `win.on_scroll`, `win.on_right_click`, `win.on_resize`, `win.on_close`
- `ui.mark_dirty()` / `ui.alert(title, msg, type)` / `ui.show_context_menu(x, y, items)` / `ui.focus_window(id)` / `ui.list_windows()`
- `ui.get_clipboard()` / `ui.set_clipboard(text)` / `ui.set_cursor(kind)`
- `ui.set_game_mode(enabled, [win])` / `ui.set_font(mode)` / `ui.get_font_mode() -> string`

### `app` & `.sapp` Module Resolution (`rom://lib/std.lua`)
- `app.launch(path, [opts]) -> true, id \| (nil, err)`: Launches a `.lua` script or `.sapp` container (`opts`: `{ name, game_mode, isolated }`).
- `app.current_sapp() -> string | nil`: Returns the active `.sapp` path when executing inside a `.sapp`.
- `app.read_asset(section_path) -> string | (nil, err)`: Reads a bundled section (e.g. `"/bgm.lpsq"`, `"/sprites.simg"`) from the active `.sapp`.
- `require(mod_name)`: When running inside a `.sapp`, checks `/<mod>.lua` and `/lib/<mod>.lua` inside the `.sapp` first before cascading through `user://lib/`, `sys://lib/`, and `rom://lib/`.

---

## 12. Gated Lua Debugger (`dbg` / `sc32.dbg`)

Provides safe coroutine-based line breakpoints, stepping, and read-only stack/variable inspection without exposing raw Lua `debug`.

| Function | Description |
| :--- | :--- |
| `dbg.attach(co, [source_filter]) -> true` | Attaches the debug hook (`LUA_MASKLINE \| LUA_MASKCOUNT`) to coroutine `co`. |
| `dbg.detach() -> true` | Detaches the debug hook and restores normal cycle-only metering. |
| `dbg.set_breakpoints(lines_tbl) -> true` | Sets active 1-based breakpoint line numbers from an array `{ 10, 25, ... }`. |
| `dbg.set_mode(mode) -> true` | Sets stepping mode: `"continue"`, `"step_into"`, `"step_over"`, `"step_out"`, or `"pause"`. |
| `dbg.status() -> table` | Returns `{ enabled, paused_line, paused_source, call_depth }`. |
| `dbg.stack(co) -> table` | Returns call stack frames `{ { level, name, what, source, line }, ... }`. |
| `dbg.locals(co, [level]) -> table` | Returns local variables `{ { name, value, type }, ... }` at stack `level` (default `0`). |
| `dbg.upvalues(co, [level]) -> table` | Returns upvalues `{ { name, value, type }, ... }` at stack `level` (default `0`). |

---

## 13. In-OS Tooling (`Clio` & `Hephaestus Shell`)

### Clio Lua IDE (`rom://apps/edit.sapp`)
- **Menu Bar**: `File` (`New`, `Open Path`, `Focus Path`, `Save`, `Build .sapp`, `Close`), `Edit` (`Find`, `Find Next`, `Autocomplete`, `Select All`, `Copy`, `Cut`, `Paste`), `Run` (`Run Script`, `Run (Game Mode)`, `Debug Script`, `Step Over`, `Step Into`, `Step Out`, `Stop Debug`, `Toggle Breakpoint`, `Check Syntax`, `Toggle Output`, `Clear Output`), `View` (`Hide/Show Path Bar`, `Show/Hide Output`, `Syntax: ON/OFF`, `Font: UI/BIOS`, `Toggle Fullscreen`).
- **Lua Support**: Per-line syntax highlighting for `.lua` files and floating API/buffer autocomplete (`Ctrl+Space` or `.` / `:` / 2+ char prefix).
- **Shortcuts**: `F5` (Run / Continue), `F7` (Check Syntax), `F8` (Toggle Output/Vars/Stack Drawer), `F9` (Debug Script), `F10` (Step Over), `F11` (Step Into).
- **Smart `File -> Build .sapp`**: Walks up from the open file to locate `manifest.lua` or `main.lua` and packages the whole project directory (or single file if at drive root) into `user://apps/<name>.sapp`.
  - Optional `manifest.lua` fields: `title`, `description` (shown as subtitle in the Applications menu), `id`, `author`, `version`, `entry`.
  - Optional `/icon.simg` (32×32): automatically displayed in the Applications menu for `.sapp` packages in `user://apps/` and `sys://apps/`.

### Hephaestus Shell `pack` Command
- `pack <file.lua | dir> [out.sapp] [title]`: Packages a single `.lua` file or project directory into a `.sapp` container (defaulting to `user://apps/<name>.sapp`, directly runnable by name from the shell).
