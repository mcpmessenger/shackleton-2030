# Shackleton 2030 — Daily 2 Report (`0.6.2`, `versionCode=28`)

## Summary
Implemented `shackleton-daily2-prospecting-directive.md` on top of Daily 1 (`0.6.1`, `b332321`):
- **Part 1 — Deterministic Concentration Field:** Added `SurfaceScene.sample_ice_concentration(world_pos: Vector3) -> float` (`seed = 20300624`, `4` seeded hot spots over the permanent shadow region `x >= 220 m`, `0.0%` on the sunlit rim). Logs `[PROSPECT] FIELD seed=20300624 hotspots=4` at surface load.
- **Part 2 — Scanner, Rover Console & Survey Markers:** Added `toggle_scanner()` (XR Left `X` / Right `B`, HUD `SCAN`, dev `C`) and `drop_survey_marker()` (XR Left `Y` / Right `grip`, HUD `MARKER`, dev `B`). While active, the suit HUD displays live concentration %, trend (`RISING` / `FALLING` / `STEADY`), and marker count, and `LTVRover.set_display_texture()` updates `ConsoleDisplay` with the matching readout (`SubViewport` texture, zero edits to `game/ltv_rover/`).
- **Part 3 — Shadow Run Prospecting Tutorial:** On shadow entry (`[EVA] SHADOW_ENTER`), unit-voice callouts guide scanner activation (`prospect_scan_on`) and rich-ground marker placement (`prospect_rich` at `>= 60%`), while preserving `[EVA] SHADOW_ENTER`, `[EVA] ICE_SAMPLE`, and `[EVA] SHADOW_EXIT`. No digging/extraction/yield mechanics were added.

## Field Determinism (Two Separate Godot Sessions)
`SurfaceScene.sample_ice_concentration(world_pos)` returned identical values to 4 decimal places across two independent headless runs:
- Lit rim `(0.0, 0.0)`: `0.0000%` (Session 1) / `0.0000%` (Session 2) (`< 5%`)
- Lit rim `(150.0, 10.0)`: `0.0000%` / `0.0000%`
- Shadow boundary `(220.0, 12.0)`: `9.6990%` / `9.6990%`
- Mid-shadow `(245.0, 15.0)`: `57.2470%` / `57.2470%`
- Teaching hot spot / `ice_sample` `(268.0, 18.0)`: `92.7007%` / `92.7007%` (`> 60%`)
- Deep east hot spot `(305.0, -34.0)`: `95.9826%` / `95.9826%`

## Boundary → Sample Walk, Rover Match & Marker Evidence (`emulator-5554`)
- **Lit Rim & Rover Console:**
  - `[PROSPECT] SCANNER active=true conc=0.0`
  - `[EVA] PROBE tag=rover_lit_rim t=5.01 mode=2 pos=(-23.9,-3.4,-33.5) ... conc=0.0`
  - `[PROSPECT] ROVER_CONSOLE text="LTV ROVER · PROSPECTING | SCANNER: ACTIVE | ICE CONC: 0.0% (STEADY) | MARKERS: 0   SPD: 2.4 M/S"` (exact `0.0%` match with HUD).
- **Boundary → Sample Excerpt:**
  - `[PROSPECT] SCAN conc=7.8 trend=RISING pos=(218.2,14.0)`
  - `[EVA] SHADOW_ENTER pos=(220.0,-50.2,14.0)`
  - `[PROSPECT] SCAN conc=76.9 trend=RISING pos=(254.4,14.0)`
  - `[PROSPECT] SCAN conc=81.2 trend=RISING pos=(256.8,14.0)`
  - `[PROSPECT] SCAN conc=84.8 trend=RISING pos=(259.2,14.0)`
  - `[PROSPECT] SCAN conc=87.7 trend=RISING pos=(261.6,14.0)`
  - `[PROSPECT] SCAN conc=89.9 trend=RISING pos=(264.0,14.0)`
  - `[PROSPECT] SCAN conc=91.1 trend=STEADY pos=(266.5,14.0)`
- **Marker & Sample:**
  - `[EVA] CALLOUT key=prospect_rich text="Rich concentration detected. Drop a survey marker and seal the ice sample."`
  - `[PROSPECT] MARKER conc=91.5 pos=(267.6,14.0) count=1`
  - `[EVA] ICE_SAMPLE id=ice_sample`
- **Return Walk:**
  - `[PROSPECT] SCAN conc=90.8 trend=STEADY pos=(265.7,14.0)` → `[PROSPECT] SCAN conc=89.3 trend=FALLING pos=(263.3,14.0)` → `conc=75.8` at `(253.8, 14.0)`.

## Triangle Budget & FPS (`emulator-5554`, stereo OpenXR)
- **New Triangles:** `36` tris per survey marker (`24`-tri 6-sided stake + `12`-tri flag box; `1` marker placed = `36` tris, well under `<= 5,000` budget). Crew (`24,626`) and LTV Rover (`23,502`) untouched.
- **Surface Steady-State FPS:** `58.0–60.4 FPS` (`0` `ERROR:` lines, well above `42.5 FPS` floor and matching Daily 1's `~58.5 FPS`).

## Fences
Zero edits inside `game/orion_capsule/`, `game/mission_control/`, `game/crew/`, or `game/ltv_rover/`.
