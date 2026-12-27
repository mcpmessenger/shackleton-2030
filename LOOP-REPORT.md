# Shackleton 2030 — `0.14.0` (`versionCode 40`) Loop & Airlock Look-Fix Report

## Summary

`0.14.0` delivers the full resource loop (`LoopState`, rover haul, hopper/processor, depot bay) together with Part 5 (round HLS decks, cylindrical airlock, rounded-rect hatches, round depot bay), Part 6 (three live `MirrorPanel`s across `cabin`, `airlock`, and `surface`), and the **Airlock Head-Look Bug Fix** (`shackleton-airlock-look-fix-directive.md`) folded into the single `0.14.0` commit.

## Airlock Look-Lock Root Cause & Fix

1. **HMD Head-Look Cancellation (`sync_camera_origin`):**
   - **Cause:** `SurfaceScene.sync_camera_origin()` multiplied `menu_origin.global_basis` by `menu_cam.basis.inverse()`, which cancelled out HMD / PICO Emulator head rotation (`menu_cam.basis`) every frame and locked the player's head in OpenXR stereo mode.
   - **Fix:** Updated `sync_camera_origin()` in [surface_scene.gd](file:///C:/Users/senti/shackleton-2028/game/scripts/surface_scene.gd) to `menu_origin.global_basis = _head_rig.global_basis`, preserving HMD rotation composition while keeping head position anchored to `_head_rig.global_position`.
2. **Mirror Update `SCRIPT ERROR` (`_update_mirrors`):**
   - **Cause:** `bool(_floor_hatch_ctrl.get("is_open"))` threw `SCRIPT ERROR: Invalid call. Nonexistent 'bool' constructor.` because `_floor_hatch_ctrl` (`hatch_transit.gd`) has no `is_open` property, aborting `_update_mirrors()` every frame.
   - **Fix:** Replaced with `(_floor_hatch_asm != null and float(_floor_hatch_asm.call("get_open_amount")) > 0.50) or _hatch_carrying`.
3. **Look-Lock Release & Drag State (`SharedLook` + `SurfaceScene`):**
   - Added `SharedLook.release_lock()` and `SharedLook.is_dragging()` in [shared_look.gd](file:///C:/Users/senti/shackleton-2028/game/scripts/shared_look.gd).
   - Added `SurfaceScene._release_look_lock(reason)` called on `hatch_end_carry()`, `transit_completed`, and `_tick_airlock()` cycle completion, cancelling any residual `_carry` / `_click_move_active` state and logging `[LOOK] RELEASED reason=... yaw=... pitch=...`.
   - Guarded `_gather_move_input()` so click-move auto-steer never overrides active user drag-look, and disabled ground click-move inside the compact `1.30 m` airlock cylinder.
4. **Zone Arming & Inbound Deposit Facing ("the room is the zone"):**
   - Centered inbound deposits at `(0.0, 35.0, 3.65)` inside the `r = 1.30 m` airlock cylinder (`AIRLOCK_CYL_CENTER_Z = 3.585`).
   - Expanded `_inner_hatch_ctrl` and `_outer_hatch_ctrl` `zone_size` to `Vector3(2.2, 2.2, 2.60)` and cleared `_hatch_needs_exit` for airlock hatches so the player deposited at `z = 3.65` is inside both armed zones immediately.
   - Repositioned `AirlockChamberConsole` to `Vector3(-1.05, 1.35, 3.12)` facing the airlock center and set inbound deposit facing to `yaw = 38.0°`, `pitch = -4.0°` so the inner hatch and console are clear of walls and signage.

## Geometry, Mirror & Emulator Verification

- **Geometry Audit (`[GEOM]`):**
  - `[GEOM] AIRLOCK_CYLINDER r=1.30 h=2.45 vol=13.01 m3`
  - `[GEOM] TRIS gross_added=2208 gross_removed=360 net=1848`
  - `[GEOM] FOOTPRINT_TEST` `8/8` pass at `r=3.50m` on `deck1`, `deck2`, and `depot`.
- **Mirrors (`[MIRROR]`):**
  - `[MIRROR] BUILT count=3 total_tris=174`
  - Verified `[MIRROR] ACTIVE panel=cabin res=320x320` and `[MIRROR] ACTIVE panel=airlock res=320x320` in live emulator screenshots (showing visor + suit + Deck 2 backdrop).
- **Airlock Chain & Look Criteria (L1–L5) in PICO Emulator (`emulator-5554`):**
  - Real OS mouse input (`drag_emu.ps1` / `click_emu.ps1`) verified free drag-look across the airlock cylinder headings (inner hatch, cycle panel/beacon, mirror, outer hatch) after inbound deposit.
  - Full chain verified in logcat:
    - `[HATCH] STARTED hatch=airlock_inner from=airlock_deck to=airlock` -> `[HATCH] CUE hatch=airlock_inner cue=cycle` -> `[HATCH] COMPLETED hatch=airlock_inner to=airlock` -> `[LOOK] RELEASED reason=airlock_inner_deposit yaw=38.0 pitch=-4.0` -> `[HATCH] REARMED hatch=airlock_inner`
    - `[HATCH] STARTED hatch=airlock_outer from=airlock to=elevator_deck` -> `[HATCH] COMPLETED hatch=airlock_outer to=elevator_deck` -> `[LOOK] RELEASED reason=airlock_outer_exit yaw=38.0 pitch=-4.0` -> `[HATCH] REARMED hatch=airlock_outer`
  - **Performance (`[W2]`):** `51–60 fps` (`16.6–19.6 ms` frame time) in stereo XR (`draws=42–180`, `prims=27,738–60,696`).
  - **Script Errors:** `0` `SCRIPT ERROR` lines across the emulator run.
  - **Package Fence:** Zero edits inside `game/ltv_rover/`, `game/orion_capsule/`, `game/mission_control/`, `game/crew/`, or `game/hatch_transit/`.

## Monitor Fix (F1–F5)

- **Cabin Monitor Overlap (`main.gd`):** In the zero-G HLS cabin (`_enter_cabin`), `FloatCabinConsole` (`_cabin_console`, `0.84 × 0.42 m`) was positioned at `Vector3(-0.68, 1.52, -0.95)`, which overlapped underneath `disp_mid_port` (`Vector3(-1.18, 1.82, -0.55)`) from the spawn view. Repositioned `FloatCabinConsole` to `Vector3(-2.65, 1.82, 2.35)` on the port-aft hull arc at the same `1.82 m` height (`register_display_anchor` updated to `Vector3(-1.65, 1.82, 1.45)`), restoring the side-by-side non-overlapping cabin monitor layout (`F1`).
- **Descent View (`descent_scene.gd`):** Confirmed `DescentStationShell` (`descent_scene.gd`) retains its original panoramic cupola bulkhead, window mullions, handhold rail, and `DESCENT` / `OPT-SHK-01 · GUIDANCE` HUD panels looking out at Shackleton Rim (`F2`).
- **No Cabin-Feed Monitors (`F3`):** Audited all `SubViewport` / `Camera3D` / `get_texture()` usages across `game/scripts/*.gd`; only Part 6 `MirrorPanel`s (`cabin`, `airlock`, `surface`) render live room reflections, while all data consoles and windows render telemetry/exterior views.
- **Verification (`PICO Emulator - 6.3.0`):** Captured `monfix_cabin_fixed.png` (clean side-by-side `CABIN OPS` + `GUIDANCE` + unobstructed Earth/Moon window) and `monfix_descent.png` (original `DescentStationShell` + Shackleton Rim) with `0` `SCRIPT ERROR` lines (`F1–F5`).
