# SHACKLETON 2030 — SPOT FIX 0.29.4 REPORT (versionCode 88)

**Version:** `0.29.4` (`versionCode=88`)  
**Base:** `0.29.3` / `vc87` (`223ad44`)  
**Code Commit:** `4041674`  
**Remote (`origin/main` at code push):** `404167438db543ca24ccebcde1823e75df1fb740	refs/heads/main`

---

## Summary of Changes & Values As Built

### Fix 1 — Dark Underlay Pass + 1 px Label Outlines (`game/scripts/suit_map_panel.gd`)
- **Underlay Pass:** `_trace_line`, `_trace_polyline`, `_trace_multiline`, and `_trace_arc` now draw a black underlay pass first at `UNDERLAY_COL = Color(0.0, 0.0, 0.0, 0.38)` (`alpha = 0.38`) and width `halo_w + 2.0 px` (`UNDERLAY_PAD_W = 2.0`) beneath the halo and bright core across all contours, rings, sweep ring, rim ring, ice zone outlines, marker glyphs, leader lines, range line, player arrow, and N tick.
- **Panel Fill Alpha:** unchanged at `GLASS_FILL_ALPHA = 0.55`.
- **Label Outline Pass:** `_draw_outlined_string()` draws a `1 px` dark outline (`(±1, 0)` and `(0, ±1)` in `Color(0.0, 0.0, 0.0, 0.85)`) under every map canvas label (contour elevations, ring labels, ice zone labels, marker labels, range midpoint distance, N label).
- Exposed `get_trace_style()` on `VisorMapPanel` for automated verification.

### Fix 2 — Hide Objective Card While Map Is Open (`game/scripts/visorkit/visor_hud_panel.gd`)
- Connected `map_panel.visibility_changed` in `VisorHudPanel._init()` so `card.visible = not map_panel.visible`.
- Opening the suit map hides `MissionCard`; closing the map restores `MissionCard` visibility without altering objective state or any other HUD element.

---

## Disclosed Edits to `game/tests/scenarios/s21_sensor_map.py`
- Updated `OUT_DIR` to `evidence\0.29.4` and screenshot to `01_map_bright_contrast.png` (pitched slightly down onto bright sunlit regolith).
- Added **`S21.3b underlay_style_and_card_hidden`**: asserts `MissionCard.visible == False` while map is open and `get_trace_style()` reports `underlay_active == True`, `underlay_alpha >= 0.3` (`0.38`), `underlay_pad_px >= 2.0` (`2.0`), `label_outline_px == 1`.
- Updated **`S21.6 map_close_returns_to_room`**: also asserts `MissionCard.visible == True` after closing the map.

---

## Verification Results

- **`S6` (Mining Loop):** **DEFERRED** (per spot-fix test scope).
- **GdUnit4 (`addons\gdUnit4\runtest.cmd -a tests -c`):** **8/8 suites, 14/14 test cases PASSED** (`0 errors | 0 failures | 0 skipped`).
- **`s21_sensor_map.py`:** **PASS (all 14 checks)**
  - `S21.0 launch_game` — `bridge_ready=True`
  - `S21.1 scan_activates_ghost_and_reticle_pill` — `timer=5.94s, pill='VIPER ROVER — 70 M'`
  - `S21.2 sensor_outlines_expire` — `timer_after_6s=0.000s`
  - `S21.3 map_translucent_and_click_move_through` — `vis=True, alpha=0.55, moved=5.29m, still_open=True`
  - `S21.3b underlay_style_and_card_hidden` — `card_vis_open=False, underlay_active=True, underlay_alpha=0.38, underlay_pad_px=2, label_outline_px=1`
  - `S21.4 map_markers_match_live_nodes` — `err_rover=0.00m, err_hopper=0.00m`
  - `S21.4a map_panel_size_92x88` — `size=(1520x828) = (95.0% x 92.0%)`
  - `S21.4b local_default_labels_and_zone_radius` — `range=local, ship_rover_clear=True, any_overlap=False, max_zone_r_err=0.000m`
  - `S21.4e distances_and_depot_selection` — `ship_err=0.00m, rover_err=0.00m, sel_key=depot_pos, depot_err=0.00m, hdr='DEPOT · 227 M · BRG 352°'`
  - `S21.4c heading_up_rotation_90deg` — `d_ship=91.98deg, d_north=91.98deg`
  - `S21.4d topo_contour_accuracy_both_ranges` — `local_err=0.00m (<=10m), crater_err=0.02m (<=50m)`
  - `S21.5b range_toggle_and_reopen_local` — `after_toggle=crater, after_reopen=local`
  - `S21.5 scan_sweep_known_vs_last_known` — `lz_ship_live=True, lz_depot_live=False, z0_known=True, z1_known=False, z0=confirmed`
  - `S21.6 map_close_returns_to_room` — `map_vis_after=False, card_vis_closed=True`

### Screenshot
- `evidence/0.29.4/01_map_bright_contrast.png` — Map open over bright lit regolith with dark-underlay traces and 1 px outlined labels clearly readable, and clean top-left header (no objective card).

### Android APK & Emulator Verification
- Exported `game/build/shackleton-wave1.apk` (`--export-debug "PICO OpenXR arm64"`).
- Installed on `emulator-5554` (`Performing Streamed Install` -> `Success`).
- `adb -s emulator-5554 shell dumpsys package`: `versionCode=88`, `versionName=0.29.4`.
