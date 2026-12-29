# Shackleton 2030 — Round 0.21.7 Report: Rover Seat + Clickable Drive (A10)

**Version:** `0.21.7` (`versionCode 62`)  
**Base Commit:** `a96518d`  
**Date:** Dec 28, 2026  

---

## Seat Measurements & Placement Fix

- **`ltv_rover.tscn` anchors:** `SeatDriver` `Marker3D` at `(-0.46, 1.00, -0.05)` in rover-local space; rover seat pan top `y = 0.88` (`sd_local.y - 0.12`).
- **`OptimusPlayer` v2 seated contract (`game/optimus_player/PACKAGE.md`):** seat top `y = 0.46`, seat centre `z = +0.43` behind robot origin, seated eye `1.248`.
- **Previous bug (`surface_scene.gd:3782-3784`):** placed `_robot` at `Vector3(-0.35, 0.0, 0.35) + rover_fwd * 0.43` (`(-0.35, 0.0, -0.08)`), putting feet at `y = 0.0` (below rover floor) and hips at `z = +0.35` (behind `SeatDriver`).
- **Fix (`game/scripts/surface_scene.gd`):** placed driver `_robot` at `_rover.to_global(Vector3(sd_local.x, sd_local.y - 0.58, sd_local.z - 0.43))` (`(-0.46, 0.42, -0.48)` in rover-local space):
  - Feet on rover floor (`y = 0.42`)
  - Buttocks/thighs on seat pan (`0.42 + 0.46 = 0.88`)
  - Hips at `SeatDriver.z` (`-0.48 + 0.43 = -0.05`), back at backrest (`-0.48 + 0.54 = +0.06`)
  - Companion passenger (`_sync_companion_in_rover`) left untouched with `ROVER_CREW_FIT_OFFSET`.

---

## Clickable Drive Controls

- **`game/scripts/beat_panel.gd`:** Added `get_button_at_uv(uv: Vector2) -> String` for continuous hold detection.
- **`game/scripts/main.gd` (`_process_menu_interaction`):** While `_lmb_down` or XR trigger/gamepad A is held over `UnitHudPanel` buttons `rover_fwd`, `rover_rev`, `rover_left`, or `rover_right`, calls `SurfaceScene.set_hud_hold(hold_btn)` (and suppresses fullscreen open on release); clears to `""` on release or pointer exit.
- **`game/scripts/surface_scene.gd`:**
  - Added `rover_fwd` (`FWD`), `rover_rev` (`REV`), `rover_left` (`LEFT`), `rover_right` (`RIGHT`) to `UnitHudPanel` in `Mode.DRIVING`, with matching branches in `_on_hud_button()`.
  - Wired `_hud_drive_held` into `_gather_move_input()` (`key_v`) so keys, XR stick, and HUD holds share the exact same throttle/steer/cargo-scaling pipeline (`ROVER_MAX_SPEED 3.0`, `ROVER_ACCEL 2.4`, `ROVER_TURN_RATE 1.15` untouched).

---

## S5 Rover Scenario (`game/tests/scenarios/s5_rover.py`, `evidence/0.21.7/`)

| Step | Assertion | Result | Screenshot |
|---|---|---|---|
| `S5.1 launch_game` | `bridge_ready == true` | **PASS** | — |
| `S5.2 board_rover_seated` | `mode == 2` (`Mode.DRIVING`), side + FP views captured | **PASS** | `01_rover_seated_side.png`, `02_rover_driver_fp.png` |
| `S5.3 hold_fwd_drive` | Hold `FWD` ~3 s via `runtime_inject_input`: `rover_speed = 2.99`, `dist = 7.15 m` (`>= 2.0 m`) | **PASS** | — |
| `S5.4 hold_left_steer` | Hold `LEFT` ~1.5 s via `runtime_inject_input`: `rover_yaw` `0.250 -> 1.220` | **PASS** | — |
| `S5.5 release_decel_to_zero` | Release all -> `rover_speed = 0.000` | **PASS** | — |
| `S5.6 exit_rover_walking` | `exit_rover()` -> `mode == 1` (`Mode.WALKING`) | **PASS** | — |

---

## Full Regression Pack Status

- **Layer 1 (GdUnit4 `v6.2.3`):** `10/10` test cases PASSED (`0` errors, `0` failures, exit code `0`, including `T2` over the 4 new rover HUD button IDs).
- **Layer 2 (Breakpoint MCP):** `S1` (`7/7`), `S2` (`9/9`), `S3` (`3/3`), `S4` (`3/3`), `S5` (`6/6`) — all **PASS** (exit code `0`).
- **Editor Load:** 0 script errors (`Editor layout ready.`).
- **Build & Install:** `game/build/shackleton-wave1.apk` (`0.21.7`, `versionCode 62`) installed on `emulator-5554`.
