# Shackleton 2030 — Capture Tour Report (`0.17.0` Obstruction Pass)

- **Runner:** `game/tools/capture_tour.ps1`
- **Build:** `0.17.0` (`version/code=44`), commit `815d7b1`
- **Export & Install:** One `--export-debug "PICO OpenXR arm64"` export and one `adb -s emulator-5554 install -r`
- **Output Directory (uncommitted on disk):** `evidence/tour-20261227-202136/`
- **Manifest:** `evidence/tour-20261227-202136/manifest.md`

## Checklist
- **Control proves FPS label is gated:** `00_control_no_fps.png` runs with `tour_fps=false` (default in normal play) and shows no `FPS:` label; all captured non-control shots (`01`–`16`) display `FPS: <n>`.
- **Script errors:** `0` `SCRIPT ERROR`, `Parse Error`, or `Invalid access` lines across all 14 captured runs.
- **Shots (`14` captured, `3` declared `UNREACHABLE`):**
  - `00_control_no_fps`: **CAPTURED** (`58.0 fps`, `0` errors) — Aimed from forward window bay `[-1.25, 1.68, -2.75]` at `FloatCabinConsole`; `FPS` label absent. *(Note: port stowage locker at `(-3.3, y, -1.35)` still partially overlaps the left edge of `FloatCabinConsole` geometry.)*
  - `01_menu`: **CAPTURED** (`60.0 fps`, `0` errors) — Menu panel centered.
  - `02_cabin_main_monitor`: **CAPTURED** (`43.9 fps`, `0` errors) — Same aim as `00`, `FPS: 51` visible. *(Same physical locker overlap on left edge of `FloatCabinConsole`.)*
  - `03_wakeup_seated`: **CAPTURED** (`49.9 fps`, `0` errors) — Seated belted start with boot text + `"SEATBELT FASTENED — UNBUCKLE TO MOVE"` hint.
  - `04_wakeup_unbuckled`: **UNREACHABLE** — Unbuckle requires ray-click on belt buckle or `COMMS` `UNBUCKLE` button; no dev key triggers unbuckle.
  - `05_airlock_interior`: **CAPTURED** (`60.1 fps`, `0` errors) — Inside airlock cylinder (`pos=[0, 39.55, 3.35]`, `look_at=[0, 39.88, 4.38]`); `FPS: 54` visible. *(Note: outer bulkhead frame fills the close view from inside the 1.3 m airlock cylinder.)*
  - `06_elevator_top`: **UNREACHABLE** — No `surface_script` teleport for Deck 2 exterior apron / top elevator without cycling inner/outer hatches.
  - `07_elevator_bottom`: **CAPTURED** (`56.8 fps`, `0` errors) — Bottom elevator car centered.
  - `08_surface_prospect`: **CAPTURED** (`57.7 fps`, `0` errors) — Survey/deposit marker centered.
  - `09_rover_loaded`: **CAPTURED** (`59.0 fps`, `0` errors) — LTV Rover centered on surface (unloaded; loading requires extraction).
  - `10_processor`: **UNREACHABLE** — No `surface_script` hook to teleport to Deck 2 or seed an active processor batch.
  - `11_depot_board`: **CAPTURED** (`54.6 fps`, `0` errors) — HLS Cargo Starship depot centered.
  - `12_descent_midride`: **CAPTURED** (`58.9 fps`, `0` errors) — Powered descent mid-ride through real HLS cabin windows.
  - `13_surface_horizon`: **CAPTURED** (`60.4 fps`, `0` errors) — Shifted to `[34.0, 22.0]`, level `0°` pitch across mid-frame horizon; Earth is off-axis to port at `(-40, +15+el, -dist)`.
  - `14_hls_establishing`: **CAPTURED** (`58.7 fps`, `0` errors) — Shifted to `[4.0, 44.0]`, HLS Starship centered from surface.
  - `15_reactor_yard`: **CAPTURED** (`59.8 fps`, `0` errors) — Front-quarter view of `ReactorYard` at `(-82, y, -195)` (`FPS: 60` visible).
  - `16_viper_prospect`: **CAPTURED** (`59.6 fps`, `0` errors) — `ViperRover` at prospect site `(258, y, 22)` with headlights on (`FPS: 60` visible).
