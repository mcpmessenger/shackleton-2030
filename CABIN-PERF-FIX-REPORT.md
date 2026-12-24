# CABIN-PERF-FIX-REPORT — Shackleton 2030 (0.2.3-wave2-perf, versionCode 14)

Base: `f962638` (`0.2.2-wave2-uibatch`). Build: `game/build/shackleton-wave1.apk` (`EXPORT_EXIT=0`, `PARSE_ERR=0`), verified on `emulator-5554` (PICO emulator, stereo OpenXR).

## Before / After Cabin FPS

| Metric | Before (`0.2.2-wave2-uibatch`) | After Levers 1+2 | After Levers 1+2+3 (`0.2.3-wave2-perf`) | Target |
|--------|-------------------------------:|-----------------:|----------------------------------------:|-------:|
| Steady-state (`t >= 6 s`) | 34.90 FPS | 42.08 FPS (`n=58`) | **53.00 FPS** (`n=57`, `min=39.8`) | >= 42.5 (stretch >= 50) |
| Full 60 s run (`all samples`) | 33.81 FPS (`n=61`) | 41.35 FPS (`n=63`) | **52.10 FPS** (`n=62`) | >= 42.5 |
| Godot `ERROR:` lines (cabin) | 0 | 0 | **0** | 0 |

## Levers Applied (In-World Displays Only; Fullscreen Overlay Exempt)

1. **Throttled & staggered in-world SubViewport redraws:**
   - `CrewDisplay` (`game/scripts/crew_display.gd`): changed initial `render_target_update_mode` from `UPDATE_ALWAYS` (`_dirty_frames = 3`) to `UPDATE_ONCE` (`_dirty_frames = 1`), and gated in-world (`not is_fullscreen`) redraws with `INWORLD_REDRAW_MIN_MS = 200` (5 Hz max).
   - `BeatPanel` (`game/scripts/beat_panel.gd`): changed initial `render_target_update_mode` to `UPDATE_ONCE` (`_dirty_frames = 1`) and gated in-world hover redraws to 5 Hz.
   - `main.gd` (`_refresh_displays`): staggered the 3 in-world `CrewDisplay` refreshes across ticks (`1` in-world display per `0.50 s` tick instead of all `3` on the same frame), while keeping any open fullscreen overlay display refreshed immediately.
2. **Scaled in-world SubViewport resolution (0.5×):**
   - `CrewDisplay`: in-world SubViewport renders at `480 × 300` (`INWORLD_VP_SCALE = 0.5`) with `size_2d_override = Vector2i(960, 600)` and `size_2d_override_stretch = true` so typography, layout, and hit rects stay pixel-identical. Opening fullscreen in `GlassMonitorOverlay` (`set_fullscreen(true)`) restores full `960 × 600` native resolution with zero throttling.
   - `BeatPanel`: `comms_panel` in-world renders at `480 × 220` with `size_2d_override = Vector2i(960, 440)` and restores full `960 × 440` when opened fullscreen.
3. **Trimmed in-world canvas overdraw:**
   - Skipped the diagonal `sheen` polygon and top highlight strip (`draw_colored_polygon` + alpha `draw_rect`) on in-world renders while keeping them on the fullscreen glass overlay (`is_fullscreen == true`).

## Regression & Beat Checks

- **Fullscreen overlay + float/grab (`evidence/wave23-cabin-overlay-logcat.txt`):**
  - `[DISPLAY] OPEN_FULLSCREEN id=disp_mid_port via=mouse vel=0.22 drift=true`
  - `[DISPLAY] TAP id=disp_mid_port ctrl=tab_1 state=PROPULSION fs=true`
  - `[DISPLAY] CLOSE_FULLSCREEN id=disp_mid_port reason=fullscreen_toggle vel=0.22 drift=true`
  - `[FLOAT] GRAB hand=left kind=rail id=rail_corridor_port via=key_f arrested_speed=0.22 vel=0.00`
  - Float velocity (`0.22 m/s`, `drift=true`) remained unchanged across open/close; `0` `ERROR:` lines.
- **Beats (`0` `ERROR:` lines):** Beat 1 averaged **56.62 FPS** (`n=20`), Beat 2 averaged **57.40 FPS** (`n=20`).
- **Input method disclosure:** Automated cabin FPS, overlay, and float/grab checks used opt-in `user://verify_input.json` synthetic inputs (`look_at_world`, `lmb`, `aim_fs_uv`, `thrust`, `key_f`, `brake`) plus live emulator stereo OpenXR state; `verify_input.json` was removed and the app relaunched cleanly at Mission Select.

## Fences

No content, layout, typography, tab, or GlassMonitorOverlay changes; `cabin_builder.gd`, `handrail_registry.gd`, `exterior_view.gd`, `ship_state.gd`, `ship_computer.gd`, `zero_g_rig.gd`, and `callouts_wave1.json` untouched. Local commit only, no push.
