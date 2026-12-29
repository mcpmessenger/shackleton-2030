# Shackleton 2030 — Round 0.21.1 Report: Drag-Leak Fix (Wart #2)

**Version:** `0.21.1` (`versionCode 56`)  
**Base Commit:** `2e5718f`  
**Date:** Dec 28, 2026  

---

## Diagnosis (The Leaking Path)

In `game/scripts/main.gd` (`_input()`, lines 698–735) and `game/scripts/shared_look.gd` (`handle_mouse_event()`, lines 49–118):

1. **Position-only drag measurement (Suspect b):** Both `main.gd` and `SharedLook` measured drag distance only as endpoint displacement (`_ptr_pos.distance_to(_lmb_press_pos)`), without accumulating `relative` motion travel (`_lmb_travel_px`). When the emulator/OS warps or centers the pointer during a real `SendInput` drag, endpoint displacement remains `<= 6` px even after ~239 px of actual motion, leaving `_lmb_dragged = false`.
2. **Mid-drag state reset on dual mouse+touch / re-press (Suspect c):** Both `main.gd._input()` and `SharedLook.handle_mouse_event()` unconditionally reset `_lmb_dragged = false` and overwrote `_lmb_press_pos` on any `pressed == true` event (`InputEventMouseButton` or `InputEventScreenTouch`, including secondary touch indices) even when `_lmb_down` was already `true`. On Android/PICO emulator, an interleaved or emulated touch/press event mid-drag reset the drag state so the final release looked like a clean `<= 6` px tap.
3. **Missing surface-level guard (Suspect a):** `SurfaceScene.handle_world_tap()` (`game/scripts/surface_scene.gd`) did not consult `_look.is_lmb_drag()` directly if invoked.

---

## Fix

- **`game/scripts/shared_look.gd`:**
  - Added cumulative `_lmb_travel_px` tracking (sum of `max(delta_pos, relative)` across all motion/drag steps) and `get_lmb_travel_px()`.
  - Guarded `pressed == true` resets with `if not _lmb_down:` and ignored `st.index != 0` / `sd.index != 0` so dual/emulated touch events cannot reset an active drag.
  - Checked `get_lmb_travel_px() > DRAG_THRESHOLD_PX` (`6.0` px) on motion, drag, and release.
- **`game/scripts/main.gd`:**
  - Added cumulative `_lmb_travel_px` tracking, `if not _lmb_down:` press-reset guard, and `index == 0` touch filtering in `_input()`.
  - Computed `drag_px = maxf(_lmb_travel_px, maxf(_ptr_pos.distance_to(_lmb_press_pos), look_travel))` in `_process_menu_interaction()`.
  - Added `[TAP] dist=<px> verdict=accept|rejected_drag` logging on every release.
- **`game/scripts/surface_scene.gd`:**
  - Added a top-level guard in `handle_world_tap()` rejecting and logging `[TAP] dist=<px> verdict=rejected_drag` if `_look.is_lmb_drag()` is true.

---

## Verification

- **Regression Suite (`game/tools/verify_drag_0211.gd`):**
  - 12-step `240` px drag → `[TAP] dist=240 verdict=rejected_drag` (`click_fired=false`)
  - 12-step `240` px cursor-locked/relative-only drag → `[TAP] dist=240 verdict=rejected_drag` (`click_fired=false`)
  - `180` px drag with duplicate `InputEventScreenTouch(pressed=true)` mid-drag → `[TAP] dist=180 verdict=rejected_drag` (`click_fired=false`)
  - `3` px clean press-release → `[TAP] dist=3 verdict=accept` (`click_fired=true`)
- **Build & Install:** Exported `game/build/shackleton-wave1.apk` (`0.21.1`, `versionCode 56`) and installed on `emulator-5554` (`Success`).
