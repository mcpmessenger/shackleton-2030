# Shackleton 2030 — Autoland Fix Report (`0.4.1`)

- **Base commit:** `9062d3a` (`0.4.0`, `version/code=21`)
- **Build:** `0.4.1` (`version/code=22`, package `com.shackleton2030.game`, preset `PICO OpenXR arm64`)
- **Directive:** `shackleton-autoland-fix-directive.md` (Will's Dec 24, 2026 playtest ruling)
- **Target device:** `emulator-5554` (OpenXR stereo mode)

---

## What Flies the Ship Now

In `game/scripts/descent_scene.gd`:
- **`AUTOLAND_ENABLED := true`** enables `_autopilot_hover` by default from spawn (`PROFILE_START`) through the `~100 m` Raptor-to-methox-ring handover (`HANDOVER`) all the way to `CONTACT`.
- **1,000 m → ~100 m (`Phase.RAIL`):** Scripted Raptor descent profile (`14.0 s`), receding Orion visual, Raptor cutoff → `0.50 s` quiet (`Phase.HANDOVER_QUIET`) → methox ring ignition (`"Ring has the ship."`).
- **~100 m → Touchdown (`Phase.MANUAL` running autoland flare):**
  - Target vertical speed schedule: `-4.2 m/s` (`> 35 m`), `-2.6 m/s` (`> 12 m`), `-1.1 m/s` (`≤ 12 m`), driving `throttle = clampf(RING_HOVER_THROTTLE + (target_vs - ship_vel.y) * 0.25, 0.15, 0.96)`.
  - Lateral centering controller nulls horizontal offset and velocity (`-ship_pos.xz * 0.04 - ship_vel.xz * 0.25`) so touchdown lands at center LZ (`dist = 0.0 m`, `tilt = 0.00°`).
  - All `50 / 20 / 10 / 5 m` computer callouts, `< 30 m` flat ballistic regolith dust sheet, leg compression (`0.45 m`), post-landing silence + cooling-hull creaks, `"Shackleton, the ship is down."`, and `"AIRLOCK READY · WAVE 3B FRONT DOOR"` fire identically to `0.4.0`.
- **Player controls (`MANUAL_FLIGHT_ENABLED := false`):**
  - `WASD` / `E` / `Q` / `Space` and gamepad left stick / `LT` / `RT` / `A` are gated off (dormant, not deleted) so the player rides without triggering a crash loop.
  - Free look remains live throughout (`RMB` / `MMB` drag, gamepad Right Stick, OpenXR head pose).
  - `R` (and gamepad `Start` / HUD button `reset_ride`) restarts the ride from **1,000 m** (`_reset_to_rail_start()`).
  - `M` returns to Mission Select; button `7 · POWERED DESCENT` entry unchanged.
  - Crash state (`Phase.CRASHED`, `_evaluate_contact()`) remains in code, dormant and unreachable in normal play.

---

## Verification Evidence (`emulator-5554`, `0.4.1`, `versionCode=22`)

> **Disclosure:** Verification launched directly into `descent` via `user://verify_input.json` (`{"start_mode": "descent", "force_offline": true}`) with **no** scripted throttle/autopilot overrides — proving the shipped default behavior lands itself. `verify_input.json` was removed afterward and the emulator relaunched cleanly to Mission Select.

### Logcat Excerpt (`evidence/autoland/autoland_logcat.txt`)
```text
[DESCENT] Loaded 1:1 Site04 DEM 97x97 tile=16000m LZ_elev=1714.5m (range -2853..1777m)
[DATELOCK] date=2030-06-24T12:00Z sun_az=49.9 sun_el=0.60 earth_az=160.1 earth_el=5.25 earth_visible=true
[DESCENT] CALLOUT key=profile_start text="Raptors at descent thrust. Shackleton rim ahead. Orion departing overhead."
[DESCENT] PROFILE_START alt=1000
[DESCENT] CALLOUT key=raptor_cut text="Raptor cutoff."
[DESCENT] HANDOVER alt=97.2
[DESCENT] CALLOUT key=handover text="Ring has the ship."
[DESCENT] CALLOUT key=alt_50 text="Fifty meters. Rate nominal."
[DESCENT] DUST alt=30.0
[DESCENT] CALLOUT key=alt_20 text="Twenty meters. Regolith sheet."
[DESCENT] CALLOUT key=alt_10 text="Ten meters."
[DESCENT] CALLOUT key=alt_5 text="Five meters. Stand by for contact."
[DESCENT] CALLOUT key=contact text="Shackleton, the ship is down."
[DESCENT] CONTACT vspeed=1.10 tilt=0.00 dist=0.0
```

- **Contact numbers:** `vspeed = 1.10 m/s` (`≤ 2.0 m/s`), `tilt = 0.00°` (`≤ 8.0°`), `dist = 0.0 m` (`≤ 120.0 m`).
- **Errors (`ERROR:` / `SCRIPT ERROR`):** `0`.
- **FPS (`[W2] beat=descent`, `t ≥ 6.0 s`, `xr=stereo`):** **`n=47`, mean `59.10 FPS`, min `50.5 FPS`, max `60.1 FPS`** (bar: `≥ 42.5 FPS`, `0.4.0` baseline: `58.83 FPS`).
- **Captures (`evidence/autoland/`):**
  - `autoland_handover.png` — `97.2 M`, `-5.8 M/S`, `PHASE AUTOLAND`, `RING AUTOLAND`, `"Ring has the ship."`, `"R · RESTART 1,000 M"`.
  - `autoland_landed.png` — `0.0 M`, `+0.0 M/S`, `PHASE DOWN`, `ON SURFACE`, `"Shackleton, the ship is down."`, `"AIRLOCK READY · WAVE 3B FRONT DOOR"`, Earth low and upside-down above the lit rim and black crater.

---

## Fences

- Zero edits inside `game/orion_capsule/`, `game/mission_control/`, `game/crew/` (or `game/ltv_rover/`).
- No terrain re-bake; 2030-06-24T12:00Z date lock untouched.
- Local commit on top of `9062d3a` (no git remote push).
