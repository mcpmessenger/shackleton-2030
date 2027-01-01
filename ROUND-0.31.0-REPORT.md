# ROUND 0.31.0 (vc91) — MAP NAV, ROVER INPUTS, ROVER MAP TV, VISOR & LOCOMOTION

- **Base:** `0.30.1 / vc90` (`2d9f95d`)
- **Shipped:** `0.31.0 / vc91` (`b0f3b91`, APK installed & verified on `emulator-5554`)

## Summary of Changes
1. **Part 1 — Map Destination NAV & Autowalk:**
   - **Nav steering approach (one line):** Direct horizontal vector steering (`_gather_move_input` -> `WALK_SPEED * cargo_scale`) toward the map-selected world/asset coordinate with gentle look-yaw alignment, 3.0 m arrival, 5.0 s no-progress `NAV · BLOCKED`, and instant cancellation on any manual input.
   - Right-click (or `>= 0.55 s` stationary LMB/touch long-press) on the open `VisorMapPanel` (`main.gd` + `visor_hud_panel.gd:raycast_map_uv`) sets a terrain waypoint or live asset destination.
   - Surface hull push-out cylinder (`r = 4.65 m` around `(0, 0)`) prevents clipping through the HLS hull and triggers `NAV · BLOCKED`; fixed false `fall_recovery` when walking on the ground beneath the top-parked elevator platform.
   - Pulsing target + range line rendered on `VisorMapPanel`, `"NAV · <DEST> · <M>"` in map header and below `StatusStrip` (`NavReadout`) when map is closed.
2. **Part 2 — Rover Input Parity (plus 0.30.1 Visor/Locomotion/Input foundation):**
   - `project.godot` binds `move_forward/back/left/right` (WASD + Arrow keys + Left Stick), `look_*` (Right Stick), `interact` (Joy A), `back` (Joy B), `menu` (Joy Start), and `exit_rover` (Joy Y).
   - `SurfaceScene._tick_driving()` consumes `_gather_move_input()` so WASD, Arrow keys, Joypad left stick, and HUD holds share one input path; Pad Y calls `exit_rover()`. Rover forward direction verified (`throt = -drv.y > 0` drives along `fwd`).
   - On-foot `_update_robot_unit()` faces `travel_yaw` with positive forward stride (eliminating moonwalking/backpedalling); `VisorProbe` (`astronaut.gd`) + `PlayerVisorProbe` (`surface_scene.gd`) use `AMBIENT_ENVIRONMENT` at 2 Hz in `SurfaceScene`.
3. **Part 3 — Live Map on Rover Dashboard TV:**
   - `_build_rover_tv()` mounts a `640x400` `SubViewport` hosting a compact `VisorMapPanel` (`set_compact_mode(true)`) fed by the same `_build_suit_map_data(rover_pos, rover_yaw)` builder, rendered live onto `_rover.set_display_texture(...)`.
4. **Part 4 — Remove Blue Indicator Highlights:**
   - Removed `DiegeticGuideLight` (`_guide_light` in `surface_scene.gd`, `_float_guide_light` in `main.gd`, `_click_move_beacon`); prompt pill, door plates, and reticle feedback remain.

## Disclosed Test Edits
1. **`game/tests/scenarios/s6_mining_loop.py`:** Added `KEY_1 = 49` and changed menu launch from `KEY_0` to `KEY_1` to match the `0.28.0` sequential Mission Select numbering (`1 = NEW GAME`).
2. **`game/tests/scenarios/s23_input_paths.py`:** New scenario testing `S23.0`–`S23.4` (2 Hz visor probe refreshes on surface, joypad forward facing/model yaw alignment, Arrow Up distance, joypad left-stick distance parity).
3. **`game/tests/scenarios/s24_nav_rover.py`:** New scenario testing `S24.0`–`S24.6` (map RMB NAV autowalk + arrival, manual key cancel, ship hull `NAV · BLOCKED` with no clip-through, rover WASD/arrow/joypad drive parity, rover TV marker count parity, zero blue interactable highlights).

## Test Results
- **GdUnit4 (`tests/`):** `8/8` suites, `14/14` test cases passed, `0` errors, `0` failures.
- **S6 (`game/tests/scenarios/s6_mining_loop.py`):** `7/7` stages passed (`S6.1`–`S6.7`; `extracted=52.8 kg`, `speed_scale=0.921`, `water=28.7 L`, `o2=17.0 kg`, `h2=2.1 kg`, `depot_shipments=1`, `depot_water_L=25`).
- **S21 (`game/tests/scenarios/s21_sensor_map.py`):** `14/14` passed.
- **S22 (`game/tests/scenarios/s22_lunarlink_radio.py`):** `11/11` passed (including 60 s SYNTH soak, 10 rapid switches, `S22.6` fallback, descent with SYNTH).
- **S23 (`game/tests/scenarios/s23_input_paths.py`):** `5/5` passed (`dot=1.000`, `model_yaw_err=0.00deg`, `dist_arrow=2.78m`, `dist_joy=2.79m`, `diff=0.3%`).
- **S24 (`game/tests/scenarios/s24_nav_rover.py`):** `7/7` passed (`S24.1` `39.5m -> NAV · ARRIVED`, `S24.2` manual cancel, `S24.3` `NAV · BLOCKED` `min_r=4.46m`, `S24.4` `wasd=2.92 / arrow=2.86 / joy=3.00 m/s`, `S24.5` `tv_markers=5 == suit_markers=5`, `S24.6` `highlight_count=0`).

## Screenshots
- `evidence/0.31.0/01_map_nav_destination.png` — Suit map with `NAV · WAYPOINT · 40 M` destination + pulsing marker + range line.
- `evidence/0.31.0/02_rover_cockpit_tv_map.png` — Rover cockpit with live topographic map on dashboard TV.
- `evidence/0.31.0/03_airlock_no_blue_slabs.png` — Airlock view with zero translucent blue highlight slabs.
- `evidence/0.30.1/01_crewmate_visor_surface.png` — Crewmate face-on visor reflecting surface/sky tones.
- `evidence/0.30.1/02_player_mid_stride.png` — Player mid-stride walking away from camera.

## Android & Remote Verification
- **APK:** `0.31.0 / versionCode=91` installed on `emulator-5554` (`dumpsys package`: `versionCode=91`, `versionName=0.31.0`).
- **`git ls-remote`:**
```text
b0f3b917d8699d4254814fdcffb0876f2370a1cd	refs/heads/main
```
