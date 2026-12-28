# Shackleton 2030 — Capture Tour Report

- **Runner:** `game/tools/capture_tour.ps1`
- **Build:** `0.16.0` (`version/code=42`), base commit `2a839a3` (no version bump in this step)
- **Export & Install:** One `--export-debug "PICO OpenXR arm64"` export and one `adb -s emulator-5554 install -r`
- **Output Directory (uncommitted on disk):** `evidence/tour-20261227-185600/`
- **Manifest:** `evidence/tour-20261227-185600/manifest.md`

## Checklist
- **Control proves FPS label is gated:** `00_control_no_fps.png` runs with `tour_fps=false` (normal play default) and shows no `FPS:` label; `01_menu.png` runs with `tour_fps=true` and displays `FPS: 59`.
- **FPS label in non-control shots:** `TourDebugFpsLabel` (`Label3D` attached to active camera in `game/scripts/main.gd`) is enabled by `tour_fps=true` across all 11 captured non-control shots.
- **Script errors:** `0` `SCRIPT ERROR`, `Parse Error`, or `Invalid access` lines across all 12 captured runs (`errs=0` in `manifest.md`).
- **Shots captured or declared (`12` captured, `3` declared `UNREACHABLE`):**
  - Captured (`12`): `00_control_no_fps` (`47.6 fps`), `01_menu` (`59.4 fps`), `02_cabin_main_monitor` (`38.9 fps`), `03_wakeup_seated` (`40.5 fps`), `05_airlock_interior` (`57.7 fps`), `07_elevator_bottom` (`56.8 fps`), `08_surface_prospect` (`49.3 fps`), `09_rover_loaded` (`53.1 fps`), `11_depot_board` (`54.8 fps`), `12_descent_midride` (`52.8 fps`), `13_surface_horizon` (`57.8 fps`), `14_hls_establishing` (`60.1 fps`).
  - Declared `UNREACHABLE` (`3`):
    - `04_wakeup_unbuckled`: Unbuckle requires ray-click on belt buckle or COMMS UNBUCKLE button; no dev key triggers unbuckle.
    - `06_elevator_top`: No `surface_script` teleport for Deck 2 exterior apron / top elevator without cycling inner/outer hatches.
    - `10_processor`: No `surface_script` hook to teleport to Deck 2 or seed an active processor batch.
