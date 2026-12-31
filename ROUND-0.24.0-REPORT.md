# ROUND 0.24.0 REPORT — Interior: Windows, Seal, HLS Fidelity (`versionCode 73`)

Base: `0.23.1 / vc72` (`df64354`)  
Shipped: `0.24.0` / `versionCode 73`

## Per-Part Measurements & Changes

### Part 1 — Windows at Eye Level (v4 `hls_exterior` + `cabin_builder.gd`)
- Integrated v4 `hls_exterior` (`hls_exterior.gd`, `.glb`, `.tscn`, `README.md`, `self_test.gd`) into `game/hls_exterior/`.
- Measured live shipped `WindowAnchors`:
  - `Window4.y = 42.9344`
  - `WindowLower4.y = 41.9656`
  - **Measured glass pair centre:** `42.4500` (spec: `42.45 +/- 0.05`).
- Shifted `game/scripts/cabin_builder.gd` interior viewport opening up to match v4 `ViewportInner` (`41.30..43.50`, cabin-local `0.50..2.70`):
  - Lower skirt height: `0.16 -> 0.50`
  - Header start: `2.60 -> 2.65` (overlapping `ViewportInner` top `2.70` by `0.05 m` to close the radial edge)
  - Outer-edge gap filler (`>30 deg`): height `2.22 m` centered at `y = 1.60`

### Part 2 — Seal the Ship (Deck 2 + `hls_shell_kit.gd`)
- **B1:** Added flat bulkhead panels (`height = 2.93 m`, Deck 2 floor `35.00` to Deck 1 underside `37.93`) closing both outer airlock-to-arc-wall wedges, cheek panels flanking the hatches, center divider bulkhead, and overhead headers.
- **B2:** Raised Deck 2 arc wall (`Deck2HullArcWall`) height `2.50 -> 2.93 m`.
- **B4:** Trimmed airlock cap discs (`Airlock_Stbd_Cap`, `Airlock_Port_Cap`) to `r = 1.05 m` centered at `(±1.35, 3.15)` so they remain inside the `r = 4.50 m` hull.
- **B5:** Added end-cap quads to `HlsShellKit.make_arc_wall()` (`game/scripts/hls_shell_kit.gd`) for all open arcs (`absf(ang_end_deg - ang_start_deg) < 359.9`).

### Part 3 — Twin Airlocks
- Built two cylindrical airlocks (`r = 1.28 m`, `h = 2.45 m`, `z_center = 3.15 m`) at `x = ±1.35 m`:
  - **Starboard (`AIRLOCK 1`, `x = +1.35`):** functional airlock (`AIRLOCK_INNER_Z = 2.30`, `AIRLOCK_OUTER_Z = 4.00`), full hatch / cycle / objective / interact / walk-bounds path moved to it.
  - **Port (`AIRLOCK 2`, `x = -1.35`):** dressed and sealed with static closed hatches at both ends and `AIRLOCK 2` labels.
- Widened exterior apron (`Vector3(4.0, 0.14, 1.35)` at `z = 4.38`) and apron walk bounds (`±1.85 m` for `z <= 4.78`) to connect the starboard airlock to the elevator at `(0, 5.40)`.

### Part 4 — Tank Bulkhead
- Added `TankDomeBulkhead` (`SphereMesh`, `r = 4.35 m`, shallow dome height `0.90 m` centered at local `y = -0.52`, `~34.5 m` world Y) under `HlsAirlockDeck`, with metallic tank finish and `PROPULSION TANKAGE — LOX / CH4 BULKHEAD` signage.

## Files Changed

- `game/hls_exterior/` (`hls_exterior.gd`, `hls_exterior.glb`, `hls_exterior.tscn`, `README.md`, `self_test.gd`)
- `game/scripts/cabin_builder.gd`
- `game/scripts/hls_shell_kit.gd`
- `game/scripts/surface_scene.gd`
- `game/export_presets.cfg`
- `game/tests/scenarios/s6_mining_loop.py`
- `game/tests/scenarios/s11_interior_seal.py`

## Verification Results

### 1. `hls_exterior` v4 Self-Test
Command: `Godot_v4.8-stable_win64_console.exe --headless --path C:\Users\senti\shackleton-2028\game -s res://hls_exterior/self_test.gd`  
Result: `20840 tris (budget 30000)`, `pair centre y = 42.4500 (expected 42.4500)`, `=== ALL CHECKS PASSED ===`.

### 2. Full GdUnit4 Suite
Command: `cmd /c "addons\gdUnit4\runtest.cmd -a tests -c"`  
Result: `Executed test suites: (8/8)`, `Executed test cases: (14/14)`, `0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans`, Exit code `0`.

### 3. MCP Scenarios
- **`s11_interior_seal.py`** (Exit code `0`):
  - `S11.1 launch_game`: `bridge_ready=True`
  - `S11.2 v4_window_band_center`: `upper=42.9344, lower=41.9656, center=42.4500`
  - `S11.3 deck2_seal_and_tank_dome`: `TankDomeBulkhead=True`
  - Named screenshots in `evidence/0.24.0/`:
    - `01_cabin_windows_eye_level.png`
    - `02_deck2_airlock_flank_out_down.png`
    - `03_deck2_wall_head_az0.png`
    - `04_deck2_wall_head_az90.png`
    - `05_deck2_wall_head_az270.png`
    - `06_twin_airlocks_deck2.png`
- **`s6_mining_loop.py`** (Exit code `0`, all 7 stages):
  - `S6.1 enter_surface`: `reserves=4, player_pos=[0, 0.35, 5.40]`
  - `S6.2 prospect_marker`: `conc=90.5`
  - `S6.3 extract_regolith`: `extracted=52.7kg, site1 256.8->204.1`
  - `S6.4 haul_surface`: `loaded=52.7kg, expected_speed_scale=0.921`
  - `S6.5 haul_up`: `freight_kg=52.7, stockpile=52.7`
  - `S6.6 process_batch`: `water=28.6, o2=17, h2=2.1, res=5`
  - `S6.7 bank_depot`: `shipments=1, water=25`
- **`s8_float_and_hop.py`** (Exit code `0`): `S8.1`, `S8.2`, `S8.3`, `S8.3b`, `S8.4` all PASS (`apex=1.23m`).
- **`s9_rover_exit.py`** (Exit code `0`): `S9.1`–`S9.7` all PASS.

### 4. Headless Editor Load & Android APK (`emulator-5554`)
- Headless editor load (`--editor --quit`): Exit code `0`, 0 script errors.
- Exported `0.24.0 / vc73` (`--export-debug "PICO OpenXR arm64" build\shackleton-wave1.apk`) -> Exit code `0`.
- Installed on `emulator-5554` (`Performing Streamed Install` -> `Success`).
- `adb -s emulator-5554 shell dumpsys package com.shackleton2030.game`:
```text
    versionCode=73 minSdk=24 targetSdk=36
    versionName=0.24.0
```

## Git Remote Verification

`git ls-remote https://github.com/mcpmessenger/shackleton-2030.git refs/heads/main`:
```text
6d97f221cb68c19c3a9dcf5ed5e68bf1bdf28a47	refs/heads/main
```
