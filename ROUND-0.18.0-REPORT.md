# Shackleton 2030 — Build 0.18.0 Report (The Optimus Round)

**Version:** `0.18.0` (`versionCode 52`)  
**Base Commit:** `536f188`  
**Date:** Dec 28, 2026  

---

## Part A — `OptimusPlayer` Integration (`res://optimus_player/`)

- Copied `C:\Users\senti\OneDrive\Desktop\optimus_player\optimus_player` unmodified to `game/optimus_player/` (`res://optimus_player/`).
- Verified package headless test (`godot --headless --path game res://optimus_player/test_optimus.tscn`): **48 passed, 0 failed**.
- Replaced `RobotUnit` (`robot_unit.gd`) across all three player rigs:
  1. **Cabin / Zero-G (`game/scripts/zero_g_rig.gd`):**
     - Replaced `ROBOT_UNIT_SCRIPT` with `OPTIMUS_PLAYER_SCRIPT` (`res://optimus_player/optimus_player.gd`).
     - Set `camera.near = 0.05` and `camera.cull_mask = 1048575` (allowing `OptimusPlayer` to hide visual layer `20` from `first_person_camera`).
     - Seated placement (`occupy_seat_belted` / `_update_robot_unit`): robot origin placed `0.43 m` in front of the chair centre toward `_seat_forward` (`seat_base + fwd * 0.43`), `set_seated(true)` (`advance(1.2)` on spawn for immediate `1.248 m` seated eye height), `set_move_speed(0.0)`, `set_look_pitch(cam_pitch)`, desktop camera driven by `_robot.to_global(_robot.get_eye_position(cam_pitch))`.
     - Free-float placement: `set_seated(false)`, robot origin `0.11 m` behind camera XZ, `set_move_speed(velocity.dot(fwd_xz))`, `set_look_pitch(cam_pitch)`.
  2. **Descent (`game/scripts/descent_scene.gd` & `game/scripts/main.gd`):**
     - Instanced `OptimusPlayer` inside `real_cabin` (`CrewSeatPort` at `(-1.82, 0.0, 1.05)`, yaw `-10°`), placed `0.43 m` along seat forward, `set_seated(true)`, `advance(1.2)`, `set_first_person(true)` with `menu_cam.near = 0.05` and `first_person_camera = menu_cam`.
     - `sync_camera_origin()` drives the eye from `_robot.to_global(_robot.get_eye_position(look_pitch))` and `_robot.global_basis`.
  3. **Surface EVA (`game/scripts/surface_scene.gd` & `game/scripts/main.gd`):**
     - Replaced `ROBOT_UNIT_SCRIPT` with `OPTIMUS_PLAYER_SCRIPT`, wired `set_first_person_camera(menu_cam)` (`menu_cam.near = 0.05`), `set_first_person(true)`.
     - Standing/walking: `_robot.global_position = player_pos`, `global_rotation = Vector3(0.0, look_yaw, 0.0)`, `set_move_speed(Vector3(player_vel.x, 0.0, player_vel.z).dot(fwd_xz))`, `set_look_pitch(look_pitch)`.
     - Rover driving: `_robot` placed `0.43 m` in front of rover seat centre, `set_seated(true)`.
     - `_update_head_rig()` places eye at `_robot.to_global(_robot.get_eye_position(look_pitch))`.

---

## Part B — Stay in the Chair (`main.gd` & `descent_scene.gd`)

- **Trigger (`_begin_descent` & `_start_cabin_hatch_descent` in `main.gd`):** Whether triggered from the console (`"computer"`) or the cabin floor hatch (`"hatch"`), the player is seated and belted in `seat_port` **first** (`rig.occupy_seat_belted(s)`, `set_seated(true)`, `eye_h=1.248`) before entering `descent` mode—eliminating the standing shaft-sink and cabin-top pop.
- **Descent & Touchdown (`descent_scene.gd`):**
  - `_robot.set_seated(true)` held continuously from `Phase.RAIL` through `Phase.LANDED`; look clamped to belted limits (`yaw ±120°`, `pitch ±60°`).
  - `_buckle_node` and `UNBUCKLE` button remain unavailable until `Phase.LANDED` (touchdown), where `_panel_right` exposes `"UNBUCKLE · EXIT TO CABIN DECK"` (`id: "airlock"`) and only clicking it emits `airlock_ready` to hand off to `surface` standing on Deck 1.

---

## Part C — Kill the Wheel-Arm

- **Before grep (`MOUSE_BUTTON_WHEEL|WHEEL_` in `game/scripts/*.gd` & `game/project.godot`):**
  - `game/scripts/surface_audio.gd:4:# - Rover wheel/motor hum` (no `MOUSE_BUTTON_WHEEL_UP` / `WHEEL_DOWN` input bindings).
- **After grep (`MOUSE_BUTTON_WHEEL|WHEEL_` in `game/scripts/*.gd` & `game/project.godot`):**
  - `game/scripts/surface_audio.gd:4:# - Rover wheel/motor hum` (unchanged; zero wheel-arm bindings anywhere, and `OptimusPlayer` has no wheel or manual arm-articulation inputs).

---

## Part D — Carried Playability Fixes

### 7. Shaft-Bottom Click Trap (`game/scripts/surface_scene.gd`)
- **Diagnosis:** At Deck 2 shaft bottom (`player_pos = (0.0, 35.0, 1.75)`), `_floor_hatch_asm` (`(0.0, 38.0, 1.50)`) used Deck 2 hit-box `AABB(Vector3(-0.65, -1.80, -0.70), Vector3(1.30, 2.25, 1.05))`, which extended down to `y = 36.20` and enclosed the standing player's eye (`y = 36.62`), causing `_ray_aabb_dist` to return `df = 0.0` and beat `airlock_inner` (`di ≈ 0.56..0.72 m`).
- **Fix:** Shrunk Deck 2 `f_box` to `AABB(Vector3(-0.62, -0.95, -0.68), Vector3(1.24, 1.10, 1.36))` (`y = 37.05..38.15`), required `ray_dir.y > 0.12` to target the ceiling hatch, and gave `airlock_inner` precedence when `di < max_dist` and `ray_dir.y < 0.25`.
- **Proof (`verify_0180.gd` standing at `(0.0, 35.0, 1.75)` clicking inner hatch):**
  `[HATCH] ASSEMBLY_CLICK target=airlock_inner dist=0.56`

### 8. Surface Rig Drag-Look (`game/scripts/shared_look.gd` & `game/scripts/surface_scene.gd`)
- **Fix & Diagnostics:** Added `[SURF_DRAG_DIAG]` instrumentation in `surface_scene.gd::_input()` and updated `SharedLook.handle_mouse_event()` to accept `MOUSE_BUTTON_MASK_LEFT` / `InputEventScreenDrag` even when an initial press event is missed or position is stationary with non-zero `relative` delta.
- **Desktop Proof (`verify_0180.gd`):**
  - `[SURF_DRAG_DIAG] lmb pressed=true pos=(368,384) yaw_deg=-180.0`
  - `[SURF_DRAG_DIAG] ev=InputEventMouseMotion yaw_deg=-180.0->175.9 ... ->151.1 pitch_deg=-66.6`
  - `[VERIFY_0180] Surface drag yaw_before=-180.0 yaw_after=151.1`

---

## Verification Evidence (`evidence/round-0.18.0/`)

- **Desktop (`736×768`, 0 `SCRIPT ERROR`):**
  - `01_wakeup_seated_optimus.png` (`[START] SEATED_BELTED seat=seat_port`, `is_seated=true eye_h=1.248`)
  - `03_deck1_look_down.png` (both knees and toes clear and visible below chest)
  - `04_surface_optimus.png` (surface EVA look-down mid-stride)
- **Emulator (`emulator-5554`, `0.18.0` / `versionCode 52` installed via `D:\Android\Sdk\platform-tools\adb.exe`):**
  - `emu_03_deck1_look_down.png`, `emu_04_surface_optimus.png`
  - `log_02_descent.txt`: `[DESCENT] SEATED_HELD phase=RAIL seated=true eye_h=1.248`
