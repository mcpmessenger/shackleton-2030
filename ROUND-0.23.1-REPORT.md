# ROUND 0.23.1 REPORT — Rover Exit Loop Fix (`versionCode 72`)

Base: `0.23.0 / vc71` (`864897a`)  
Shipped: `0.23.1` / `versionCode 72`

## Fix Summary

1. **Shrunk world-tap rover sphere (`game/scripts/surface_scene.gd`):**
   - Changed `_ray_sphere_dist(ray_orig, ray_dir, rover_pos + Vector3(0.0, 0.95, 0.0), 1.85, max_dist)` to `rover_pos + Vector3(0.0, 0.80, 0.0), 1.10`.
2. **Exit latch (`_rover_exit_latch`):**
   - Set `_rover_exit_latch = true` in `exit_rover()` and raised `_rover_exit_until_ms` backstop from `500` to `1500` ms.
   - Cleared `_rover_exit_latch = false` permanently (for that exit) in `_tick_walking()` once `player_pos.distance_to(rover_pos) > 2.8`, and on deliberate `board_rover()` (HUD `BOARD` chip remains live at all times).
   - While `_rover_exit_latch` is true in `handle_world_tap()`, taps hitting the rover sphere without `_carrying_canister` log `[ROVER] REBOARD_SUPPRESSED dist=...` and fall through to `_try_ground_click_move()`. `load_rover` (when `_carrying_canister` is true) is unaffected.
3. **Version Bump:** `game/export_presets.cfg` updated to `version/code=72`, `version/name="0.23.1"`.

## Files Changed

- `game/export_presets.cfg`
- `game/scripts/surface_scene.gd`
- `game/tests/scenarios/s9_rover_exit.py`

## Verification Results

### 1. MCP Scenario `s9_rover_exit.py`
Command: `python -u C:\Users\senti\shackleton-2028\game\tests\scenarios\s9_rover_exit.py`  
Result: Exit code `0`:
```text
[PASS] S9.1 launch_game — bridge_ready=True
[PASS] S9.2 drive_and_stop — driven=5.47m
[PASS] S9.3 exit_rover_latched — mode=1, _rover_exit_latch=True
[PASS] S9.4 ground_click_past_rover — mode=1, click_move=True, moved=0.55m
[PASS] S9.5 ground_click_beside_rover — mode=1, click_move=True, moved=1.36m
[PASS] S9.6 ground_click_away_from_rover — mode=1, click_move=True, moved=1.57m
[PASS] S9.7 click_rover_body_reboards — mode=2 (DRIVING)
```

### 2. Full GdUnit4 Suite
Command: `cmd /c "addons\gdUnit4\runtest.cmd -a tests -c"`  
Result: `Executed test suites: (8/8)`, `Executed test cases: (14/14)`, `0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans`, Exit code `0`.

### 3. Headless Editor Load & Android APK (`emulator-5554`)
- Headless editor load (`--editor --quit`): Exit code `0`, 0 script errors.
- Exported `0.23.1 / vc72` (`--export-debug "PICO OpenXR arm64" build\shackleton-wave1.apk`) -> Exit code `0`.
- Installed on `emulator-5554` (`Performing Streamed Install` -> `Success`).
- `adb -s emulator-5554 shell dumpsys package com.shackleton2030.game`:
```text
    versionCode=72 minSdk=24 targetSdk=36
    versionName=0.23.1
```

## Git Remote Verification

`git ls-remote https://github.com/mcpmessenger/shackleton-2030.git refs/heads/main`:
```text
5d4a3ee39674f87195961d5afccb22e45b4c4770	refs/heads/main
```
