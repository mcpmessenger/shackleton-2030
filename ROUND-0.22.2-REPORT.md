# ROUND 0.22.2 REPORT — VIPER Rover v2 Swap (vc65)

**Build:** `0.22.2` (`versionCode=65`, `com.shackleton2030.game`)  
**Engine:** Godot `4.8.stable`  
**Package:** `game/viper_rover/` (`viper_rover.gd`, `viper_rover.tscn`, `PACKAGE.md`) — swapped from v1 to v2 (`3,702` tris, `1.70w x 2.50h x 1.71l`).  
**Fences:** No placement, call-site, or game-logic changes; package code untouched (NASA silver/white livery as built); source folder untouched.

---

## 1. `_viper_rover` Call-Site Audit

All `_viper_rover` references in `game/` live in `game/scripts/surface_scene.gd`:

| Location | Call / Reference | v2 Semantics Match | Status |
|---|---|---|---|
| `surface_scene.gd:281` | `var _viper_rover: Node3D = null` | `ViperRover extends Node3D` | MATCH |
| `surface_scene.gd:973-978` | `VIPER_ROVER_SCENE.instantiate()`, `position = (198, y, 18)`, `look_at((268, y, 18), UP)` | Origin at ground centre, forward `-Z`, lowest point `y=0` | MATCH |
| `surface_scene.gd:979` | `_viper_rover.call("set_headlights", true)` | `set_headlights(on: bool) -> void` | MATCH |
| `surface_scene.gd:980` | `_set_layer_recursive(_viper_rover, 4)` | Runtime `Rig` tree under `ViperRover` | MATCH |
| `surface_scene.gd:3795-3796` | `_viper_rover.visible = not in_float` | `Node3D.visible` | MATCH |
| `surface_scene.gd:3849-3850` | `_viper_rover.call("set_mast_pan", sin(_total_t * 0.65) * 60.0)` | `set_mast_pan(degrees: float) -> void` (absolute yaw, unclamped) | MATCH |

`set_drill_active` and `set_wheel_spin` are not called anywhere in the game (the drivable LTV rover is separate under `game/rover_model/`). Zero v1-only dependencies found.

---

## 2. MCP Spot-Check Results (`evidence/0.22.2/`)

Inspected at VIPER's live parking spot `(198.0, -41.299, 18.0)`:

| Check | Action / Call | Asserted Result | Status | Screenshot |
|---|---|---|---|---|
| 1. Editor load | `--headless --editor --quit` | `Editor layout ready.`, 0 script errors | PASS | — |
| 2. Front 3/4 framing & clearances | Camera at `vp + (3.4, 1.9, -2.6)` | 2.50 m mast + vertical solar arrays clear all props/terrain (nearest props > 70 m away) | PASS | `evidence/0.22.2/01_viper_front_3q.png` |
| 3. Side framing | Camera at `vp + (0.0, 1.5, -4.2)` | Clean silhouette, wheels on ground, no clipping | PASS | `evidence/0.22.2/02_viper_side.png` |
| 4. Headlights OFF -> ON | `set_headlights(false)` then `set_headlights(true)` | `HeadlightL` & `HeadlightR` `[False, False]` -> `[True, True]` | PASS | — |
| 5. Mast pan | `set_mast_pan(-60.0)` then `set_mast_pan(60.0)` | `Rig/MastHead.rotation_degrees.y` `-60.00` -> `60.00` | PASS | — |

*(Note: During live MCP inspection, `SurfaceScene` `process_mode` was temporarily set to `4` so `SurfaceScene._process()` would not overwrite `set_mast_pan`, then restored to `0`.)*

---

## 3. Full Regression Pack & APK Verification

- **Layer 1 (`GdUnit4 v6.2.3`, `addons\gdUnit4\runtest.cmd -a tests -c`):** **10/10 PASSED**, 0 errors, 0 failures, exit code `0`.
- **Layer 2 MCP Scenarios (`game/tests/scenarios/`):**
  - `s1_belt_chain.py`: **PASS** (`S1.1`–`S1.7`)
  - `s2_parked_gate.py`: **PASS** (`S2.1`–`S2.5`)
  - `s3_optimus_v2.py`: **PASS** (`S3.1`–`S3.3`: seated `eye_height=1.248`, `cull_mask=13`, standing `eye_height=1.614`)
  - `s4_descent_ride.py`: **PASS** (`53` samples, `max_abs_drift=0.0000m`, `stages=[0, 1, 2, 3, 4]`, `_is_belted=True`)
  - `s5_rover.py`: **PASS** (`S5.1`–`S5.6`: `rover_speed=2.98`, `dist=7.14m`, `rover_yaw 0.250->1.212`, `decel=0.000`, `mode=1`)
- **APK & Emulator (`emulator-5554`):**
  - Exported `game/build/shackleton-wave1.apk` (`--export-debug "PICO OpenXR arm64"`).
  - Installed via `adb -s emulator-5554 install -r` -> `Success`.
  - Verified via `adb shell dumpsys package com.shackleton2030.game`: `versionCode=65`, `versionName=0.22.2`.
- **Git Push Verification (`origin/main`):**
  - `git push origin master:main` advanced `refs/heads/main` to `c10f947d5dbdfd71f28e12af0a7fc2fb07619f2f` (verified via `git ls-remote https://github.com/mcpmessenger/shackleton-2030.git refs/heads/main`).
