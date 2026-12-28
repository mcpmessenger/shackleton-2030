# Shackleton 2030 — Tour Aim Fix + Sheen Rim Fix Report

## Item 1 — Visor Sheen Rim Fade (`0.16.1` / `versionCode 43`)
- **Commit:** `960d51a` (`"0.16.1: visor sheen rim fade"`)
- **Change (`game/scripts/visor_sheen.gd`):** Multiplied final shader alpha by `rim_fade = 1.0 - smoothstep(0.90, 1.0, r)` so the alpha smoothly fades to `0.0` at the quad rim. Tint, luma response, offsets, `render_priority = -10`, and quad size/position (`0.82 x 0.82 m` at `z = -0.35 m`) were unchanged.
- **Version Bump:** `game/export_presets.cfg` and `pipeline/manifest.json` updated to `0.16.1` / `43`.
- **Verification:** Bright cabin (`00_control_no_fps.png`, `02_cabin_main_monitor.png`, `03_wakeup_seated.png`) and surface (`07`–`14`) frames show zero pale milky quad-rim band at the screen edges.

## Item 2 — Capture Tour Camera Aims (Tooling Only, No Version Bump)
- **Verify Hook (`game/scripts/main.gd`):** Added `_apply_tour_aim()` (gated on `tour_aim` in `user://verify_input.json`; zero effect in normal play), compensating `cam.basis.inverse()` so `xr=stereo` captures aim accurately at explicit `look_at` / `yaw_deg`+`pitch_deg` targets without the emulator's downward head pitch, plus `tour_trigger_belt_hint` for `03_wakeup_seated`. Kept `TourDebugFpsLabel` gated behind `tour_fps` (default `false` in normal play).
- **Runner (`game/tools/capture_tour.ps1`):** Updated every shot with explicit `tour_aim` coordinates and added an `Aim` column to `manifest.md`.
- **Single Export & Install:** One `--export-debug "PICO OpenXR arm64"` export (`0.16.1` / `43`) and one `adb -s emulator-5554 install -r`.
- **Output Directory (uncommitted on disk):** `evidence/tour-20261227-192832/` (`manifest.md` + PNGs).

### Shot Results (`12` captured, `3` declared `UNREACHABLE`)
- `00_control_no_fps`: **CAPTURED** (`59.4 fps`, `0` errors) — Aimed at `FloatCabinConsole`; `FPS` label absent (`tour_fps=false`), proving the debug label is gated off in normal play. *(Note: port stowage locker clips the left edge of `FloatCabinConsole` from this angle.)*
- `01_menu`: **CAPTURED** (`60.0 fps`, `0` errors) — Menu panel centered, `FPS: 60` visible.
- `02_cabin_main_monitor`: **CAPTURED** (`49.8 fps`, `0` errors) — Aimed at `FloatCabinConsole`, `FPS: 57` visible. *(Note: port stowage locker clips the left edge of `FloatCabinConsole`.)*
- `03_wakeup_seated`: **CAPTURED** (`58.4 fps`, `0` errors) — Seated belted start; `FloatCabinConsole` and `"SEATBELT FASTENED — UNBUCKLE TO MOVE"` hint readable in frame, `FPS: 60` visible.
- `04_wakeup_unbuckled`: **UNREACHABLE** — Unbuckle requires ray-click on belt buckle or `COMMS` `UNBUCKLE` button; no dev key triggers unbuckle.
- `05_airlock_interior`: **CAPTURED** (`50.1 fps`, `0` errors) — Inside interior deck/airlock looking at hatch & station props (`FPS: 44`).
- `06_elevator_top`: **UNREACHABLE** — No `surface_script` teleport for Deck 2 exterior apron / top elevator without cycling inner/outer hatches.
- `07_elevator_bottom`: **CAPTURED** (`54.0 fps`, `0` errors) — Bottom elevator car centered (`FPS: 61`).
- `08_surface_prospect`: **CAPTURED** (`60.1 fps`, `0` errors) — Survey/deposit marker centered (`FPS: 60`).
- `09_rover_loaded`: **CAPTURED** (`57.3 fps`, `0` errors) — LTV Rover centered on surface (unloaded; loading requires extraction) (`FPS: 60`).
- `10_processor`: **UNREACHABLE** — No `surface_script` hook to teleport to Deck 2 or seed an active processor batch.
- `11_depot_board`: **CAPTURED** (`59.7 fps`, `0` errors) — HLS Cargo Starship depot centered (`FPS: 59`).
- `12_descent_midride`: **CAPTURED** (`55.3 fps`, `0` errors) — Powered descent mid-ride through real HLS cabin windows (`FPS: 59`).
- `13_surface_horizon`: **CAPTURED** (`58.5 fps`, `0` errors) — Level `0°` pitch across mid-frame horizon; Earth is off-axis to port at `(-40, +15+el, -dist)` (`FPS: 58`).
- `14_hls_establishing`: **CAPTURED** (`57.8 fps`, `0` errors) — HLS Starship centered from surface (`FPS: 61`).
