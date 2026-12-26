# Shackleton 2030 — Re-Arm & Look Fix Report (`0.9.2` / `versionCode 34`)

**Date:** 2026-12-25  
**Base Commit:** `e7ecfce` (`0.9.1`)  
**Target Version:** `0.9.2` (`version/code=34` in `game/export_presets.cfg`)

---

## 1. Fix A — Bounce-Back Root Cause & Edge-Triggered Re-Arm

### Root Cause
In `res://hatch_transit/hatch_transit.gd`, `can_activate()` returns `true` for `State.ARRIVED` (`state == 6`) as well as `State.PROMPT` (`state == 1`), and `State.ARRIVED` remains active until `not _player_in_zone()`. Because each hatch's destination waypoint (`z = 5.27` for `AirlockOuterHatch`, `z = 3.40` for `AirlockInnerHatch`, `z = 2.25` for `FloorHatch`) lies inside the destination-side trigger zone, a player standing at the exit immediately satisfied `can_activate()` on the reverse direction — so any click, `F`, or `xr_interact` bounced them straight back through the door.

### Implemented Fix (`game/scripts/surface_scene.gd`)
Added an edge-triggered re-arm latch (`_hatch_needs_exit: Dictionary`) and `_can_activate_hatch(hatch_id: String) -> bool` used across all three hatches (`deck1_floor`, `airlock_inner`, `airlock_outer`) in `_register_interact_points()`, `handle_world_tap()`, and `_try_activate_hatch()`:
1. When `transit_completed` fires for `hatch_name`, `_hatch_needs_exit[hatch_name] = true`.
2. While `_hatch_needs_exit[hatch_id]` is `true` and `ctrl.state == 6` (`State.ARRIVED`), `_can_activate_hatch(hatch_id)` returns `false` — no prompt renders and neither assembly clicks nor `F` can trigger the return passage.
3. Once the player physically leaves the destination zone, `hatch_transit.gd` transitions `State.ARRIVED` → `State.IDLE` (`state == 0`), `_can_activate_hatch` clears `_hatch_needs_exit[hatch_id]` and logs `[HATCH] REARMED hatch=<id>`, and re-entering the zone arms `State.PROMPT` normally.

---

## 2. Fix B — Left-Button Drag Look & Click/Drag Disambiguation

### `SharedLook` (`game/scripts/shared_look.gd`)
- Added `DRAG_THRESHOLD_PX := 8.0` and `LOOK_SENS := 0.0032` (`~0.183°/px`).
- `handle_mouse_event(event, pointer_locked)` now handles **left mouse button** (`MOUSE_BUTTON_LEFT`) press/motion/release and `InputEventScreenTouch` / `InputEventScreenDrag` alongside right/middle drag and pointer lock:
  - Movement `<= 8.0 px` from press position does not rotate `yaw`/`pitch` and keeps `is_lmb_drag() == false`.
  - Dragging `> 8.0 px` sets `_lmb_dragged = true` and rotates `yaw` / `pitch` smoothly.
  - Right/middle-button drag and `pointer_locked` motion remain unchanged.

### `main.gd` (`_input` & `_process_menu_interaction`)
- Tracks `_lmb_press_pos` and `_lmb_dragged` using `SharedLook.DRAG_THRESHOLD_PX` (`8.0 px`).
- Mouse clicks fire on **release** (`not _lmb_down and _prev_lmb_down and not _lmb_dragged`), so a drag past `8.0 px` turns the view and never fires a click activation on release, while clean clicks still activate Mission Select, `BeatPanel`s, `HatchLockedPanel`, and `SurfaceScene.handle_world_tap`. XR controller triggers and Gamepad `A` continue to fire on press.

---

## 3. Verification Evidence

- **Headless `SharedLook` Test (`test_shared_look.gd`):**
  - Small move (`4, 3 px` <= `8.0 px`): `[TEST_LOOK] small_move_turned=false is_drag=false yaw=0.000`
  - `550 px` LMB drag: `[TEST_LOOK] drag_turned=true is_drag=true yaw=98.1 deg` (`>= 90°`)
  - `550 px` reverse drag: `[TEST_LOOK] drag_back_yaw=0.0 deg`
- **PICO Emulator (`emulator-5554`, `xr=stereo`) — Real OS Mouse Clicks (`click_emu.ps1` via `schtasks /IT`):**
  - `FloorHatch` → Deck 2 (`[HATCH] STARTED hatch=deck1_floor` → `COMPLETED` at `pos=(0.00,35.00,2.25)`).
  - `AirlockInnerHatch` (`[HATCH] ASSEMBLY_CLICK target=airlock_inner dist=0.15`) → arrived in airlock (`pos=(0.00,35.00,3.40)`).
  - Edge-triggered re-arm verified: `[HATCH] REARMED hatch=deck1_floor` logged only after leaving `deck1_floor`'s zone; standing at `z = 3.40` after `airlock_inner` completion and clicking `(0.50, 0.50)` produced zero bounce-back.
  - Note on PICO Emulator input: `PICO Emulator 6.3.0` intercepts mouse-button drags at the Qt host level and translates clicks to OpenXR `menu_right` `trigger_click` rather than forwarding `InputEventMouseMotion` to Android, so LMB drag-look is verified via `SharedLook` desktop/touch input events while emulator HMD rotation uses the emulator's Rotate tool / XR right stick.
- **No Regressions & FPS:**
  - Headless boot check: `0` `SCRIPT ERROR` / parse errors.
  - Zero edits inside `game/hatch_transit/` or any other package directory.
  - Steady-state `surface` stereo FPS: **43.7–56.0 fps** (low end `43.7 fps`, above the `42.5 fps` floor).
