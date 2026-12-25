# Shackleton 2030 — Elevator Trap & Surface Respawn Fix Report (`0.5.1`)

- **Wave 3B base commit (`0.5.0`):** `e2f6b7b` (`version/code=23`, `WAVE3B-REPORT.md` already committed)
- **Fix build (`0.5.1`):** `version/code=24`, package `com.shackleton2030.game`, preset `PICO OpenXR arm64`
- **Directive:** `shackleton-elevator-respawn-fix-directive.md` (Will's Dec 24, 2026 playtest findings)
- **Target device:** `emulator-5554` (OpenXR stereo mode)

---

## Root Cause Analysis

1. **Elevator Trap (`Mode.ELEVATOR` + continuous cross-bars):**
   - In `0.5.0`, `_tick_elevator()` stopped `elev_dir = 0` at `ELEVATOR_BOTTOM_Y` (`0.35 m`) and `ELEVATOR_TOP_Y` (`35.0 m`), **but left `mode = Mode.ELEVATOR` active** and continued calling `_sync_player_on_elevator()` every frame (`player_pos = Vector3(-0.35, elev_y, 5.4)`). Because `_tick_walking()` did not run while in `Mode.ELEVATOR`, `WASD` / Left Stick did nothing at `0.4 m` unless the player clicked `STEP OFF` or pressed `F`.
   - Visually, `_build_elevator()` placed full-width `2.28 m` horizontal handrail bars across both `pz = -0.82` and `pz = +0.82` at `y = 1.02 m`, plus `_elev_panel` at `(-0.62, 1.18, 0.72)`, physically barring the exit path.
2. **Orbit / Exterior Respawn (`KEY_R`):**
   - Pressing `R` in `0.5.0` set `mode = Mode.ELEVATOR`, `elev_y = 35.0`, `player_pos = (-0.38, 35.0, 5.4)` — floating **35 m above the surface outside the hull** with no airlock deck enclosure, looking out at Earth.

---

## Changes Made (`game/scripts/surface_scene.gd`)

- **Fix 1 — Open Rail Gaps, Airlock Deck & Auto-Disengage:**
  - Replaced the front/back full-width bars on `HlsElevatorPlatform` with side handrails (`X = ±1.12 m`) and short `0.42 m` corner return stubs, leaving a **1.4 m central walk-through gap** on both `-Z` (airlock side) and `+Z` (surface side). Moved `ElevatorControlPanel` to the port rail (`(-0.98, 1.18, 0.15)`, `rot_y = 68°`).
  - Added an enclosed `HlsAirlockDeck` (`2.8 m × 1.8 m` floor at `y = 35.0 m`, `z = 2.75..4.55 m` with aft bulkhead, airlock hatch, side walls, and overhead brow) opening directly onto the elevator at `z = 5.4 m`.
  - `_tick_elevator()` now **immediately disengages platform carry** (`mode = Mode.WALKING`) on arrival at either `ELEVATOR_BOTTOM_Y` or `ELEVATOR_TOP_Y`, allowing the player to walk seamlessly off onto the surface or into the airlock with `WASD` / Left Stick.
  - Walk-on boarding works at both ends (`[EVA] ELEVATOR_BOARD end=top|bottom`, `[EVA] ELEVATOR_EXIT end=top|bottom`).
- **Fix 2 — Unified Airlock Respawn (`respawn_at_airlock`):**

| Trigger Path | Before (`0.5.0`) | After (`0.5.1`) |
|---|---|---|
| Initial spawn (`build`) | Floating at elevator `(-0.38, 35.0, 5.4)` | `respawn_at_airlock("spawn")` → `(0.00, 35.00, 3.85)` inside airlock |
| Keyboard `R` (`KEY_R`) | Floating at elevator `(-0.38, 35.0, 5.4)` outside hull | `respawn_at_airlock("key_r")` → `(0.00, 35.00, 3.85)` airlock, O₂/Power `100%` |
| Gamepad `Start` (`JOY_BUTTON_START`) | No surface handler | `respawn_at_airlock("gamepad_start")` → `(0.00, 35.00, 3.85)` |
| HUD `R · AIRLOCK` / `R · AIRLOCK RESPAWN` | Not present | `respawn_at_airlock("hud")` → `(0.00, 35.00, 3.85)` |
| Fall / out-of-bounds (`player_pos.y < ground_y - 4.0` or `dist > 370 m`) | Clamped perimeter only; no fall recovery | `respawn_at_airlock("fall_recovery" / "out_of_bounds")` → `(0.00, 35.00, 3.85)` |

---

## Continuous-Traversal Evidence (`emulator-5554`, `0.5.1`, `versionCode=24`)

> **Disclosure:** Automated verification used `user://verify_input.json` with continuous `walk` inputs (`[0, -1]` / `[0, 1]`) and **zero** `teleport_walk` calls (`elev_speed_mult = 4.0` for test speed while logging scaled `49.5 s` ride durations). `verify_input.json` was removed afterward and the emulator relaunched cleanly at Mission Select.

### Logcat Excerpt (`evidence/elevator_fix/elev_fix_logcat.txt`)
```text
[EVA] RESPAWN anchor=airlock reason=spawn pos=(0.00,35.00,3.85)
[EVA] ELEVATOR_BOARD end=top pos=(-0.00,35.00,4.45)
[EVA] ELEVATOR_DOWN dur=49.5s
[EVA] ELEVATOR_EXIT end=bottom pos=(-0.00,0.30,6.36)
[EVA] SURFACE_START pos=(-0.0,0.3,6.4)
[EVA] PROBE tag=on_surface_clear t=19.61 mode=1 pos=(-0.0,0.5,9.7) elev_y=0.3 o2=100.0
[EVA] ELEVATOR_BOARD end=bottom pos=(-0.00,0.35,6.34)
[EVA] ELEVATOR_UP dur=49.5s
[EVA] ELEVATOR_EXIT end=top pos=(0.00,35.00,4.44)
[EVA] PROBE tag=inside_airlock t=39.21 mode=1 pos=(0.0,35.0,3.0) elev_y=35.0 o2=100.0
[EVA] PROBE tag=mid_eva_before_r t=59.51 mode=1 pos=(-0.0,0.5,10.8) elev_y=0.3 o2=100.0
[EVA] RESPAWN anchor=airlock reason=key_r pos=(0.00,35.00,3.85)
[EVA] RESPAWN anchor=airlock reason=fall_recovery pos=(0.00,35.00,3.85)
```

- **Errors (`ERROR:` / `SCRIPT ERROR`):** `0`.
- **FPS (`[W2] beat=surface`, `t ≥ 6.0 s`, `xr=stereo`):** **`n=58`, mean `59.27 FPS`, min `51.9 FPS`, max `60.1 FPS`**.
- **Captures (`evidence/elevator_fix/`):**
  - `elev_walked_off_bottom.png` — walked continuously off bottom platform onto surface (`z = 9.7 m`, `ELEV/ALT 0.5 M`).
  - `elev_walked_into_airlock.png` — walked continuously off top platform into airlock (`z = 3.0 m`, `SUIT OPS · AIRLOCK`, `35.0 M`).
  - `respawn_airlock.png` — `R` rescue from mid-EVA (`z = 10.8 m`) back to airlock deck (`35.0 M`, `O2 100%`, open `1.4 m` elevator rail gap visible ahead).

---

## Fences & Commits

- Zero edits to descent/autoland, date lock, DEM, or any package (`game/orion_capsule/`, `game/mission_control/`, `game/crew/`, `game/ltv_rover/`).
- **`0.5.0` commit:** `e2f6b7b`
- **`0.5.1` commit:** local commit on top of `e2f6b7b` (no git remote push; hash reported in completion summary).
