# ROUND 0.23.0 REPORT — Float Restoration + Lunar Hop (`versionCode 71`)

Base: `origin/main` `246c595` (`0.22.7 / vc70`)  
Shipped: `0.23.0` / `versionCode 71`

## Part 1 — Drift Gate Diagnosis

Headless wake-and-unbuckle run (`main.gd` -> `_enter_mode("cabin", true)` -> wake -> `unbuckle_cabin_seat()`):
```text
[W2] ENTER_MODE mode=cabin full_run=true
[WAKE] CONTROL_HANDOVER via=click
[SEAT] UNBUCKLED deck=float_cabin pos=(-1.15,40.80,1.10)
[DRIFT] stage=1 deck=0 on_deck=true belted=false zero_g=true
```
**Diagnosis:** On `vc70`, `is_zero_g_drift` already evaluated to `true` (`stage=1` `ORBIT_HOLD`, `deck=0`, `on_deck=true`, `belted=false`, `zero_g=true`) immediately upon unbuckling. It felt like a flat planar walk because `_tick_walking()` only computed 2D XZ `fwd`/`right` movement vectors (`y = 0`) and hard-pinned `player_pos.y = FLOAT_CABIN_Y + 0.14 + 0.04 * sin(_total_t * 1.1)` every frame.

## Changes Implemented

1. **True 3D Zero-G Float (`ORBIT_HOLD`, unbuckled, float cabin):**
   - `is_zero_g_drift()` helper + 1 Hz `[DRIFT]` diagnostic logging while unbuckled in the cabin (`_log_drift_state()`).
   - 3D movement wish along look yaw+pitch (`fwd_3d` / `right_3d`), plus explicit `drift_rise` (`RISE`) and `drift_sink` (`SINK`) registry actions + HUD chips, plus XR right-stick Y (`_xr_right.get_vector2(&"primary").y`).
   - Wired `"drift_rise"` and `"drift_sink"` into `main.gd`'s hold-button list (`is_hold_drive`) so holding the HUD chips drives continuous vertical thrust.
   - Unpinned Y inside the cabin with soft vertical bounds (`FLOAT_CABIN_Y + 0.35` to `FLOAT_CABIN_Y + 4.20 - 0.45`), 3-axis momentum (`lerp` accel `2.2/s`, release decay `0.65/s`), XZ radius clamp `3.55 m`, and walk bob / step audio suppressed while drifting. `LANDED` cabin behavior remains walk.
2. **Lunar Hop (surface only):**
   - Registered `"hop"` (`HOP`) action, available only when `Mode.WALKING`, `LANDED`, on the surface (`not _on_airlock_deck`, `not _is_belted`, `not _airborne`).
   - Vertical velocity `v0 = 2.0 * _loop.get_rover_speed_scale()` (floor `0.70`), lunar gravity `1.62 m/s^2`, horizontal velocity carried through the arc, landing via `sample_terrain_y()`, no double-hop mid-air.
   - Takeoff and landing `CPUParticles3D` dust bursts (`_spawn_hop_dust()`), soft landing step sound, walk bob and step sounds paused while airborne.
   - Input via `HOP` HUD chip, desktop `KEY_SPACE`, and XR right thumbstick click (`&"primary_click"`).
3. **Version Bump:** `game/export_presets.cfg` updated to `version/code=71`, `version/name="0.23.0"`.

## Files Changed

- `game/export_presets.cfg`
- `game/scripts/main.gd`
- `game/scripts/surface_scene.gd`
- `game/tests/test_float_and_hop.gd` (+ `.uid`)
- `game/tests/test_registry_surfaces.gd`
- `game/tests/scenarios/s8_float_and_hop.py`

## Verification Results

### 1. Headless Editor Load
Command: `Godot_v4.8-stable_win64_console.exe --headless --path C:\Users\senti\shackleton-2028\game --editor --quit`  
Result: Exit code `0`, 0 script errors.

### 2. Full GdUnit4 Suite
Command: `cmd /c "addons\gdUnit4\runtest.cmd -a tests -c"`  
Result: `Executed test suites: (8/8)`, `Executed test cases: (14/14)`, `0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans`, Exit code `0`.
Suites passed:
- `test_audio_streams.gd` (1/1)
- `test_belt_rules.gd` (3/3)
- `test_drag_click.gd` (2/2)
- `test_float_and_hop.gd` (2/2: `test_drift_gate_orbit_hold_vs_landed`, `test_hop_physics_apex_and_refusals`)
- `test_hud_dispatcher.gd` (1/1)
- `test_mining_math.gd` (3/3)
- `test_parked_gate.gd` (1/1)
- `test_registry_surfaces.gd` (1/1)

### 3. MCP Scenario `s8_float_and_hop.py`
Command: `python -u C:\Users\senti\shackleton-2028\game\tests\scenarios\s8_float_and_hop.py`  
Result: Exit code `0`:
```text
[PASS] S8.1 unbuckle_zero_g — is_zero_g_drift=True
[PASS] S8.2 drift_rise_and_momentum — y 41.15->42.00->carry 42.35 (dy=+1.20m)
[PASS] S8.3 drift_sink — y 42.35->41.65 (dy=-0.70m)
[PASS] S8.3b drift_xz_and_momentum — xz_move=0.43m, xz_carry=0.32m
[PASS] S8.4 lunar_hop — apex=1.23m, landed_y=0.62 vs terrain=0.62
```
Screenshots saved:
- `evidence/0.23.0/mid_drift_high.png`
- `evidence/0.23.0/mid_drift_low.png`
- `evidence/0.23.0/hop_apex.png`

### 4. Android APK Export & Emulator Install (`emulator-5554`)
Command: `Godot_v4.8-stable_win64_console.exe --headless --path C:\Users\senti\shackleton-2028\game --export-debug "PICO OpenXR arm64" build\shackleton-wave1.apk` -> Exit code `0`.  
Installed on `emulator-5554` (`Performing Streamed Install` -> `Success`).  
`adb -s emulator-5554 shell dumpsys package com.shackleton2030.game`:
```text
    versionCode=71 minSdk=24 targetSdk=36
    versionName=0.23.0
```

## Git Remote Verification

`git ls-remote https://github.com/mcpmessenger/shackleton-2030.git refs/heads/main`:
```text
a83ba33a32d7eb056c4e05e74abd495b0c1eda51	refs/heads/main
```
