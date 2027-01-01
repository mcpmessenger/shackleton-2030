# SHACKLETON 2030 — SPOT FIX 0.29.3 REPORT (versionCode 87)

**Version:** `0.29.3` (`versionCode=87`)  
**Base:** `0.29.2` / `vc86` (`31c77c6`)  
**Code Commit:** `968af46`  
**Remote (`origin/main` at code push):** `968af46fc7e74f0b03c0bfe5497d6417a497fcbc	refs/heads/main`

---

## Summary of Changes & As-Built Values

### Part A — Translucent Glass Overlay (`game/scripts/suit_map_panel.gd`)
- `GLASS_FILL_ALPHA = 0.55` on `VisorMapPanel`'s `StyleBoxFlat` (`Color(0.035, 0.040, 0.048, 0.55)`).
- `_MapCanvas` backing fill `alpha = 0.16`, hypsometric texture modulate `alpha = 0.28`, shadow floor `alpha = 0.24` — live lunar world stays clearly visible through the overlay.

### Part B — Glowing Robot Sensor Traces (`game/scripts/suit_map_panel.gd`)
- Two-pass monochrome white rendering (halo under crisp core; labels stay crisp with no halo):
  - **Major contours / rim / ice outlines:** halo `5.5 px` (`alpha = 0.16`), core `1.6 px` (`alpha = 0.90`).
  - **Minor contours (half-strength halo):** halo `4.0 px` (`alpha = 0.08`), core `1.0 px` (`alpha = 0.48`).
  - **Range rings:** halo `4.5 px` (`alpha = 0.11`), core `1.2 px` (`alpha = 0.65`).
  - **Sweep ring:** halo `5.5 px` (`alpha = 0.12`), core `1.4 px` (`alpha = 0.45`).
  - **Player arrow / N tick:** halo `6.5 px` (`alpha = 0.24`), core `2.0–3.0 px` (`alpha = 0.98`).
  - **Selected range line:** halo `7.0 px` (`alpha = 0.24`), core `2.2 px` (`alpha = 0.98`).

### Part C — Distances on Everything + Marker Selection (`suit_map_panel.gd`, `visor_hud_panel.gd`)
- Asset labels include live or last-known distance: `"ROVER — 61 M"`, `"DEPOT — 227 M · LK 0M"`.
- Ice zones label with distance to zone centre: `"ICE — 274 M"`.
- Tapping a marker (`__map_sel:<key>`) selects it: draws a glowing range line from the player arrow to the marker with midpoint distance (`"227 M"`) and switches the header readout to `"<NAME> · <DIST> M · BRG <DEG>°"`. Tapping open map or the header readout clears selection.

### Part D — Move While Overlay Is Open (`visor_hud_panel.gd`, `surface_scene.gd`)
- `VisorHudPanel.raycast_uv()` only consumes hits on `BACK`, `RANGE`, selection readout, markers, and live `ChipRail` chips (`SCAN`, `JET`, `LAMP`, `HOP`, `MAP`, `MENU`); open map space returns `{"hit": false}` so click-to-move passes through to the world.
- `SurfaceScene` excludes `_active_terminal_id == "map"` from `_tick_walking`, `_tick_driving`, `_try_ground_click_move`, and `handle_world_tap` blocking, while processor/airlock `TilePanel` terminals retain their capture behavior.
- Pressing `MAP` chip while open toggles the overlay closed.

---

## Disclosed Edits to `game/tests/scenarios/s21_sensor_map.py`
- Updated `OUT_DIR` to `evidence\0.29.3` and screenshot to `01_robot_sensor_map.png`.
- Updated **`S21.3`** to **`map_translucent_and_click_move_through`**: asserts `get_fill_alpha() < 0.8` (`0.55`), injects a click-to-move `~12 M` ahead through the open map overlay, and asserts `moved >= 5.0 M` (`5.48 m`) with `map_vis` still `True`.
- Added **`S21.4e distances_and_depot_selection`**: asserts `SHIP` and `ROVER` marker distances match live distances within `2 M`, clicks `__map_sel:depot_pos`, and asserts `DEPOT` selection active, range distance within `2 M`, and header shows `"DEPOT"`.

---

## Verification Results

- **`S6` (Mining Loop):** **DEFERRED** (per spot-fix test scope).
- **GdUnit4 (`addons\gdUnit4\runtest.cmd -a tests -c`):** **8/8 suites, 14/14 test cases PASSED** (`0 errors | 0 failures | 0 skipped`).
- **`s21_sensor_map.py`:** **PASS (all 13 checks)**
  - `S21.0 launch_game` — `bridge_ready=True`
  - `S21.1 scan_activates_ghost_and_reticle_pill` — `timer=5.92s, pill='VIPER ROVER — 70 M'`
  - `S21.2 sensor_outlines_expire` — `timer_after_6s=0.000s`
  - `S21.3 map_translucent_and_click_move_through` — `vis=True, alpha=0.55, moved=5.48m, still_open=True`
  - `S21.4 map_markers_match_live_nodes` — `err_rover=0.00m, err_hopper=0.00m`
  - `S21.4a map_panel_size_92x88` — `size=(1520x828) = (95.0% x 92.0%)`
  - `S21.4b local_default_labels_and_zone_radius` — `range=local, ship_rover_clear=True, any_overlap=False, max_zone_r_err=0.000m`
  - `S21.4e distances_and_depot_selection` — `ship_err=0.00m, rover_err=0.00m, sel_key=depot_pos, depot_err=0.00m, hdr='DEPOT · 227 M · BRG 352°'`
  - `S21.4c heading_up_rotation_90deg` — `d_ship=91.35deg, d_north=91.35deg`
  - `S21.4d topo_contour_accuracy_both_ranges` — `local_err=0.00m (<=10m), crater_err=0.02m (<=50m)`
  - `S21.5b range_toggle_and_reopen_local` — `after_toggle=crater, after_reopen=local`
  - `S21.5 scan_sweep_known_vs_last_known` — `lz_ship_live=True, lz_depot_live=False, z0_known=True, z1_known=False, z0=confirmed`
  - `S21.6 map_close_returns_to_room` — `map_vis_after=False`

### Screenshot
- `evidence/0.29.3/01_robot_sensor_map.png` — Translucent map overlay with live lunar terrain visible through it, glowing contours, distance labels on all markers & ice zones, and `DEPOT` selected with glowing range line + header readout.

### Android APK & Emulator Verification
- Exported `game/build/shackleton-wave1.apk` (`--export-debug "PICO OpenXR arm64"`).
- Installed on `emulator-5554` (`Performing Streamed Install` -> `Success`).
- `adb -s emulator-5554 shell dumpsys package`: `versionCode=87`, `versionName=0.29.3`.
