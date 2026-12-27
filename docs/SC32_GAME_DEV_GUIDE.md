# Writing Games & Programs for the Saturnus Cosmos (SC-32)

This guide explains the **SC-32** virtual console architecture and best practices for writing smooth, deterministic Lua 5.4.6 games and desktop applications (like **Astra**).

---

## 1. Hardware & Runtime Envelope

SC-32 enforces fixed, deterministic hardware quotas across all host platforms:

| Resource | Limit | Notes |
| :--- | :--- | :--- |
| **Scripting VM** | Lua 5.4.6 (sandboxed) | `io`, `os`, `package`, `debug` are stripped; use `fs`, `sys`, `dbg`. |
| **Lua Heap Ceiling** | `4 MiB` (`4,194,304` B) | Enforced by custom allocator; exceeding raises `LUA_ERRMEM`. |
| **Master Virtual Clock** | `36 MHz` | Accrues `2,400,000` cycles per `15 Hz` sim tick (`4,800,000` carryover cap). |
| **Render Cycle Budget** | `600,000` cycles / frame | Isolated per-frame budget for `sc32_render` / `win.on_60hz_frame`. |
| **Plane 1 (`240×144`)** | 8-bit Indexed (S48/S144) | Upscaled `3×` to `720×432`; ideal for pixel worlds & 3D software rasterizers. |
| **Plane 2 (`720×432`)** | 8-bit Indexed + 1-bit Mask | Native `1:1` HD; ideal for desktop windows, crisp HUDs, vector lines, and text. |
| **Plane 3 (`720×432`)** | 8-bit Indexed + 1-bit Mask | Immediate unlit top overlay (system terminal, alerts, cursors). |
| **Audio (Lanthorn-PSG)** | 8 voices, `22,050 Hz` stereo | 4 Pulse, 2 Wavetable, 1 LFSR Noise, 1 PCM; `.lpsq` music sequencer. |

---

## 2. Project Structure & Entry Points

A modular SC-32 app or game lives in a directory under `user/<app_name>/` (or packaged into a `.sapp` Zstd container):

```
user/astra/
  manifest.lua   -- App metadata (id, title, description, author, version, entry)
  main.lua       -- Entry point: supports both Desktop Window and Standalone modes
  config.lua     -- Constants & palette indices
  ...            -- Submodules
```

### `manifest.lua`
```lua
return {
    id = "user.astra",
    title = "Astra",
    description = "Open Space Sim",
    author = "SC-32",
    version = "1.0.0",
    entry = "/main.lua",
}
```

### Module Loading (`load_mod`)
Because a project may run either directly from `user://<app>/` during development or packed inside a `.sapp` archive (where `require("mod")` checks `/mod.lua` inside the bundle), use a unified loader:
```lua
local function load_mod(name)
    local fs = _G.fs
    local p = "user://astra/" .. name .. ".lua"
    if fs and fs.exists and fs.read and fs.exists(p) then
        local src = fs.read(p)
        if src then
            local fn, err = load(src, p)
            if fn then return fn() else error(err) end
        end
    end
    return require(name)
end
_G._astra_load_mod = load_mod
```

### Supporting Both Desktop Window & Standalone Modes
Check `_G.desktop and _G.desktop.running and ui and ui.create_window` at startup:
- **Desktop Mode**: Create a window with `ui.create_window({ title, x, y, w, h, resizable = true, game_mode = true })` and attach `win.on_60hz_frame`, `win.on_key`, `win.on_click`, `win.on_right_click`, `win.on_scroll`, and `win.on_close`.
  - Always clip Plane 2 drawing to the window client rect: `vdp.set_clip(cx, cy, cw, ch, 2)` ... `vdp.clear_clip(2)`.
  - If your game writes to Plane 1 (`240×144`), map client rect `(cx, cy, cw, ch)` to Plane 1 via integer division by `3` (`math.floor(cx / 3)`).
- **Standalone / Cartridge Mode**: Spawn a cooperative loop with `task.spawn(...)` and set `_G.sc32_render = function() ... end`, yielding each frame with `task.yield()`. Clean up Plane 1/2 and restore `_G.term` on exit.

---

## 3. Video Display Processor (VDP) & S144 Palette

### The S48 / S144 Palette
SC-32 uses the **S144** palette (`0..143`), structured as three 48-color tiers:
- **Tier 0 (`0..47`)**: Base S48 colors (`40` = Void Black, `44` = Silver, `47` = White, `16..19` = Crimson, `20..23` = Amber, `24..27` = Verdant, `28..31` = Azure, `32..35` = Arcane).
- **Tier 1 (`48..95`)**: Hardware Shadow tier (`vdp.to_shadow(c)`).
- **Tier 2 (`96..143`)**: Hardware Highlight tier (`vdp.to_highlight(c)`).

Precompute shadow/highlight lookup tables at startup for zero-overhead shading:
```lua
local SHADOW, HI = {}, {}
for c = 0, 47 do
    SHADOW[c] = vdp.to_shadow(c)
    HI[c] = vdp.to_highlight(c)
end
```

### Multi-Plane Composition Tips
- **Plane 1 (`240×144`)**: Every pixel is `3×3` on screen. Great for 3D software rasterizers, shaded spheres, starfields, and retro pixel art. Clear only the active viewport region with `vdp.fill_rect(p1_x0, p1_y0, p1_w, p1_h, 40, 1)`.
- **Plane 2 (`720×432`)**: Crisp `1:1` HD layer with 1-bit transparency. Clear the viewport region with `vdp.clear_rect(cx, cy, cw, view_h, 2)` so Plane 1 shows through, then draw HUDs, 1px vector lines, `"ui"` font text (`vdp.set_font("ui")`), and translucent Bayer-dithered glass panels (`vdp.fill_rect_dither(x, y, w, h, 40, 11, 2)`).
- **Screen Shake**: `vdp.shake_screen(intensity_px, duration_ms)` takes **milliseconds** (e.g., `150`, not `0.15`).

---

## 4. Cycle Budget & Memory Discipline

Every Lua instruction and native VDP call charges the current budget (`600,000` cycles/frame during rendering):
- `vdp.fill_rect(x, y, w, h, col, plane)` charges `8 + (w * h) / 4` cycles.
- `vdp.draw_rect(x, y, w, h, col, plane)` charges `8 + 2 * (w + h)` cycles.

**Best Practices to Stay Under 70% (`<420K / 600K`) at 60 Hz:**
1. **Hoist Globals**: Cache `math.floor`, `math.sqrt`, `math.cos`, `math.sin`, `vdp.fill_rect`, and `vdp.set_plane1_pixel` in `local` upvalues at module load.
2. **Zero Per-Frame Table Allocations**: Preallocate reusable scratch tables (`tx_x`, `face_sort`, `obj_sort`) and overwrite slots in place instead of creating `{}` inside `on_60hz_frame`.
3. **Batch Pixel Writes into Spans**: For horizontal/vertical lines or scanlines, prefer `vdp.fill_rect(x, y, len, 1, col, plane)` over per-pixel `set_plane1_pixel` loops.
4. **Profile Live**: Measure `sys.cycles_remaining()` before/after `draw_frame` and `sys.memory_used()` to catch regressions early.

---

## 5. Audio (`audio`)

- **`audio.play_sfx(name, freq, vol, pan, priority)`**:
  - `name`: `"lead"`, `"spark"`, `"noise"`, `"bass"`, `"blip"`
  - `freq`: Hz (e.g., `760.0`)
  - `vol`: `0.0 .. 1.0`
  - `pan`: `-1.0` (left) to `1.0` (right)
  - `priority`: integer `0 .. 255`
- **`audio.play_note(channel, patch, note, duration, vol, pan)`**: Musical cues (e.g., `"C5"`, `"E5"`).
- **`audio.play_music(path, loop)`**: Plays `.lpsq` sequencer tracks.

---

## 6. Input & Persistence

- **Desktop Callbacks**: `win.on_key(w, key, is_special)`, `win.on_click(w, lx, ly)`, `win.on_right_click(w, lx, ly)`, `win.on_scroll(w, wx, wy)`.
- **Polling / Gamepad**: `input.pointer_pos()`, `input.pointer_wheel()`, `input.button_down(btn)`, `input.button_pressed(btn)` (`"UP"`, `"DOWN"`, `"LEFT"`, `"RIGHT"`, `"A"`, `"B"`, `"X"`, `"Y"`, `"L1"`, `"R1"`, `"START"`, `"SELECT"`).
- **Persistent Saves**: Write serialized Lua state or config files to `user://.config/<app>_save.lua` via `fs.write` / `fs.read`, or use `storage.save(slot, str)` / `storage.load(slot)` for cartridge NVRAM slots `0..255`.
