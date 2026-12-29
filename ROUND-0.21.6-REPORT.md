# Shackleton 2030 — Round 0.21.6 Report: Belted-Descent Pinning (A8) + Float/Walk Tell (A9)

**Version:** `0.21.6` (`versionCode 61`)  
**Base Commit:** `4649714`  
**Date:** Dec 28, 2026  

---

## Part 1 — Diagnosis (Before Fix, `0.21.5`)

### Diverging Mover
`MenuXROrigin/MenuXRCamera` diverged above the cabin seat during descent because of a **two-stage frame-order lag**:
1. `Main._process()` called `SurfaceScene.sync_camera_origin(menu_origin, menu_cam)` **before** `SurfaceScene._process()` ran `_tick_flight(dt)`, so `MenuXRCamera` rendered at the **previous frame's** altitude while `_ship_root` and `_float_cabin` dropped by `v_ship * dt` (up to `+120 m/s * dt` during `DESCEND_RAIL`).
2. Inside `SurfaceScene._process()`, `_update_head_rig()` ran **before** `_update_robot_unit(dt)`, reading `_robot`'s previous-frame transform, and `_update_robot_unit()` computed `FLOAT_SEAT_PORT_POS + Vector3(0.0, ship_y, 0.0)` instead of deriving directly from `_float_cabin`'s actual global transform.

### Part 1 Offset Table (~2 Hz Sample Across Full Descent, Before Fix)
*(Expected seated camera-above-seat height at initial pitch `-12°` is `+1.223 m`; `ORBIT_HOLD` baseline `+1.223 m`.)*

| Time (s) | Stage | Alt (m) | `cam_y` (m) | `seat_y` (m) | `rob_y` (m) | `cam_y - seat_y` (m) |
|---|---|---|---|---|---|---|
| 0.01 | `ORBIT_HOLD` | 1000.00 | 1042.023 | 1040.800 | 1040.800 | `+1.223` |
| 0.56 | `DESCEND_RAIL` | 999.38 | 1041.824 | 1037.828 | 1037.180 | **`+3.996`** (+2.773 m ceiling drift) |
| 3.66 | `DESCEND_RAIL` | 664.66 | 706.912 | 704.801 | 704.493 | **`+2.110`** |
| 7.82 | `DESCEND_RAIL` | 332.49 | 374.805 | 372.406 | 372.087 | **`+2.399`** |
| 11.65 | `DESCEND_RAIL` | 153.27 | 195.369 | 193.915 | 193.838 | `+1.454` |
| 14.76 | `DESCEND_QUIET` | 99.71 | 141.742 | 140.482 | 140.460 | `+1.260` |
| 15.79 | `DESCEND_AUTOLAND` | 86.78 | 128.868 | 127.441 | 127.383 | `+1.427` |
| 20.97 | `DESCEND_AUTOLAND` | 20.97 | 63.018 | 61.728 | 61.706 | `+1.290` |
| 26.86 | `LANDED` | 0.00 | 42.023 | 40.800 | 40.800 | `+1.223` |

- **Before screenshots (`evidence/0.21.6/`):** `01_before_mid_rail.png` (camera visibly near cabin ceiling looking down at floor/second chair) and `02_before_mid_autoland.png`.

---

## Part 2 & 3 — Fixes (`game/scripts/surface_scene.gd`)

1. **A8 — Seat Pinning (`_update_robot_unit`, `_update_head_rig`, `sync_camera_origin`):**
   - Reordered `_process()` so `_update_robot_unit(dt)` runs **before** `_update_head_rig()`.
   - When `cabin_seated` (`_player_deck == 0 and _is_belted`), `_robot.global_position` is derived directly from `_float_cabin.to_global(Vector3(FLOAT_SEAT_PORT_POS.x, 0.0, FLOAT_SEAT_PORT_POS.z))` (single source of truth), and `player_vel` is zeroed.
   - `sync_camera_origin()` caches `_cam_origin` / `_cam_node` and is called again at the end of `_update_head_rig()`, locking `MenuXROrigin/MenuXRCamera` to `_robot.to_global(_robot.get_eye_position(look_pitch))` in the **same frame** across all flight stages (`ORBIT_HOLD` through `LANDED`).
2. **A9 — Float/Walk Tell (`_tick_walking`, `_refresh_hud`):**
   - **Motion:** Unbelted in `ORBIT_HOLD` glides with inertia (`lerpf` acceleration/damping, `walk_bob_phase = 0.0`, no step audio, gentle float height `FLOAT_CABIN_Y + 0.14 + 0.04 * sin(...)`, `_robot.set_move_speed(0.0)`). Unbelted after `LANDED` walks grounded at `FLOAT_CABIN_Y`, step-paced, stopping immediately when input stops.
   - **HUD readout:** Existing `UnitHudPanel` title bar shows `BELTED`, `ZERO-G — DRIFT`, or `SURFACE — WALK` on Deck 0 (no new panels).

---

## S4 Descent Ride Samples (`game/tests/scenarios/s4_descent_ride.py`, After Fix)

Same-frame samples (`runtime_time_scale(0.0)` -> read `cam_y` & `seat_y` -> `runtime_time_scale(1.0)`), **53 samples** across `ORBIT_HOLD`, `DESCEND_RAIL`, `DESCEND_QUIET`, `DESCEND_AUTOLAND`, `LANDED`:

| Stage | Alt (m) | `cam_y` (m) | `seat_y` (m) | `head_rel` (m) | Drift vs Baseline (m) |
|---|---|---|---|---|---|
| `ORBIT_HOLD` | 1000.00 | 1042.023 | 1040.800 | 1.223 | `+0.0000` |
| `DESCEND_RAIL` | 999.47 | 1041.493 | 1040.271 | 1.223 | `+0.0000` |
| `DESCEND_RAIL` | 625.29 | 667.315 | 666.092 | 1.223 | `+0.0000` |
| `DESCEND_RAIL` | 309.34 | 351.367 | 350.144 | 1.223 | `-0.0000` |
| `DESCEND_QUIET` | 99.05 | 141.071 | 139.848 | 1.223 | `-0.0000` |
| `DESCEND_AUTOLAND` | 60.78 | 102.801 | 101.578 | 1.223 | `-0.0000` |
| `DESCEND_AUTOLAND` | 16.86 | 58.881 | 57.659 | 1.223 | `-0.0000` |
| `LANDED` | 0.00 | 42.023 | 40.800 | 1.223 | `-0.0000` |

- **S4 Result:** `max_abs_drift = 0.0000 m` (`<= 0.05 m` threshold), `_is_belted == True` at `LANDED`.
- **After screenshots (`evidence/0.21.6/`):** `03_after_mid_rail.png` and `04_after_mid_autoland.png` (camera rock-solid at seated eye level with `OPT-SHK-01 · BELTED`).

---

## Full Regression Suite Status

- **Layer 1 (GdUnit4 `v6.2.3`):** `10/10` test cases PASSED (`0` errors, `0` failures, exit code `0`).
- **Layer 2 (Breakpoint MCP):**
  - `s1_belt_chain.py`: 7/7 `PASS` (exit code `0`)
  - `s2_parked_gate.py`: 9/9 `PASS` (exit code `0`)
  - `s3_optimus_v2.py`: 3/3 `PASS` (exit code `0`)
  - `s4_descent_ride.py`: 3/3 `PASS` (exit code `0`, `max_abs_drift=0.0000 m`)
- **Editor Load:** 0 script errors (`Editor layout ready.`).
- **Build & Install:** `game/build/shackleton-wave1.apk` (`0.21.6`, `versionCode 61`) installed on `emulator-5554`.
