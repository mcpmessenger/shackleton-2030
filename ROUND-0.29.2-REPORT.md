# SHACKLETON 2030 — BUILD 0.29.2 REPORT (versionCode 86)

**Version:** `0.29.2` (`versionCode=86`)  
**Base:** `0.29.1` / `vc85` (`d0944ed`)  
**Code Commit:** `fa75ed5`  
**Remote (`origin/main` at code push):** `fa75ed5a781f9f4d5d8c320c1a8068c009176923	refs/heads/main`

---

## Conventions & As-Built Numbers

### Part A — Full-Visor Size (`game/scripts/suit_map_panel.gd`, `visor_hud_panel.gd`)
- **Panel Rect:** positioned at `(40, 36)`, `custom_minimum_size = Vector2(1520, 828)` on `1600 x 900` HUD quad -> measured `1556 x 835` (`97.2%` width x `92.8%` height; requirement `>= 92% x >= 88%`).
- **Typography:** all map labels, contour elevation labels, ring labels, header coordinate/heading readout, footer buttons, legend, and rim `N` indicator are `>= 26 px` (`26 px` / `32 px` title).
- **Marker Glyphs (+50%):** `SHIP` `10.5 px`, `DEPOT`/`REACTOR`/`ROVER` `9.0 px`, `HOPPER` `8.25 px`, player arrow `16.5 px` tip / `10.5 px` tail / `9.75 px` half-width.

### Part B — Heading-Up, Player-Centred (`game/scripts/suit_map_panel.gd`, `visor_hud_panel.gd`)
- **North Convention:** world `-Z` = North (`000°`), `+X` = East (`090°`), `+Z` = South (`180°`), `-X` = West (`270°`). `look_yaw = 0` faces `-Z` (North); `+look_yaw` turns counter-clockwise (left).
- **Heading-Up Transform:** map centre = `player_pos`. Forward basis `fwd_xz = (-sin(yaw), -cos(yaw))`, right basis `right_xz = (cos(yaw), -sin(yaw))`. Smoothly lerped via `lerp_angle(display_yaw, target_yaw, min(1, dt * 10))` in `VisorHudPanel._process(dt)`.
- **Rim North Indicator:** tick + `"N"` (`26 px`) rides the canvas edge at `(sin(yaw), -cos(yaw))`.
- **Range Rings:** `50 / 100 / 250 M` (`LOCAL`), `100 / 250 / 500 M` (`CRATER`), centred on the player. Header shows `X`, `Z`, and `HDG` (`000°..359°`).

### Part C — Topographic Contours & Hypsometric Bands (`game/scripts/suit_map_panel.gd`, `surface_scene.gd`)
- **Precomputed Once & Cached (`_ensure_topo_cache()` at `SurfaceScene._ready()`):**
  - `LOCAL`: `71 x 71` grid (`[-420, +420] m`, `step = 12 m`), minor `2 m` / major `10 m` labelled contours, generation time **`191.1 ms`**.
  - `CRATER`: `61 x 61` grid (`[-600, +600] m`, `step = 20 m`), minor `10 m` / major `50 m` labelled contours, generation time **`53.2 ms`**.
- **Layer Order:** monochrome hypsometric bands (higher = lighter) -> shadow-floor shading -> minor/major contours + elevation labels -> crater rim -> sweep ring -> ice zones -> range rings -> asset markers + de-collided labels -> player arrow -> rim `N` tick.

### Part D — Scan-Fed Map (`game/scripts/surface_scene.gd`, `suit_map_panel.gd`)
- **Sweep Stamp:** `_trigger_sensor_ping()` stamps `_map_sweep_pos = player_pos`, `_map_sweep_radius = 120.0 m`, `_map_sweep_time_s = _total_t`. One free sweep is seeded at `(0, 0, 0)` at game start (`_total_t = 0.0`).
- **Freshness (`<= 300.0 s` / 5 min) & Radius (`<= 120.0 m`):**
  - Inside fresh sweep: assets draw **LIVE** (solid square) and ice zones show true state (`confirmed` solid / `empty` dim / `unscanned` hatch).
  - Outside sweep or `> 5 min`: assets draw as **HOLLOW LAST-KNOWN** diamonds labelled `"<NAME> · <N>M"`, and ice zones show suspect-hatch only (`known = false`).
  - Display-only: sim truth and loop scan steps are untouched.

---

## Disclosed Edits to `game/tests/scenarios/s21_sensor_map.py`
- Updated `OUT_DIR` to `evidence\0.29.2` and screenshot to `01_suit_map_heading_up.png`.
- Added **`S21.4a map_panel_size_92x88`**: asserts `SuitMapPanel` rect is `>= 92%` width x `>= 88%` height of `1600 x 900`.
- Added **`S21.4c heading_up_rotation_90deg`**: faces due North via `look_at_world`, turns `+90°` West via `look_at_world`, asserts `SHIP` bearing and `N` tick bearing both rotate `90° +/- 3°`.
- Added **`S21.4d topo_contour_accuracy_both_ranges`**: spot-checks a labelled major contour against `sample_terrain_y(wx, wz)` in `LOCAL` (`<= 10 m`) and `CRATER` (`<= 50 m`).
- Updated **`S21.5 scan_sweep_known_vs_last_known`**: verifies `SHIP` live vs `DEPOT` last-known at LZ, then scans at `(160, 20)` and verifies zone 0 (`108 m`) `known == True` and zone 1 (`155 m`) `known == False`.

---

## Verification Results

- **`S6` (Mining Loop):** **DEFERRED** (per spot-fix test scope).
- **GdUnit4 (`addons\gdUnit4\runtest.cmd -a tests -c`):** **8/8 suites, 14/14 test cases PASSED** (`0 errors | 0 failures | 0 skipped`).
- **`s21_sensor_map.py`:** **PASS (all 12 checks)**
  - `S21.0 launch_game` — `bridge_ready=True`
  - `S21.1 scan_activates_ghost_and_reticle_pill` — `timer=5.92s, pill='VIPER ROVER — 70 M'`
  - `S21.2 sensor_outlines_expire` — `timer_after_6s=0.000s`
  - `S21.3 map_opens_captures_movement` — `vis=True, id=map, moved_w=0.0000`
  - `S21.4 map_markers_match_live_nodes` — `err_rover=0.00m, err_hopper=0.00m`
  - `S21.4a map_panel_size_92x88` — `size=(1556x835) = (97.2% x 92.8%)`
  - `S21.4b local_default_labels_and_zone_radius` — `range=local, ship_rover_clear=True, any_overlap=False, max_zone_r_err=0.000m`
  - `S21.4c heading_up_rotation_90deg` — `d_ship=89.10deg, d_north=89.10deg`
  - `S21.4d topo_contour_accuracy_both_ranges` — `local_err=0.00m (<=10m), crater_err=0.02m (<=50m)`
  - `S21.5b range_toggle_and_reopen_local` — `after_toggle=crater, after_reopen=local`
  - `S21.5 scan_sweep_known_vs_last_known` — `lz_ship_live=True, lz_depot_live=False, z0_known=True, z1_known=False, z0=confirmed`
  - `S21.6 map_close_returns_to_room` — `map_vis_after=False`

### Screenshot
- `evidence/0.29.2/01_suit_map_heading_up.png` — Full-visor heading-up map facing West (`HDG 271°`), `N` tick on right rim, topographic contours under markers, live `SHIP`/`ROVER`, and hollow last-known `DEPOT`/`REACTOR`/`HOPPER` markers.

### Android APK & Emulator Verification
- Exported `game/build/shackleton-wave1.apk` (`--export-debug "PICO OpenXR arm64"`).
- Installed on `emulator-5554` (`Performing Streamed Install` -> `Success`).
- `adb -s emulator-5554 shell dumpsys package`: `versionCode=86`, `versionName=0.29.2`.
