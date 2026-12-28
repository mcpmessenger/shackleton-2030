# Shackleton 2030 — Round 0.17.5 Report (`Cabin Hatch Click Fix + Part 5 Rounded-Corner Plate`)

- **Version:** `0.17.5` (`version/code=49`)
- **Base Commit:** `d8600bb`
- **Export & Install:** One `--export-debug "PICO OpenXR arm64"` export and one `adb -s emulator-5554 install -r`

## 1. Hatch Click Root Cause & Fix (`game/scripts/main.gd`, `game/scripts/console_kit.gd`)
- **Root Cause:** In `main.gd`, the float-cabin floor hatch click handler (`elif active_mode == "cabin" and not _hatch_sink_active ...`) lived inside `_process_menu_interaction()`, which was **only called inside `if active_mode != "cabin":`** (and also returned early on `if panel == null: return` because `active_scene` is `null` in cabin mode). As a result, `_process_menu_interaction()` and its hatch click branch never executed in cabin mode, and `_prev_lmb_down` was never updated in cabin mode.
- **Structural Fix:**
  - Moved cabin floor-hatch click handling into `_process_cabin_hatch_click()`, called directly inside the `active_mode == "cabin"` branch of `_process(delta)` using `rig._get_pointer_ray()`, and removed the dead `elif active_mode == "cabin"` branch from `_process_menu_interaction()`.
  - Added `ConsoleKit.has_button_at_uv(uv)` so `_process_cabin_hatch_click()` checks only whether a real console button was hit: when the pointer ray hits `_ray_hits_cabin_floor_hatch()` and no console button is hit, the hatch wins directly without competing against monitor, capsule, or world-tap branches.
- **Proof (Desktop Human-Style Jittered Click, `5 px` jitter):**
  - `[CABIN_CLICK_DIAG] PRESS best_mon=none console_btn=false drag_px=0.0 pressed_on_hatch=true hits_hatch=true belted=false`
  - `[CABIN_CLICK_DIAG] RELEASE branch=hatch best_mon=none console_btn=false lmb_rel=true xr=false drag_px=4.9 pressed_on_hatch=true hits_hatch=false belted=false`
  - `[UX] CABIN_FLOOR_HATCH_OPENED sinking_into_shaft` → mid-sink open hatch frame (`evidence/round-0.17.5/ev_mid_sink_open.png`) → `[UX] DESCENT_VIA hatch` → `[W2] ENTER_MODE mode=descent full_run=true`.
- **Regression Check (same run):** Pod unbuckle (`4 px` jitter → `[START] UNBUCKLED`), crew talk (`CDR. VANCE` → `[CREW] TALK`), console interaction, and seat click all passed.

## 2. Part 5 Rounded-Corner Plate (`game/scripts/cabin_builder.gd`)
- Rebuilt the float-cabin floor hatch using `HlsShellKit.make_rounded_rect_hatch(1.08, 1.08, 0.20, 0.08, _mat_metal, _mat_dark_trim)` with 12 perimeter flange bolts and `"HATCH — BEGIN DESCENT"` oriented upright from the spawn-side approach (`_floor_hatch_pivot.rotation_degrees.y` swings `-92°` into the shaft on open).
- **Evidence (`evidence/round-0.17.5/`):** `ev_closed_plate.png` (rounded-corner plate, bolted flange, readable spawn-side label, visor prompt) and `ev_mid_sink_open.png` (door swung `-92°` into open shaft mid-sink).
