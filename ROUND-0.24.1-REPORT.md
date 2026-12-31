# ROUND 0.24.1 REPORT — Float Deck Post-Landing Fix (`versionCode 74`)

Base: `0.24.0 / vc73` (`b4bfa27`)  
Shipped: `0.24.1` / `versionCode 74`

## Fix Summary

- **Root cause:** `SurfaceScene.is_zero_g_drift()` required `_flight_stage == FlightStage.ORBIT_HOLD`, preventing zero-G float from engaging on deck 0 (float cabin) after landing (`FlightStage.LANDED`).
- **Fix (`game/scripts/surface_scene.gd`):** Removed the `_flight_stage == FlightStage.ORBIT_HOLD` condition from `is_zero_g_drift()`:
  ```gdscript
  func is_zero_g_drift() -> bool:
  	return mode == Mode.WALKING and _on_airlock_deck and _player_deck == 0 and not _is_belted
  ```
- **Tests:**
  - Updated `game/tests/test_float_and_hop.gd` (`test_drift_gate_orbit_hold_vs_landed`) to assert `is_zero_g_drift()` is `true` in both `ORBIT_HOLD` and `LANDED` when unbelted on deck 0 in `Mode.WALKING`, and `false` when belted or on deck 1.
  - Added `game/tests/scenarios/s8b_float_landed.py` covering the post-landing entry path (Deck 2 -> Deck 1 -> Deck 0 ceiling hatch in `FlightStage.LANDED`, assert `is_zero_g_drift == true`, `RISE` `dy > +0.5 m`, `SINK`).
- **Version Bump:** `game/export_presets.cfg` updated to `version/code=74`, `version/name="0.24.1"`.

## Files Changed

- `game/export_presets.cfg`
- `game/scripts/surface_scene.gd`
- `game/tests/test_float_and_hop.gd`
- `game/tests/scenarios/s8b_float_landed.py`

## Verification Results

### 1. MCP Scenario `s8b_float_landed.py` (Post-Landing Path)
Command: `python -u C:\Users\senti\shackleton-2028\game\tests\scenarios\s8b_float_landed.py`  
Result: Exit code `0`:
```text
[PASS] S8b.1 landed_float_cabin_zero_g — flight_stage=0, belted=False, is_zero_g_drift=True
[PASS] S8b.2 landed_drift_rise — y 41.63->42.47 (dy=+0.84m)
[PASS] S8b.3 landed_drift_sink — y 42.47->41.84 (dy=-0.64m)
```

### 2. MCP Scenario `s8_float_and_hop.py` (Orbit Path + Lunar Hop)
Command: `python -u C:\Users\senti\shackleton-2028\game\tests\scenarios\s8_float_and_hop.py`  
Result: Exit code `0`:
```text
[PASS] S8.1 unbuckle_zero_g — is_zero_g_drift=True
[PASS] S8.2 drift_rise_and_momentum — y 41.15->41.98->carry 42.32 (dy=+1.17m)
[PASS] S8.3 drift_sink — y 42.32->41.62 (dy=-0.70m)
[PASS] S8.3b drift_xz_and_momentum — xz_move=0.43m, xz_carry=0.35m
[PASS] S8.4 lunar_hop — apex=1.23m, landed_y=0.62 vs terrain=0.62
```

### 3. Full GdUnit4 Suite
Command: `cmd /c "addons\gdUnit4\runtest.cmd -a tests -c"`  
Result: `Executed test suites: (8/8)`, `Executed test cases: (14/14)`, `0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans`, Exit code `0`.

### 4. Headless Editor Load & Android APK (`emulator-5554`)
- Headless editor load (`--editor --quit`): Exit code `0`, 0 script errors.
- Exported `0.24.1 / vc74` (`--export-debug "PICO OpenXR arm64" build\shackleton-wave1.apk`) -> Exit code `0`.
- Installed on `emulator-5554` (`Performing Streamed Install` -> `Success`).
- `adb -s emulator-5554 shell dumpsys package com.shackleton2030.game`:
```text
    versionCode=74 minSdk=24 targetSdk=36
    versionName=0.24.1
```

## Git Remote Verification

`git ls-remote https://github.com/mcpmessenger/shackleton-2030.git refs/heads/main`:
```text
c095020d44498447179d515352c235ff39f1aab6	refs/heads/main
```
