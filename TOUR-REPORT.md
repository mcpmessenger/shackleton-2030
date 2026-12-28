# Shackleton 2030 — Capture Tour Report (`0.17.1` Player-Anchored Pass)

- **Runner:** `game/tools/capture_tour.ps1`
- **Build:** `0.17.1` (`version/code=45`), commit `a15f65a`
- **Export & Install:** One `--export-debug "PICO OpenXR arm64"` export and one `adb -s emulator-5554 install -r`
- **Output Directory (uncommitted on disk):** `evidence/tour-20261227-204046/`
- **Manifest:** `evidence/tour-20261227-204046/manifest.md`

## Checklist
- **Control proves FPS label is gated:** `00_control_no_fps.png` runs with `tour_fps=false` (default in normal play) and shows no `FPS:` label; all captured non-control shots (`01`–`16`) display `FPS: <n>`.
- **Script errors:** `0` `SCRIPT ERROR`, `Parse Error`, or `Invalid access` lines across all 14 captured runs.
- **Shots (`14` captured, `3` declared `UNREACHABLE`):**
  - `00_control_no_fps`: **CAPTURED** (`59.4 fps`, `0` errors) — Player console stand-point `[-2.15, 1.68, -0.75]` aimed at `[-3.25, 1.68, -1.35]`; full `FloatCabinConsole` unobstructed, no `FPS` label.
  - `01_menu`: **CAPTURED** (`59.9 fps`, `0` errors) — Menu panel centered, `FPS` label visible.
  - `02_cabin_main_monitor`: **CAPTURED** (`59.1 fps`, `0` errors) — Player console stand-point `[-2.15, 1.68, -0.75]` aimed at `[-3.25, 1.68, -1.35]`; full `FloatCabinConsole` unobstructed, `FPS: 61` visible.
  - `03_wakeup_seated`: **CAPTURED** (`53.7 fps`, `0` errors) — Seated belted start with boot text + `"SEATBELT FASTENED — UNBUCKLE TO MOVE"` hint.
  - `04_wakeup_unbuckled`: **UNREACHABLE** — Unbuckle requires ray-click on belt buckle or `COMMS` `UNBUCKLE` button; no dev key triggers unbuckle.
  - `05_airlock_interior`: **CAPTURED** (`60.2 fps`, `0` errors) — Inside Deck 2 airlock (`[0.0, 36.65, 3.05]`) aimed at `[0.0, 36.65, 4.45]`; `"AIRLOCK"` sign legible above `"ELEVATOR DECK"` outer hatch, `FPS: 59` visible.
  - `06_elevator_top`: **UNREACHABLE** — No `surface_script` teleport for Deck 2 exterior apron / top elevator without cycling inner/outer hatches.
  - `07_elevator_bottom`: **CAPTURED** (`55.8 fps`, `0` errors) — Bottom elevator car centered.
  - `08_surface_prospect`: **CAPTURED** (`60.0 fps`, `0` errors) — Survey/deposit marker centered.
  - `09_rover_loaded`: **CAPTURED** (`56.7 fps`, `0` errors) — LTV Rover centered on surface (unloaded; loading requires extraction).
  - `10_processor`: **UNREACHABLE** — No `surface_script` hook to teleport to Deck 2 or seed an active processor batch.
  - `11_depot_board`: **CAPTURED** (`59.7 fps`, `0` errors) — HLS Cargo Starship depot centered.
  - `12_descent_midride`: **CAPTURED** (`55.8 fps`, `0` errors) — Powered descent mid-ride through real HLS cabin windows.
  - `13_surface_horizon`: **CAPTURED** (`59.7 fps`, `0` errors) — Level `0°` pitch across mid-frame horizon; Earth is off-axis to port at `(-40, +15+el, -dist)`.
  - `14_hls_establishing`: **CAPTURED** (`59.8 fps`, `0` errors) — HLS Starship centered from surface.
  - `15_reactor_yard`: **CAPTURED** (`59.2 fps`, `0` errors) — `~7 m` from `+X` reactor fence (`[-65, y+1.68, -192.5]`), `ReactorYard` and `"0.0 KW"` junction box visible, `FPS: 59` visible.
  - `16_viper_prospect`: **CAPTURED** (`59.8 fps`, `0` errors) — `ViperRover` on sunlit ground at `(198.0, y, 18.0)`; body, blue solar panels, wheels, mast, and headlights ON clearly identifiable, `FPS: 60` visible.
