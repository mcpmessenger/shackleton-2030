# ROUND 0.31.1 (vc92) — HOTFIX: READ THE XR THUMBSTICKS (EMULATOR WASD)

- **Base:** `0.31.0 / vc91` (`25ea0aa`)
- **Shipped:** `0.31.1 / vc92` (`4b2870c`, APK installed & verified on `emulator-5554`)

## OpenXR Actions Bound & Emulator Hand
- **OpenXR Action:** `primary` (`Vector2`, `action_type = 2`) in `game/openxr_action_map.tres`, bound to `/user/hand/left/input/thumbstick` (`_xr_left`, driven by the PICO emulator's WASD -> **left hand** thumbstick conversion) and `/user/hand/right/input/thumbstick` (`_xr_right`, driven by IJKL -> **right hand** thumbstick conversion).
- **Interaction Profiles:** Added `/interaction_profiles/bytedance/pico_neo3_controller` alongside `/interaction_profiles/bytedance/pico4_controller`, `/interaction_profiles/oculus/touch_controller`, and `/interaction_profiles/khr/generic_controller`, and explicitly set `openxr/default_action_map="res://openxr_action_map.tres"` in `game/project.godot`.
- **Shared Move / Look Merge:** `SurfaceScene._gather_move_input()` sums `key_v` (`move_left/right/forward/back` + HUD holds) and `stick_v` (`_xr_left.get_vector2(&"primary")` + `_xr_stick_test`) into one unit-clamped `manual_v` vector used identically by on-foot walking and rover driving (`_tick_driving`). `SharedLook.tick_controllers()` reads `_xr_right.get_vector2(&"primary")` alongside joypad right-stick axes.

## Blue Lines Verdict
Both the blue ray across the terrain (`main.gd:177` `menu_laser` on `menu_right`, `Color(0.36, 0.72, 1.0)`) and the blue remnant at the ship (`surface_scene.gd:1232,1238` `m_frame` / `m_guide` airlock strips) were ours; both are now monochrome (`Color(0.85, 0.88, 0.92)` and `Color(0.76, 0.78, 0.82)` / `Color(0.78, 0.80, 0.84)`).

## Disclosed Test Edits & Results
- **`game/tests/scenarios/s23_input_paths.py`:** Added `S23.5 xr_stick_merges_into_move_vector` (sets `_xr_stick_test = Vector2(0, 1)` and asserts `get_merged_move_input()` returns `[0, -1]`) and stabilized `S23.4` companion distance tracking. *Disclosure:* Desktop editor scenarios have no active OpenXR HMD/controller runtime, so the PICO emulator's live WASD -> OpenXR left-thumbstick channel itself cannot be exercised from the scenario layer; closing gate is live playtest on the emulator.
- **GdUnit4 (`tests/`):** `8/8` suites, `14/14` test cases passed, `0` errors, `0` failures.
- **S21 (`game/tests/scenarios/s21_sensor_map.py`):** `14/14` passed.
- **S22 (`game/tests/scenarios/s22_lunarlink_radio.py`):** `11/11` passed.
- **S23 (`game/tests/scenarios/s23_input_paths.py`):** `6/6` passed (`S23.5 xr_stick=(0,1) -> merged=[0, -1]`).
- **S24 (`game/tests/scenarios/s24_nav_rover.py`):** `7/7` passed.
- **S6 (`s6_mining_loop.py`):** DEFERRED (per hotfix test scope).

## Android & Remote Verification
- **APK:** `0.31.1 / versionCode=92` installed on `emulator-5554` (`dumpsys package`: `versionCode=92`, `versionName=0.31.1`).
- **`git ls-remote`:**
```text
4b2870c3592a86d5ae6c79a2ad149f99723f0c0a	refs/heads/main
```
