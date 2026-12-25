# Shackleton 2030 — Wave 3A Report: Powered Descent & Landing (`0.4.0`)

- **Base commit:** `2faab99` (`0.3.2`, `version/code=20`)
- **Build:** `0.4.0` (`version/code=21`, package `com.shackleton2030.game`, preset `PICO OpenXR arm64`)
- **Directive:** `shackleton-wave3a-descent-directive.md` (design source: `SURFACE-ACT.md §1`, propulsion: `FACTS.md`)
- **Target device:** `emulator-5554` (OpenXR stereo mode)

---

## Part 0 — Mission Date Lock

Computed via `game/tools/compute_date_lock.py` (analytical Meeus Ch. 25 Sun, Ch. 47 Moon, Ch. 53 optical libration) and verified directly against the **existing baked** `game/data/shackleton_dem.bin` (Site04 LOLA 5 m/px, 97×97 grid, 16×16 km, **not re-baked**).

| Parameter | Locked Value |
|---|---|
| Mission date / time | `2030-06-24T12:00Z` |
| Site04 Landing Zone (DEM grid) | `(r=40, c=38)` (`lat=-89.7935° S`, `lon=-154.80° E`) |
| LZ elevation / local slope | `+1,714.5 m` / `4.46°` (ridge edge, crater floor to East) |
| Sun azimuth / elevation | `49.9°` / `+0.60°` (strictly polar grazing ≤ 1.5°) |
| Sun DEM horizon / clearance | `-7.75°` / `+8.35°` |
| Earth azimuth / elevation | `160.1°` / `+5.25°` (`earth_visible=true`) |
| Earth DEM horizon / clearance | `-5.79°` / `+11.04°` |
| Sub-Earth / Sub-Sun (selenographic) | `(-5.44°, +5.26°)` / `(-0.46°, -104.92°)` |
| Sun-Earth angular separation | `110°` (~`67%` gibbous illumination; cross-check `D=63%`) |
| Earth orientation | South-pole-up / **upside-down** (`rotation.z = 180°`) |
| Earth texture | Standing NOAA-20 VIIRS pull (`res://textures/earth_viirs_recent.jpg`) |

Exact runtime log:
```text
[DATELOCK] date=2030-06-24T12:00Z sun_az=49.9 sun_el=0.60 earth_az=160.1 earth_el=5.25 earth_visible=true
```

---

## Parts 1–5 — Implementation Summary

- **Entry & Mission Select (`game/scripts/mission_select.gd`, `game/scripts/main.gd`):** Added button `7 · POWERED DESCENT (1,000 M → SHACKLETON RIM)` (`KEY_7` shortcut). `main.gd` raises `menu_cam.far` to `18500.0 m` during descent (restored to `3600.0 m` in other modes) and syncs `menu_origin` with `DescentScene.sync_camera_origin()`.
- **Part 1 — Descent Profile (`1,000 m → ~100 m`):** 1:1 baked `shackleton_dem.bin` (`16,000 × 16,000 m`) with `TERRAIN_YAW_DEG = 5.26°` aligning `+5.26° E` Earthward along `-Z`, sunlit Shackleton rim ridge filling left/center, permanently shadowed crater bowl filling right as a black lake. `RecedingOrion` departs upward-left during the first 8.5 s of the 14.0 s Raptor rail burn. Dual angled SpaceX-language glassmorphic consoles (`DescentHudLeft`, `DescentHudRight`) flank an enclosed dark-slate cupola bay.
- **Part 2 — Handover (`~100 m`):** At `100.0 m`, Raptor roar cuts cleanly, followed by `0.50 s` comparative quiet (`Phase.HANDOVER_QUIET`), then mid-body methox ring glow strips + sharper/quieter crackle audio ignite (`Phase.MANUAL`), calling `"Ring has the ship."` Calm computer calls fire at `50 / 20 / 10 / 5 m` (text transcript + ops chime).
- **Part 3 — Ballistic Dust Sheet (`≤ 30 m`):** Flat radial unshaded dust sheet disc shader + 180-sliver `MultiMesh` following low parabolic vacuum arcs outward from the ship (zero billowing cloud, zero brownout haze).
- **Part 4 — Contact:** On safe touchdown (`|vspeed| ≤ 2.0 m/s`, `tilt ≤ 8.0°`, `dist ≤ 120.0 m`), legs compress `0.45 m` with settle bounce, methox ring cuts to silence followed by procedural metallic cooling-hull creaks, computer calls `"Shackleton, the ship is down."`, and the right panel unlocks `AIRLOCK READY · WAVE 3B FRONT DOOR`. First landed window look matches Part 0's lock (rim, black crater, low upside-down Earth with real clouds).
- **Part 5 — Honest Failure & Reset:** Exceeding vertical speed, tilt, or LZ radius enters `Phase.CRASHED` — ship tips (~`24–34°` pitch / `±28°` roll), overhead emergency bulkhead strip lights red, cabin dims crimson, displays switch to `EMERGENCY` / `ABORT · IMPACT` with reason + telemetry. `R` (keyboard), `Start` (gamepad), or HUD button resets cleanly to the **100 m handover** (never 1,000 m).

### Control Mapping

| Action | Desktop | Gamepad (Xbox) |
|---|---|---|
| Two-axis lateral translation | `WASD` / Arrow keys | Left Stick |
| Methox ring throttle up / down | `E` or `Shift` / `Q` or `Ctrl` | `RT` / `LT` |
| Stabilize (damp drift & level tilt) | `Space` | `A` |
| Free look | Hold `RMB` or `MMB` + mouse drag | Right Stick |
| Reset to `100 m` handover | `R` (or HUD button) | `Start` |
| Return to Mission Select | `M` | HUD button |

*OpenXR HMD pose tracking runs natively on `menu_origin`/`menu_cam`.*

### Tuning Constants (`game/scripts/descent_scene.gd`)

| Constant | Value | Meaning |
|---|---|---|
| `PROFILE_START_ALT_M` | `1000.0 m` | Rail descent start altitude |
| `HANDOVER_ALT_M` | `100.0 m` | Raptor cutoff / methox ring handover |
| `DUST_START_ALT_M` | `30.0 m` | Radial ballistic dust sheet start |
| `RAIL_DURATION_SEC` | `14.0 s` | Scripted Raptor approach duration |
| `HANDOVER_QUIET_SEC` | `0.50 s` | Silence gap between Raptor cut and ring ignition |
| `CABIN_EYE_HEIGHT_M` | `32.0 m` | HLS cabin height above footpads (~35 m class) |
| `LUNAR_GRAVITY` | `1.62 m/s²` | Lunar surface gravity |
| `RING_HOVER_THROTTLE` / `RING_MAX_ACCEL` | `0.50` / `4.20 m/s²` | Ring hover point and max upward thrust |
| `HANDOVER_INIT_VSPEED` / `HANDOVER_INIT_THROTTLE` | `-5.0 m/s` / `0.45` | Initial state at handover |
| `LATERAL_ACCEL` / `TILT_MAX_DEG` | `2.20 m/s²` / `12.5°` | Coupled horizontal acceleration and tilt |
| `SAFE_VSPEED_MAX` | `2.0 m/s` | Safe touchdown vertical speed limit |
| `SAFE_TILT_MAX_DEG` | `8.0°` | Safe touchdown tilt limit |
| `LZ_RADIUS_M` | `120.0 m` | Landing zone radius |
| `LEG_COMPRESS_M` | `0.45 m` | Gear compression on touchdown |

---

## Verification Evidence (`emulator-5554`, `0.4.0`, `versionCode=21`)

> **Disclosure:** Automated verification runs used `user://verify_input.json` (removed after testing, emulator relaunched cleanly to Mission Select). Run 1 enabled the scripted `autopilot_hover` flare pilot at `t=14.6 s` for repeatable nominal capture; Run 2 forced `throttle=0.0` at `t=15.0 s` and `reset=true` at `t=28.0 s` to prove honest crash + reset-to-100 m.

### Nominal Run Excerpt (`evidence/wave3a/nominal_logcat.txt`)
```text
[DESCENT] Loaded 1:1 Site04 DEM 97x97 tile=16000m LZ_elev=1714.5m (range -2853..1777m)
[DATELOCK] date=2030-06-24T12:00Z sun_az=49.9 sun_el=0.60 earth_az=160.1 earth_el=5.25 earth_visible=true
[DESCENT] CALLOUT key=profile_start text="Raptors at descent thrust. Shackleton rim ahead. Orion departing overhead."
[DESCENT] PROFILE_START alt=1000
[DESCENT] CALLOUT key=raptor_cut text="Raptor cutoff."
[DESCENT] HANDOVER alt=97.3
[DESCENT] CALLOUT key=handover text="Ring has the ship."
[DESCENT] PROBE tag=after_handover t=14.61 phase=2 alt=96.8 vs=-5.83 tilt=0.00 dist=0.0
[DESCENT] CALLOUT key=alt_50 text="Fifty meters. Rate nominal."
[DESCENT] DUST alt=30.0
[DESCENT] CALLOUT key=alt_20 text="Twenty meters. Regolith sheet."
[DESCENT] CALLOUT key=alt_10 text="Ten meters."
[DESCENT] CALLOUT key=alt_5 text="Five meters. Stand by for contact."
[DESCENT] CALLOUT key=contact text="Shackleton, the ship is down."
[DESCENT] CONTACT vspeed=1.10 tilt=0.00 dist=0.0
```
- **Errors (`ERROR:` / `SCRIPT ERROR`):** `0`
- **FPS (`[W2] beat=descent`, `t ≥ 6.0 s`, `xr=stereo`):** **`n=47`, mean `58.83 FPS`, min `51.0 FPS`, max `61.0 FPS`** (bar: `≥ 42.5 FPS`)
- **Mission Select steady FPS (`xr=stereo`):** `59.0–60.0 FPS` (`58 draws`, `10,222 prims`)

### Crash + Reset Run Excerpt (`evidence/wave3a/crash_logcat.txt`)
```text
[DESCENT] PROFILE_START alt=1000
[DESCENT] CALLOUT key=raptor_cut text="Raptor cutoff."
[DESCENT] HANDOVER alt=97.2
[DESCENT] CALLOUT key=handover text="Ring has the ship."
[DESCENT] PROBE tag=cut_ring_for_crash t=15.00 phase=2 alt=94.5 vs=-5.90 tilt=0.00 dist=0.0
[DESCENT] DUST alt=29.8
[DESCENT] CRASH reason=vspeed vspeed=18.45 tilt=0.00 dist=0.0
[DESCENT] CALLOUT key=reset_handover text="Ring has the ship. Reset to 100 meters."
[DESCENT] RESET_HANDOVER alt=100.0
[DESCENT] PROBE tag=after_reset_trigger t=28.00 phase=2 alt=100.0 vs=-5.00 tilt=0.00 dist=0.0
```
- **Errors (`ERROR:` / `SCRIPT ERROR`):** `0`
- **Reset destination:** confirmed `100.0 m` handover (`phase=2`, `vs=-5.00 m/s`), **not** `1,000 m`.

### Captured Screenshots (`evidence/wave3a/`)
- `descent_1000m.png` — 846.5 m rail view showing sunlit Shackleton rim ridge and permanently shadowed black crater lake (note: in the final enclosed-cupola pass captured at `t=3 s`, `RecedingOrion` had climbed above the upper bulkhead; in the preceding pass at `t=2 s` it was framed upper-left).
- `descent_handover.png` — 94.5 m handover, `"Ring has the ship."`, methox ring active, Earth visible low and upside-down.
- `descent_dust_15m.png` — 15.8 m AGL, `"Twenty meters. Regolith sheet."`, radial flat ballistic dust streaks racing outward across the ridge edge (no billowing cloud).
- `descent_landed_earth.png` — `0.0 m` safe touchdown, `"Shackleton, the ship is down."`, `AIRLOCK READY · WAVE 3B FRONT DOOR`, sunlit rim, black crater abyss, Earth low (`+5.25°`) and upside-down wearing real NOAA-20 VIIRS clouds.
- `descent_crash.png` — Tipped crash state (`TILT 36.9°`), red emergency bulkhead strip, crimson cabin fill, `ABORT · IMPACT` HUD (`VS 18.5 M/S`).
- `descent_reset_handover.png` — Clean recovery to `100 m` handover (`91.1 M` after ~0.8 s, normal lighting restored).
- `mission_select_w3a.png` — Updated Mission Select panel with `7 · POWERED DESCENT`.

---

## Fence Verification & Manifest

- **No edits** inside `game/orion_capsule/`, `game/mission_control/`, or `game/crew/`.
- **No terrain re-bake** (`game/data/shackleton_dem.bin` used verbatim).
- **Earth texture** uses standing NOAA-20 VIIRS pull (`game/textures/earth_viirs_recent.jpg`) verbatim.
- **No bellyflop / aerobraking**; Raptors to `~100 m`, hot-gas methox ring below.
- **`pipeline/manifest.json`** updated to `71` assets (`AST-0069` `descent_scene.gd`, `AST-0070` `descent_audio.gd`, `AST-0071` `compute_date_lock.py`).
- **Commit:** local commit on top of `2faab99` (no git remote push; hash reported in completion summary).
