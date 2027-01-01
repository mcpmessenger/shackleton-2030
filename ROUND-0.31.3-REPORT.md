# ROUND 0.31.3 (vc94) — EMULATOR INPUT TRUTH + ROVER NAV-DRIVE

- **Base:** `0.31.2 / vc93` (`c106280`)
- **Shipped:** `0.31.3 / vc94` (`fe2b551`, APK installed & verified on `emulator-5554`)

## Part 1 — PICO Emulator Controller Input Investigation
- **Config Inspected:** `D:\PICO\swan_rls_spaceos_oversea_K_pico_emulator_win64_20261130\picoAvdConfig\avd\Pico_avd\controller_settings.ini` and emulator docs (`skills/emulator-test-server-client/references/operations.md`, `pointer-actions.md`):
  ```ini
  [Left_Controller]
  LC_Left=65    ; A
  LC_Right=68   ; D
  LC_Up=87      ; W
  LC_Down=83    ; S
  ...
  [Right_Controller]
  RC_Left=74    ; J
  RC_Right=76   ; L
  RC_Up=73      ; I
  RC_Down=75    ; K
  ```
- **Finding:** `controller_settings.ini` only binds keycodes for `LC_Left/Right/Up/Down` (`WASD`) and `RC_Left/Right/Up/Down` (`IJKL`), and the emulator toggles between `TOOL_KEYBOARD` (`keyboardInputOpen`) and `TOOL_CONTROLLER` (`controllerKeyOpen`, gated by `onlineHand`: `0=left`, `1=right`, `2=both`). There is **no** INI setting or keymap option to remap `LC_Up/Down/Left/Right` from virtual controller pose/emulator control to OpenXR `/user/hand/left/input/thumbstick` axes when `PRIMARY: OK` already shows `(0.00, 0.00)` with `W` held. Part 2 (Rover NAV-drive) is therefore the standing emulator answer alongside on-foot click/NAV-walk.
- **`DEBUG-XR` Extension:** Extended `get_debug_xr_text()` (`game/scripts/surface_scene.gd`) to include the active OpenXR tracker profile basename per hand:
  `XR L (x, y) [<left_profile>] · R (x, y) [<right_profile>] · PRIMARY: OK / MISSING`

## Part 2 — Rover NAV-Drive
- Seated in `Mode.DRIVING`, clicking terrain (`handle_world_tap` -> `_raycast_terrain(260 m)`) or right-clicking / long-pressing on the open `VisorMapPanel` sets a drive destination (`set_nav_world`).
- `_gather_move_input()` computes signed angle error to `_nav_target`, steers smoothly (`clampf(ang_err * 1.8, -1.0, 1.0)`), avoids the HLS hull (`r = 5.4 m` push-out + tangential steer bias when `r < 6.4 m`), and respects steep-wall slope guards.
- Arrival within `3.0 m` -> `NAV · ARRIVED`; `5.0 s` without progress -> `NAV · BLOCKED`; any manual drive input (keys, pad, stick, HUD hold) cancels NAV immediately.

## Part 3 — Monochrome Click-to-Move Ring
- Replaced `_click_move_beacon` with `_build_monochrome_ring()` (`ClickMoveRing`): a two-pass monochrome white halo + core `TorusMesh` ring.

## Test Results
- **GdUnit4 (`tests/`):** `8/8` suites, `14/14` test cases passed, `0` errors, `0` failures.
- **S21 (`game/tests/scenarios/s21_sensor_map.py`):** `14/14` passed.
- **S23 (`game/tests/scenarios/s23_input_paths.py`):** `6/6` passed (`S23.5` unchanged).
- **S24 (`game/tests/scenarios/s24_nav_rover.py`):** `9/9` passed:
  - `S24.7 rover_nav_drive_arrives`: `d0=61.5m`, `driven=58.9m`, `status='NAV · ARRIVED'`.
  - `S24.8 rover_nav_manual_cancel`: `before=True`, `after=None`.
- **S6 (`game/tests/scenarios/s6_mining_loop.py`):** `7/7` stages passed (`S6.1`–`S6.7`; `extracted=52.7 kg`, `speed_scale=0.921`, `water=28.6 L`, `o2=17.0 kg`, `h2=2.1 kg`, `depot_shipments=1`, `depot_water_L=25`).

## Screenshots
- `evidence/0.31.3/01_rover_nav_mid_drive_tv.png` — Rover NAV mid-drive (`SPEED 3.0 M/S`, `NAV · DRIVE · 53 M`, `DEBUG-XR` line).
- `evidence/0.31.3/02_click_move_ring_monochrome.png` — Monochrome two-pass halo+core click-to-move ring.

## Android & Remote Verification
- **APK:** `0.31.3 / versionCode=94` installed on `emulator-5554` (`dumpsys package`: `versionCode=94`, `versionName=0.31.3`).
- **`git ls-remote`:**
```text
fe2b551ed69f5637b15e7b636ab1d96a0eb25b82	refs/heads/main
```
