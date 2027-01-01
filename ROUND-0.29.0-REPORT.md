# SHACKLETON 2030 — ROUND 0.29.0 REPORT (versionCode 84)

**Version:** `0.29.0` (`versionCode=84`)  
**Base:** `0.28.2` / `vc83` (`5650a43`)  
**Code Commit:** `1f3789a`  
**Remote (`origin/main` at code push):** `1f3789a6946e785cdd4f7b7eb2c870461e29cf7b	refs/heads/main`

---

## Summary of Changes

### Part 1 — MNH-1 Hopper Drone (`game/hopper_drone/`)
- Integrated the `hopper_drone` package **unedited** into `game/hopper_drone/` (`drone.glb`, `hopper_drone.gd`, `hopper_drone.tscn`, `README.md`, `test/selftest.gd`, `test/test_flight.tscn`, `test/test_pilot.gd`).
- Package self-test (`godot --headless --fixed-fps 60 --path game -s res://hopper_drone/test/selftest.gd`): **28/28 PASSED (`RESULT: OK (0 failed)`)**.
- **Placement & Controls (`game/scripts/surface_scene.gd`):**
  - Parked at start near the cargo depot (`(-32.0, y, -189.0)`), terrain-snapped via `sample_terrain_y`.
  - Clicking the hopper arms it (`_hopper_armed = true`) and displays `"HOPPER ARMED — CLICK TERRAIN TO HOP"` in `PromptPill`.
  - Clicking open terrain within `120.0 m` launches the hopper on its own controller (`_tick_hopper()`), using physics stopping-distance braking (`max_spd = min(7.5, sqrt(2 * 1.6 * max(0, dist_xz - 0.4)))`) before soft descent.
  - Refills at `20/s` while landed within `6.0 m` of `_depot_hatch_pos` or `player_pos`.
  - Propellant shortfall refuses with `"INSUFFICIENT PROPELLANT"` (no partial hops).
  - **Recon-only fence:** `prospect_ping` marks Suit Map zones via `_mark_zone_scanned()`; does not extract, alter loop math, or satisfy the loop scan step.

### Part 2 — Sensor Outlines (`game/scripts/sensor_outline.gd`)
- Created `SensorOutline` (`class_name SensorOutline`): generates monochrome white see-through silhouettes (`no_depth_test = true`, `grow = true` at `0.045`, `cull_mode = CULL_DISABLED`) for `VIPER ROVER`, `HOPPER`, `KILOPOWER REACTOR`, `CARGO DEPOT`, and `HLS SHIP`.
- `SCAN` (`toggle_scanner()`) triggers `_trigger_sensor_ping()`, illuminating all 5 assets for `6.0 s` with fade over the final `2.0 s`, indoors and outdoors.
- Aiming the centre reticle at a pinged ghost displays `"<NAME> — <DIST> M"` in `PromptPill` (no floating world text).

### Part 3 — Suit Tactical Map (`game/scripts/suit_map_panel.gd`, `visor_hud_panel.gd`, `chip_rail.gd`)
- Created `VisorMapPanel` (`class_name VisorMapPanel`): fullscreen North-up monochrome VisorKit tactical map showing crater rim, shadowed floor, `100 M` & `500 M` range rings, hatched/solid/dimmed ice zones, live `>= 2 Hz` markers (`SHIP`, `DEPOT`, `REACTOR`, `ROVER`, `HOPPER`, `PLAYER` arrow), `LZ X/Z` readout, and `< BACK` / click-away close (capturing movement while open).
- Registered `open_map` in `_registry` and handled in `_on_hud_button()`.
- Added `MAP` chip to interior and surface `ChipRail` sets; expanded `VisorChipRail` (`MAX_CHIPS := 5` with `112 px` compact width when `> 4` chips, keeping `ChipRail` at `x = 996` with no overlap against `StatusStrip`).

---

## Verification Results

### Layer 1 — Headless Tests
- **Hopper self-test (`res://hopper_drone/test/selftest.gd`):** **28/28 PASSED** (`0 failed`).
- **GdUnit4 (`addons\gdUnit4\runtest.cmd -a tests -c`):** **8/8 suites, 14/14 test cases PASSED** (`0 errors | 0 failures | 0 skipped`).

### Layer 2 — MCP Editor Scenarios
- **`S6` (Mining Loop):** **DEFERRED** (per round test scope: recon-only, no loop numbers, extraction gating, or player movement changed).
- **`s12_visorkit.py`:** **PASS** (`S12.1`–`S12.4`)
- **`s12b_hud_follow.py`:** **PASS** (`S12b.1`–`S12b.3`)
- **`s13_human_float.py`:** **PASS** (`S13.1`–`S13.5`)
- **`s18_menu.py`:** **PASS** (`S18.0`–`S18.5`)
- **`s19_altimeter.py`:** **PASS** (`S19.0`–`S19.3`)
- **`s20_hopper.py`:** **PASS**
  - `S20.0 launch_game` — `bridge_ready=True`
  - `S20.1 hopper_parked_at_start` — `airborne=False, prop=100.0, pos=(-32.0,-189.0)`
  - `S20.2 arm_hopper_by_click` — `_hopper_armed=True`
  - `S20.3 hopper_hop_lands_burns_pings` — `landed_err=0.11m`, `prop=100.0->60.8`, `pings=0->4`
  - `S20.4 refill_near_player` — `prop=61.1->81.1`
- **`s21_sensor_map.py`:** **PASS**
  - `S21.0 launch_game` — `bridge_ready=True`
  - `S21.1 scan_activates_ghost_and_reticle_pill` — `timer=5.95s, pill='VIPER ROVER — 70 M'`
  - `S21.2 sensor_outlines_expire` — `timer_after_6s=0.000s`
  - `S21.3 map_opens_captures_movement` — `vis=True, id=map, moved_w=0.0000`
  - `S21.4 map_markers_match_live_nodes` — `err_rover=0.00m, err_hopper=0.00m`
  - `S21.5 confirmed_scan_flips_zone` — `zone0=confirmed`
  - `S21.6 map_close_returns_to_room` — `map_vis_after=False`

### Evidence Screenshots (`evidence/0.29.0/`)
- `evidence/0.29.0/01_hopper_midflight.png` — MNH-1 hopper mid-flight with thruster plume.
- `evidence/0.29.0/02_rover_ghost_outline.png` — Monochrome see-through sensor silhouettes + `VIPER ROVER — 70 M` in `PromptPill` + 5-chip `ChipRail`.
- `evidence/0.29.0/03_suit_map_open.png` — Fullscreen `SUIT TACTICAL MAP · NORTH UP` with rings, zones, live markers, and `< BACK`.

### Android APK & Emulator Verification
- Exported `game/build/shackleton-wave1.apk` (`--export-debug "PICO OpenXR arm64"`).
- Installed on `emulator-5554` (`Performing Streamed Install` -> `Success`).
- `adb -s emulator-5554 shell dumpsys package` verified:
  - `versionCode=84 minSdk=24 targetSdk=36`
  - `versionName=0.29.0`
