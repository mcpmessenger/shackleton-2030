# ROUND 0.24.2 REPORT — Airlock Usability: Restore Big Lock + About-Face Fix (`versionCode 75`)

Base: `0.24.1 / vc74` (`a5ff428`)  
Shipped: `0.24.2` / `versionCode 75`

## Changes & Measurements

### Part 1 — Restore Centred Airlock + Dressed `AIRLOCK 2` + Seal
- Restored the functional airlock to the centred geometry on `x = 0.0` (`game/scripts/surface_scene.gd`):
  - `AIRLOCK_X = 0.0`
  - `AIRLOCK_CYL_RADIUS = 1.30`, `AIRLOCK_CYL_HEIGHT = 2.45` (`13.01 m^3`), `AIRLOCK_CYL_CENTER_Z = 3.585`
  - `AIRLOCK_INNER_Z = 2.65`, `AIRLOCK_OUTER_Z = 4.52`
  - Align glide target `(0.0, ELEVATOR_TOP_Y, 3.60)` -> `AIRLOCK_OUTER_Z`
  - `AirlockCylinderCap` kept trimmed at `r = 1.05` (B4).
- Kept `AIRLOCK 2` as dressed, sealed closed hatch doors on the port Deck 2 bulkhead (`(-1.85, 1.05, 3.38)`, `rot_y = 170 deg`) with `AIRLOCK 2` signage, no chamber, and no cycle.
- Re-closed B1 flanking bulkheads (`height = 2.93 m`, `y = 1.465`) between the centred airlock shoulders `(±1.30, 3.585)` and the `36/324 deg` Deck 2 arc-wall ends `(±2.48, 3.41)`, plus cheek panels and overhead headers.
- Windows (`v4`, `42.4500`) and `TankDomeBulkhead` remain untouched.

### Part 2 — About-Face Fix
- Removed the forced `_look.set_angles(deg_to_rad(38.0), deg_to_rad(-4.0))` calls on both `airlock_inner -> "airlock"` and `airlock_outer -> "airlock"` in `transit_completed` (`game/scripts/surface_scene.gd`), preserving the player's current yaw/pitch on airlock entry.

### Version Bump
- `game/export_presets.cfg` updated to `version/code=75`, `version/name="0.24.2"`.

## Files Changed

- `game/export_presets.cfg`
- `game/scripts/surface_scene.gd`
- `game/tests/scenarios/s6_mining_loop.py`
- `game/tests/scenarios/s11_interior_seal.py`

## Verification Results

### 1. Full GdUnit4 Suite
Command: `cmd /c "addons\gdUnit4\runtest.cmd -a tests -c"`  
Result: `Executed test suites: (8/8)`, `Executed test cases: (14/14)`, `0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans`, Exit code `0`.

### 2. MCP Scenario `s11_interior_seal.py`
Command: `python -u C:\Users\senti\shackleton-2028\game\tests\scenarios\s11_interior_seal.py`  
Result: Exit code `0`:
```text
[PASS] S11.1 launch_game — bridge_ready=True
[PASS] S11.2 v4_window_band_center — upper=42.9344, lower=41.9656, center=42.4500
[PASS] S11.3 deck2_seal_and_tank_dome — TankDomeBulkhead=True
[PASS] S11.4 airlock_inner_yaw_continuity — yaw -180.0->-180.0 deg (diff=0.0)
[PASS] S11.5 airlock_outer_yaw_continuity — yaw -1.1->-1.1 deg (diff=0.0)
```
Screenshots saved in `evidence/0.24.2/`:
- `01_cabin_windows_eye_level.png`
- `02_deck2_airlock_flank_out_down.png`
- `03_deck2_wall_head_az0.png`
- `04_deck2_wall_head_az90.png`
- `05_deck2_wall_head_az270.png`
- `06_twin_airlocks_deck2.png`
- `07_airlock_chamber_inside.png`

### 3. MCP Scenario `s6_mining_loop.py`
Command: `python -u C:\Users\senti\shackleton-2028\game\tests\scenarios\s6_mining_loop.py`  
Result: Exit code `0` (all 7 stages):
- `S6.1 enter_surface`: `reserves=4, player_pos=[0, 0.35, 5.40]`
- `S6.2 prospect_marker`: `conc=90.5`
- `S6.3 extract_regolith`: `extracted=52.7kg, site1 256.8->204.1`
- `S6.4 haul_surface`: `loaded=52.7kg, expected_speed_scale=0.921`
- `S6.5 haul_up`: `freight_kg=52.7, stockpile=52.7`
- `S6.6 process_batch`: `water=28.6, o2=17, h2=2.1, res=5`
- `S6.7 bank_depot`: `shipments=1, water=25`

### 4. Headless Editor Load & Android APK (`emulator-5554`)
- Headless editor load (`--editor --quit`): Exit code `0`, 0 script errors.
- Exported `0.24.2 / vc75` (`--export-debug "PICO OpenXR arm64" build\shackleton-wave1.apk`) -> Exit code `0`.
- Installed on `emulator-5554` (`Performing Streamed Install` -> `Success`).
- `adb -s emulator-5554 shell dumpsys package com.shackleton2030.game`:
```text
    versionCode=75 minSdk=24 targetSdk=36
    versionName=0.24.2
```

## Git Remote Verification

`git ls-remote https://github.com/mcpmessenger/shackleton-2030.git refs/heads/main`:
```text
9cc8db224ee729680c95df3520c90ab48fb06404	refs/heads/main
```
