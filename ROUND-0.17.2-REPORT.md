# Shackleton 2030 — Round 0.17.2 Report (`Wake-Up Playability + Crew Talk`)

- **Version:** `0.17.2` (`version/code=46`)
- **Base Commit:** `cfcf7c4`
- **Export & Install:** One `--export-debug "PICO OpenXR arm64"` export and one `adb -s emulator-5554 install -r`

## Look-Path Diagnosis (2 Lines)
- **Before:** In OpenXR emulator mode (`not _desktop_mode`), `_apply_human_look()` rotated `origin` around Y for yaw only while writing `pitch_delta` to `shared_look.set_angles(...)` without applying pitch to `origin` or `camera`, and `InputEventScreenDrag` was ignored once `_saw_mouse_event` became true.
- **Now:** While `is_belted` is true, `_pending_mouse_delta` (from mouse or touch drag) drives `_apply_human_look()`'s belted branch directly via `origin.global_basis = belted_basis * camera.basis.inverse()` (clamped `±120°` yaw, `±60°` pitch), and `shared_look.gd` is bypassed completely.

## Summary of Changes

### 1. Free Look While Belted (`game/scripts/zero_g_rig.gd`)
- Removed the `not _saw_mouse_event` guard on `InputEventScreenTouch` / `InputEventScreenDrag` so both emulated mouse drag and touch screen drag deliver `_pending_mouse_delta` reliably without pointer capture or keyboard input.
- Added belted head look state (`_seat_yaw`, `_belted_yaw_off` clamped `±120°`, `_belted_pitch_off` clamped `±60°`) applied directly in `_apply_human_look()` when `is_belted` is true, keeping translation locked until unbuckle and bypassing `shared_look.gd`.

### 2. Seatbelt Release & Persistent Visor Hint (`game/scripts/cabin_builder.gd`, `game/scripts/zero_g_rig.gd`, `game/scripts/main.gd`)
- Added an armrest-forward `SeatbeltBuckle` release pod (`Vector3(0.16, 1.04, -0.44)` in `CrewSeatPort`) with a glowing latch and single-sided `"UNBUCKLE"` `Label3D` (`double_sided = false`) inside the seated player's default forward view.
- Wired `set_buckle_target(..., 0.34)` in `main.gd` to trigger `unbuckle_seatbelt` when clicked (in addition to the console's existing `UNBUCKLE` button).
- Moved the belt prompt to the visor layer (`_hud_banner_lbl` / `RigGlassHudPrompt`), keeping `"SEATBELT FASTENED — DRAG TO LOOK AROUND · CLICK THE RELEASE TO UNBUCKLE"` visible while `is_belted` is true and clearing it on `unbuckle_and_release()`.

### 3. Crew Click-to-Talk (`game/scripts/zero_g_rig.gd`, `game/scripts/main.gd`, `game/scripts/surface_scene.gd`)
- **Cabin (`HlsCompanionPilot` / `CDR. VANCE`):** Added `set_crew_targets()` + `crew_clicked` raycast priority in `zero_g_rig.gd` (checked before the `is_belted` buckle/seat check so clicking crew never accidentally unbuckles). Clicking cycles 3 mining-loop lines (`CABIN_CREW_LINES`), displaying `"CDR. VANCE: <line>"` in the visor comm readout (`_visor_comm_lbl` / `RigVisorCommPrompt`) and speaking via `computer.speak_line(...)`.
- **Surface (`_companion` / `SPEC. KOWALSKI`):** Added `"crew_talk"` hit detection on `_companion` in `surface_scene.gd`'s `handle_world_tap()`, cycling 3 mining-loop lines (`SURFACE_CREW_LINES`), updating `_visor_comm_lbl` on `_head_rig`, and speaking via `_say(...)` / `computer.speak_line(...)`.

## True-Eye Verification Evidence (`evidence/wakeup-0.17.2/`, uncommitted)
- **`(a)` Default seated view (`evidence_a_default.png`):** Shows the `UNBUCKLE` release pod in the lower-right foreground and `"SEATBELT FASTENED — DRAG TO LOOK AROUND · CLICK THE RELEASE TO UNBUCKLE"` centered on the visor layer, with `FloatCabinConsole` and `CDR. VANCE` in view.
- **`(b)` Dragged >=60° (`evidence_b_dragged.png`):** After `mouse_grab_delta: [-7.0, 0.0]` (`+62°` yaw drag left while belted), `FloatCabinConsole` is centered and readable in frame alongside the persistent visor hint and comm readout.
- **`(c)` Crew clicked (`evidence_c_crew_talk.png` + logcat):** Clicking `CDR. VANCE` logged `[CREW] TALK speaker=CDR_VANCE idx=1 line="Reactor yard's staged 47 meters west of the cargo depot — batch processing brings it up to 20 kW."` and rendered the line on the visor comm readout (visible in `evidence_b_dragged.png`).

## Standard Capture Tour (`evidence/tour-20261227-211426/`, uncommitted)
- Re-ran `game/tools/capture_tour.ps1` on `0.17.2` (`version/code=46`): `14` shots `CAPTURED` (`0` script errors across all runs), `3` declared `UNREACHABLE` (`04`, `06`, `10`).
- Verified shots `02_cabin_main_monitor.png` (`FPS: 57`, full console unobstructed), `05_airlock_interior.png` (`FPS: 58`, `"AIRLOCK"` sign above `"ELEVATOR DECK"` hatch), `15_reactor_yard.png` (`FPS: 59`, ReactorYard + `0.0 KW` kiosk), and `16_viper_prospect.png` (`FPS: 60`, ViperRover lit with headlights on) — zero regressions.
