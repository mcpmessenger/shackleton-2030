# SHACKLETON 2030 — ROUND 0.31.5 / vc96 REPORT

**Base:** `0.31.4/vc95` (`314b636`)
**Version:** `0.31.5` / `versionCode 96`
**Test Scope:** presentation only — `GdUnit4` + `S21`. `S6` **DEFERRED** per the standing presentation rule.

## Changes
1. **Item 1 — Neutral Cool-White Headlamp & Rover Headlights**
   - `game/ltv_rover/ltv_rover.tscn`: changed `HeadlightL` and `HeadlightR` `SpotLight3D` `light_color` from warm yellow `Color(1, 0.95, 0.86, 1)` to neutral cool white `Color(0.94, 0.97, 1, 1)`, and `HeadlightLenses` material `emission` from `Color(1, 0.95, 0.85, 1)` to `Color(0.94, 0.97, 1, 1)`.
   - `game/scripts/surface_scene.gd`: set `_headlamp.light_color = Color(0.94, 0.97, 1.0)` (on/off switch behaviour unchanged).
2. **Item 2 — Suit Map Fits Inside HUD Frame**
   - `game/scripts/visorkit/visor_hud_panel.gd`: moved `map_panel.position` from `Vector2(40, 36)` to `Vector2(40, 192)`.
   - `game/scripts/suit_map_panel.gd`: resized `VisorMapPanel` `custom_minimum_size` from `Vector2(1520, 828)` to `Vector2(1520, 540)` (bottom at `732`, `24 px` clear margin above `StatusStrip` and `ChipRail` at `y = 756`; `40 px` left/right margin; clear of `MissionCard` at `y = 36`), and `_MapCanvas.custom_minimum_size` from `Vector2(1460, 650)` to `Vector2(1460, 390)` (compact mode unchanged).
   - `game/scripts/visorkit/chip_rail.gd`: set `custom_minimum_size` on `VisorChipRail` in `set_chips()` so `ChipRail.get_global_rect()` reports its exact non-zero bounds (`582 x 108`).

## Disclosed Test Edits (`game/tests/scenarios/s21_sensor_map.py`)
- Updated `OUT_DIR` to `evidence/0.31.5`.
- In `S21.3`, aimed the click-move target `0.55 rad` off-axis onto open terrain (because shrinking `_MapCanvas` height scaled `px_per_m` down so the straight-ahead `ROVER` marker fell within the straight-ahead click radius).
- Replaced `S21.4a map_panel_size_92x88` with `S21.4a map_fits_inside_hud`: asserts `StatusStrip` and `ChipRail` are visible with non-zero rects, `SuitMapPanel` has `>= 24 px` margin on all sides and zero intersection with `StatusStrip`, `ChipRail`, and `MissionCard`, and saves `evidence/0.31.5/01_map_inside_hud.png`.
- Added `S21.7 headlamp_cool_white_pool`: moves to shadowed terrain `(220, 18)` with headlamp ON and saves `evidence/0.31.5/02_headlamp_cool_white.png`.

## Verification Results
- **S21 (`python -u game/tests/scenarios/s21_sensor_map.py`):** **15/15 passed** (`Exit code: 0`)
  - `S21.0` launch_game
  - `S21.1` scan_activates_ghost_and_reticle_pill (`timer=5.90s`, `pill='VIPER ROVER — 70 M'`)
  - `S21.2` sensor_outlines_expire (`timer_after_6s=0.000s`)
  - `S21.3` map_translucent_and_click_move_through (`vis=True`, `alpha=0.55`, `moved=5.36m`, `still_open=True`)
  - `S21.3b` underlay_style_and_card_hidden (`card_vis_open=False`, `underlay_active=True`)
  - `S21.4` map_markers_match_live_nodes (`err_rover=0.00m`, `err_hopper=0.00m`)
  - `S21.4a` map_fits_inside_hud (`mrect=(40,192,1520,540)`, `srect=(40,756,907,112)`, `rrect=(996,756,582,108)`, `strip_vis=True`, `rail_vis=True`, `no_ov=(True,True,True)`, `margin_ok=True`)
  - `S21.4b` local_default_labels_and_zone_radius (`range=local`, `ship_rover_clear=True`, `any_overlap=False`, `max_zone_r_err=0.000m`)
  - `S21.4e` distances_and_depot_selection (`ship_err=0.00m`, `rover_err=0.00m`, `sel_key=depot_pos`)
  - `S21.4c` heading_up_rotation_90deg (`d_ship=89.03deg`, `d_north=89.03deg`)
  - `S21.4d` topo_contour_accuracy_both_ranges (`local_err=0.00m`, `crater_err=0.02m`)
  - `S21.5b` range_toggle_and_reopen_local (`after_toggle=crater`, `after_reopen=local`)
  - `S21.5` scan_sweep_known_vs_last_known (`lz_ship_live=True`, `lz_depot_live=False`, `z0_known=True`, `z1_known=False`)
  - `S21.6` map_close_returns_to_room (`map_vis_after=False`, `card_vis_closed=True`)
  - `S21.7` headlamp_cool_white_pool (`headlights_on=True`)
- **GdUnit4 (`.\addons\gdUnit4\runtest.cmd -a tests -c`):** **8/8 suites, 14/14 test cases passed**, `0 errors | 0 failures`, `Exit code: 0`.
- **S6:** **DEFERRED** (presentation only).
- **Evidence Frames:**
  - `evidence/0.31.5/01_map_inside_hud.png` — map open inset inside HUD with `StatusStrip` and all 6 chips (`SCAN`, `HOP`, `JET`, `RADIO`, `MAP`, `MENU`) visible and unobstructed.
  - `evidence/0.31.5/02_headlamp_cool_white.png` — headlamp pool on shadowed terrain reading neutral cool white/grey.
- **APK Export (`0.31.5 / vc96`):** `game/build/shackleton-wave1.apk` exported cleanly (`Exit code: 0`). Note: `adb devices` showed no attached emulator at export time.

## Git Remote
```
3eb1822817a47895429efd7b2eee56d4ac309eec	refs/heads/main
```
(Updated with this report in the follow-up commit.)
