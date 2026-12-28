# Shackleton 2030 — 0.19.0 Report: Airlock Blister + Spatial Map

**Version:** `0.19.0` (`versionCode 53`)  
**Base Commit:** `f51a179`  
**Date:** Dec 28, 2026  

---

## Proof Frames

1. **Exterior Airlock Blister:** `evidence/round-0.19.0/emu_01_airlock_blister.png` (emulator `xr=stereo`, looking at `LandedHLS_Main` `+Z` at Deck 2 height) and `evidence/round-0.19.0/01_airlock_blister_exterior.png` (desktop close-up).
2. **Spatial Side-Section Map:** `evidence/round-0.19.0/02_spatial_map_screen.png` (`FloatCabinConsole` `MAP` page showing `SIDE SECTION · R=4.5M`, `"Float cabin"`, `"Deck 1 berths"`, `"Deck 2 airlock"`, deck shaft, airlock + blister crossing the `r = 4.5 m` hull line, elevator shaft down to `SURFACE`, `"● YOU ARE HERE"`, and `"◆ OBJECTIVE"`).

---

## Item 1 — Airlock Blister (`game/scripts/spacecraft_models.gd`)

- Added `_build_airlock_blister()` on `build_hls_starship(legs_deployed=true, ...)` enclosing the Deck 2 airlock cylinder (`AIRLOCK_CYL_RADIUS = 1.30`, `AIRLOCK_CYL_CENTER_Z = 3.585`, projecting to `z = 4.885 m`, `+0.385 m` past the `r = 4.50 m` hull) at Deck 2 height (`y = 33.15..35.70` in `HLS_Starship` local space, `y = 32.05..36.75` including faired top/bottom shoulders).
- Styled using the existing hull palette (`m_white`, `m_seam`, `m_metal`, `m_dark`, `m_accent`) with an open metal-collared doorway framing the real interactive `AirlockOuterHatch` (`z = 4.52`).
- **Triangle count:** `AirlockBlister tris=132` (budget `≤ 600 tris`).

## Item 2 — Spatial Map (`game/scripts/console_kit.gd`, `ship_computer_ui.gd`, `beat_panel.gd`)

- Added the scaled HLS side-section diagram (`SIDE SECTION · R=4.5M`) to `ConsoleKit` (`"MAP"` page) and `ShipComputerUI` / `BeatPanel`:
  - Hull section outline at `r = 4.5 m` (`y = 0..40.5 m` cylinder + `40.5..52.1 m` nosecone).
  - `"Float cabin"`, `"Deck 1 berths"`, `"Deck 2 airlock"`, deck shaft (`z = 1.50 m`), airlock cylinder + blister crossing the `r = 4.5 m` hull line (`z = 3.585..5.04 m`), and exterior elevator shaft down to `SURFACE` (`y = 0 m`).
  - Live `"● YOU ARE HERE"` (`player_zone`) and `"◆ OBJECTIVE"` (`objective_zone`) markers fed from `main.gd` (`_build_cabin_console_state`) and `surface_scene.gd` (`_build_console_state`).
  - Preserved the existing text stack and `DESCEND` (`elev_down` / `descent`) action.

## Item 3 — Space Names (`descent_scene.gd`, `objective_system.gd`, `surface_scene.gd`, `console_kit.gd`, `ship_computer_ui.gd`)

- Standardized ambiguous `"CABIN DECK"` / `"AIRLOCK DECK"` / `"DECK 1 — CABIN"` / `"DECK 2 — AIRLOCK"` labels, placards, prompts, and callouts to **Float cabin** / **Deck 1 berths** / **Deck 2 airlock**.

---

## Verification & Regression

- **Click-path regression (`verify_0190.gd`):**
  - Cabin unbuckle (`[START] UNBUCKLED`) → cabin floor hatch click (`[CABIN_FLOOR_HATCH_OPENED seating_for_descent]`, `[DESCENT] SEATED_BEFORE_DESCENT via=hatch seated=true eye_h=1.248`) → `descent` (`[DESCENT] SEATED_HELD phase=RAIL`) → Deck 1 berths → `deck1_floor` hatch (`[HATCH] STARTED hatch=deck1_floor from=cabin_deck to=airlock_deck` → `[HATCH] COMPLETED hatch=deck1_floor to=airlock_deck`, `[DECK] TRANSIT from=cabin to=airlock pos=(0.00,35.00,2.25)`) → `elev_down` (`[EVA] CALLOUT key=elev_down`). `0` `SCRIPT ERROR` lines.
- **Emulator FPS & Install (`emulator-5554`, `0.19.0` / `versionCode 53`):**
  - Installed `game/build/shackleton-wave1.apk` via `D:\Android\Sdk\platform-tools\adb.exe` (`Success`).
  - Steady-state emulator FPS (`xr=stereo`): `56.4–58.6 fps` (surface exterior), `51.0–55.9 fps` (cabin), `0` `SCRIPT ERROR` lines.
