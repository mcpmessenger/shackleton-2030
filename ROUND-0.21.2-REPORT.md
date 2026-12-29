# Shackleton 2030 — Round 0.21.2 Report: SEATED_HELD Soft-Lock (Wart #8)

**Version:** `0.21.2` (`versionCode 57`)  
**Base Commit:** `03d6af2`  
**Date:** Dec 28, 2026  

---

## Mechanism Diagnosis

1. **What froze look input in `SEATED_HELD` (`game/scripts/descent_scene.gd`):**
   - In `_tick_rail()` (line 1076), `if not _mouse_dragging: look_pitch = lerpf(-0.14, -0.05, u)` overwrote `look_pitch` every frame during `RAIL` because `_mouse_dragging` in `SharedLook` is only set for RMB/MMB drags, not LMB drags.
   - On `LANDED` touchdown (lines 1239–1240), `look_yaw = 0.0; look_pitch = 0.02` hard-reset the camera angles instead of leaving head look under player control.
2. **Why the click ray diverged / missed `UNBUCKLE` (`best_mon=none dist=14.00`):**
   - `DescentScene` placed `DescentHudLeft` (`panel`) and `DescentHudRight` (`_panel_right`, which held `UNBUCKLE · EXIT TO DECK 1 BERTHS`) as fixed children of `_cabin_group` at `(-1.12, -0.52, -2.18)` and `(1.12, -0.52, -2.18)`, NOT attached to the visor (`menu_cam`), while `real_cabin._buckle_node` was explicitly hidden (`visible = false`, line 814) and `DescentScene` had no `handle_world_tap()` for the physical buckle.
   - In `SurfaceScene._refresh_hud()` (line 5104), the `UNBUCKLE` button was gated inside `elif _on_airlock_deck: if _player_deck == 0 and _is_belted...` instead of being a pure state-based rule on `_is_belted`.

---

## Fixes

- **`game/scripts/descent_scene.gd`:**
  - Removed the `_tick_rail()` `look_pitch` overwrite and the `LANDED` `look_yaw` / `look_pitch` snap so head drag-look works identically in every phase (`RAIL`, `HANDOVER_QUIET`, `MANUAL`, `LANDED`).
  - Unhid `real_cabin._buckle_node` so the physical seat buckle is visible and added `DescentScene.handle_world_tap()` so clicking the physical buckle unbuckles when `LANDED` (or shows `"SEATBELT FASTENED — WAIT FOR TOUCHDOWN"` mid-descent), and clicking any other belted target shows `"SEATBELT FASTENED — UNBUCKLE FIRST"`.
  - Added a visor-fixed `DescentVisorUnbuckle` (`_visor_unbuckle_panel`) synced to `menu_cam.global_transform` in `sync_camera_origin()` and registered in `extra_monitors` with a clickable `UNBUCKLE` button (`id="airlock"`).
- **`game/scripts/surface_scene.gd`:**
  - Moved `if _is_belted:` to the top of `_refresh_hud()` (`btns = [...]`) as a pure state-based rule with no branch exceptions.
  - Added non-silent visor hints (`"SEATBELT FASTENED — UNBUCKLE FIRST"`) when tapping `FloatFloorHatch` or the cabin floor while belted.

---

## Verification

- **Drag-look check (`game/tools/verify_descent_0212.gd`):**
  - `initial look_yaw=0.00 look_pitch=-0.09` → `after_drag look_yaw=-0.51 look_pitch=-0.35` (both yaw and pitch move freely in `SEATED_HELD`).
- **Build & Install:** Exported `game/build/shackleton-wave1.apk` (`0.21.2`, `versionCode 57`) and installed on `emulator-5554` (`Success`). Ready for Muse's live `SendInput` acceptance drive.
