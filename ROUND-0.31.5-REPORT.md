# SHACKLETON 2030 — ROUND 0.31.5 / vc96 REPORT

**Base:** `0.31.4/vc95` (`314b636`)
**Version:** `0.31.5` / `versionCode 96`
**Test Scope:** presentation only — `GdUnit4` + `S21`. `S6` **DEFERRED** per the standing presentation rule.

## Diagnosis & Changes
1. **Item 1 — Yellow Ring Root Cause & Neutral Cool-White Lamps**
   - **Actual source of yellow ring:** **(b) visor / fullscreen overlay tint** — `VisorSheen` (`game/scripts/visor_sheen.gd`), attached to `_head_rig` at `surface_scene.gd:2080`, rendered an edge-weighted ring (`smoothstep(0.22, 0.92, r)`) tinted with `vec3 gold = vec3(1.0, 0.76, 0.28)` whenever scene luminance was bright. **Evidence:** in the earlier `01_map_inside_hud.png` capture with `headlights_on = false` (headlamp OFF), the yellow ring was still present around the frame edges over sunlit regolith; in dark shadow (`02_headlamp_cool_white.png`), it faded out.
   - **Fix (`game/scripts/visor_sheen.gd`):** neutralized the tint to `vec3(0.94, 0.97, 1.0)` and set `intensity = 0.0` so no yellow ring renders anywhere in the first-person view.
   - **Headlamp & Rover Headlights:** updated `HeadlightL` / `HeadlightR` `light_color` (`Color(1, 0.95, 0.86, 1)` -> `Color(0.94, 0.97, 1, 1)`) and `HeadlightLenses` `emission` in `game/ltv_rover/ltv_rover.tscn`, plus `_headlamp.light_color = Color(0.94, 0.97, 1.0)` in `game/scripts/surface_scene.gd` (switch behaviour unchanged).
2. **Item 2 — Suit Map Fits Inside HUD Frame**
   - `game/scripts/visorkit/visor_hud_panel.gd`: moved `map_panel.position` from `Vector2(40, 36)` to `Vector2(40, 192)`.
   - `game/scripts/suit_map_panel.gd`: resized `VisorMapPanel` `custom_minimum_size` from `Vector2(1520, 828)` to `Vector2(1520, 540)` (`_MapCanvas` `Vector2(1460, 390)`), leaving `24 px` margin above `StatusStrip`/`ChipRail` (`y = 756`), `40 px` side margins, and clear separation from `MissionCard`.
   - `game/scripts/visorkit/chip_rail.gd`: set `custom_minimum_size` in `set_chips()` so `ChipRail.get_global_rect()` reports its exact non-zero bounds (`582 x 108`).
3. **Item 3 — Monochrome NAV Destination Ring**
   - `game/scripts/surface_scene.gd`: added `_nav_beacon = _build_monochrome_ring()` (`NavDestRing`) using the same two-pass monochrome halo+core treatment as `ClickMoveRing`, positioned at `_nav_target + Vector3(0.0, 0.05, 0.0)` while `_nav_has_dest` is active and hidden on cancel/arrival/blocked. (Pale-blue terrain pads near the ship left untouched.)

## Disclosed Test Edits (`game/tests/scenarios/s21_sensor_map.py`)
- Updated `OUT_DIR` to `evidence/0.31.5`.
- In `S21.3`, aimed the click-move target `0.55 rad` off-axis onto open terrain (so shrinking `_MapCanvas` height did not place the `ROVER` marker under the click).
- Replaced `S21.4a map_panel_size_92x88` with `S21.4a map_fits_inside_hud` (verifying `StatusStrip` + `ChipRail` visible, non-zero rects, `>= 24 px` margins, zero overlap with `StatusStrip`, `ChipRail`, and `MissionCard`).
- Added `S21.7 headlamp_cool_white_and_no_yellow_ring` (sunlit surface with lamp ON -> `02_headlamp_cool_white.png`) and `S21.8 nav_dest_ring_monochrome_white` (set NAV destination -> `03_nav_dest_ring_white.png`).

## Verification Results
- **S21 (`python -u game/tests/scenarios/s21_sensor_map.py`):** **16/16 passed** (`Exit code: 0`)
  - `S21.4a map_fits_inside_hud`: `mrect=(40,192,1520,540)`, `srect=(40,756,907,112)`, `rrect=(996,756,582,108)`, `strip_vis=True`, `rail_vis=True`, `no_ov=(True,True,True)`, `margin_ok=True`
  - `S21.7 headlamp_cool_white_and_no_yellow_ring`: `headlights_on=True`
  - `S21.8 nav_dest_ring_monochrome_white`: `nav_ring_vis=True`
- **GdUnit4 (`.\addons\gdUnit4\runtest.cmd -a tests -c`):** **8/8 suites, 14/14 test cases passed**, `0 errors | 0 failures`, `Exit code: 0`.
- **S6:** **DEFERRED** (presentation only).
- **Evidence Frames:**
  - `evidence/0.31.5/01_map_inside_hud.png` — map open inset inside HUD with `StatusStrip` and all 6 chips visible, zero yellow ring.
  - `evidence/0.31.5/02_headlamp_cool_white.png` — sunlit surface with lamp ON, cool-white/grey pool, no warm edge ring.
  - `evidence/0.31.5/03_nav_dest_ring_white.png` — set NAV destination (`NAV · WAYPOINT · 9 M`) with `NavDestRing` reading monochrome white.
- **APK Export (`0.31.5 / vc96`):** `game/build/shackleton-wave1.apk` exported cleanly (`Exit code: 0`). (`adb devices` showed no attached emulator.)

## Git Remote
```
(updated below after final push)
```
