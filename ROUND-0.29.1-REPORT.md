# SHACKLETON 2030 — SPOT FIX 0.29.1 REPORT (versionCode 85)

**Version:** `0.29.1` (`versionCode=85`)  
**Base:** `0.29.0` / `vc84` (`ec7aa9e`)  
**Code Commit:** `67d037b`  
**Remote (`origin/main` at code push):** `67d037b3cd71c55d68400454e1b6c1aa2ed197e2	refs/heads/main`

---

## Summary of Changes

### 1. Default LOCAL View + `RANGE` Toggle (`game/scripts/suit_map_panel.gd`, `visor_hud_panel.gd`)
- **Default view (`RANGE_LOCAL`):** `250 M` radius centred on the LZ site `(0, 0)`, with rings at `50 M`, `100 M`, and `250 M`.
- **`RANGE` chip on panel (`_range_btn` / `__map_range`):** toggles `LOCAL <-> CRATER` (the `500 M` wide view with crater rim and shadowed floor).
- **Always opens on `LOCAL`:** `open_map()` resets to `RANGE_LOCAL` on every open.
- **Hit-testing & tap routing (`visor_hud_panel.gd`):** added `"__map_range"` to `_hit_control_id()`, `get_chip_uv()`, and `handle_tap()` (handled directly on `map_panel` to avoid duplicate signal toggling). Chip rail (`chip_rail.gd`) untouched.

### 2. Marker Label De-Collision (`game/scripts/suit_map_panel.gd`)
- `_MapCanvas._place_label_rect()` checks every marker label's bounding box against previously placed labels, marker icons, and the player arrow (`3.0 px` padding).
- Overlapping labels are staggered radially across `[24, 40, 58, 78, 98, 120] px` at `16` angles inside canvas bounds, drawing a thin monochrome leader line back to the marker when displaced.
- Exposed `get_label_rects()` for bounding-box verification.

### 3. True-Radius Ice Zones (`game/scripts/suit_map_panel.gd`)
- Ice zones draw at exact `zr = data_radius_m * px_per_m` at both `LOCAL` and `CRATER` ranges (no point-circle floor clamping):
  - **Suspect (`unscanned`):** diagonal 45° hatched area inside the true-radius circle + perimeter arc.
  - **Confirmed (`confirmed`):** solid translucent fill + crisp outline at true radius.
  - **Scanned-empty (`empty`):** dim outline at true radius.
- Exposed `get_zone_draw_info()` for radius verification.

---

## Disclosed Edits to `game/tests/scenarios/s21_sensor_map.py`
- Updated `OUT_DIR` from `evidence\0.29.0` to `evidence\0.29.1` and screenshot name to `01_suit_map_local.png`.
- Added `_refresh_hud(True)` + `step_frames(2)` after positioning the player on the surface.
- Added diagnostic fallback info inside `click_hud_ctrl` when `pt is None`.
- Added **`S21.4b local_default_labels_and_zone_radius`**: asserts `get_range_mode() == "local"`, `SHIP` vs `ROVER` bounding boxes do not intersect, no two label bounding boxes overlap, and `max(|radius_px / px_per_m - data_radius_m|) <= 0.5 m`.
- Added **`S21.5b range_toggle_and_reopen_local`**: clicks `__map_range` -> asserts `crater`, closes via `__back`, re-opens via `open_map` -> asserts `local`.

---

## Verification Results

- **`S6` (Mining Loop):** **DEFERRED** (per spot-fix test scope).
- **GdUnit4 (`addons\gdUnit4\runtest.cmd -a tests -c`):** **8/8 suites, 14/14 test cases PASSED** (`0 errors | 0 failures | 0 skipped`).
- **`s21_sensor_map.py`:** **PASS (all 9 checks)**
  - `S21.0 launch_game` — `bridge_ready=True`
  - `S21.1 scan_activates_ghost_and_reticle_pill` — `timer=5.95s, pill='VIPER ROVER — 70 M'`
  - `S21.2 sensor_outlines_expire` — `timer_after_6s=0.000s`
  - `S21.3 map_opens_captures_movement` — `vis=True, id=map, moved_w=0.0000`
  - `S21.4 map_markers_match_live_nodes` — `err_rover=0.00m, err_hopper=0.00m`
  - `S21.4b local_default_labels_and_zone_radius` — `range=local, ship_rover_clear=True, any_overlap=False, max_zone_r_err=0.000m`
  - `S21.5 confirmed_scan_flips_zone` — `zone0=confirmed`
  - `S21.5b range_toggle_and_reopen_local` — `after_toggle=crater, after_reopen=local`
  - `S21.6 map_close_returns_to_room` — `map_vis_after=False`

### Screenshot
- `evidence/0.29.1/01_suit_map_local.png` — Suit Map in `LOCAL` (`250 M`) view showing `50 / 100 / 250 M` rings, spread site markers (`SHIP`, `ROVER`, `DEPOT`, `HOPPER`, `REACTOR`) with non-overlapping labels + leader lines, hatched & solid true-radius ice zones, and `RANGE: LOCAL` footer chip.

### Android APK & Emulator Verification
- Exported `game/build/shackleton-wave1.apk` (`--export-debug "PICO OpenXR arm64"`).
- Installed on `emulator-5554` (`Performing Streamed Install` -> `Success`).
- `adb -s emulator-5554 shell dumpsys package`: `versionCode=85`, `versionName=0.29.1`.
