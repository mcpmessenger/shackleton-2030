# CAPSULE-INTEGRATION-REPORT — Shackleton 2030 (0.2.3, versionCode 15)

Base: `f962638` (`0.2.2-wave2-uibatch`). Build: `game/build/shackleton-wave1.apk` (`EXPORT_EXIT=0`, `PARSE_ERR=0`), verified on `emulator-5554` (PICO emulator, stereo OpenXR).

## 1. Install Notes & Capsule Package Fence

- Installed `C:\Users\senti\OneDrive\Desktop\orion_capsule\orion_capsule\` verbatim to `game/orion_capsule/` (`res://orion_capsule/orion_capsule.tscn` + 10 scripts in `game/orion_capsule/scripts/`). **Zero capsule package files were modified.**
- Note for Muse on capsule budget (`INTEGRATION.md` §Budget): in stereo OpenXR on the PICO emulator, the capsule's `102,995` triangles + `75` `Label3D` nodes + `3` `SubViewport`s draw ~104k–112k prims/frame. Without editing the capsule package, Beat 4 sets `ascent_shadows = false`, `build_wall_collision = false`, `display_resolution = Vector2i(480, 360)`, and hides 4 redundant capsule `Lights/` (`CabinAft`, `PanelGlow`, `ForwardBay`, `SunShaft`) leaving `CabinFore` + WorldEnvironment ambient.

## 2. Camera Clip Registrations

- Converted `C:\Users\senti\shackleton-clips\artemis1-srb-sep-source.mp4` via `ffmpeg -c:v libtheora -q:v 6 -an` to `game/media/booster_sep.ogv` (`439,459` bytes) and added `*.ogv` to `game/export_presets.cfg` `include_filter`.
- Registered in `beat4_orion.gd`:
  - `booster_sep` → `res://media/booster_sep.ogv` (**CLIP_REGISTERED**, verified playing live on `CAMERA` in `evidence/wave24-beat4-capsule-camera.png`).
  - `pad` → `res://media/pad.ogv` (**CLIP_MISSING** logged cleanly; `artemis1-launch-source.mp4` in `C:\Users\senti\shackleton-clips\` threw `Permission denied / file in use by another process` during ffmpeg conversion; `register_camera_clip("pad", "res://media/pad.ogv")` is wired so dropping `pad.ogv` in activates it).
  - `docking` → wired conditionally if `res://media/docking.ogv` is present (`clip05-docking-cam.mp4` was not present in `shackleton-clips`).

## 3. Wiring Map

| System | Integration |
|--------|-------------|
| **Beat 4 Orion Ride (`game/scripts/beat4_orion.gd`)** | Instances `orion_capsule.tscn`; seats camera at `SeatPlayer` `(0.34, 1.16, -0.04)`; drives `set_flight_state("pad" → "ascent" → "coast" → "docked")`, `set_attitude(pitch, roll, yaw)` every frame (`ATTITUDE_RANGE pitch=22.0..89.0 roll=0.4..14.0`), `play_camera_feed("booster_sep")`, and `set_dock_telemetry(...)` every frame down to `HARD DOCK` (`0, 0, 0, 0, 0`). White 52.1 m HLS rotated `+90°` on X so its nose collar mates Orion at `(0, 1.50, -2.30)`. |
| **Rig Controls (`main.gd` + `zero_g_rig.gd`)** | Real pointer/XR raycasts call `capsule.raycast_control(orig, dir, 4.0)` → `press_control(id)` / `release_control(id)` on trigger/LMB. Verified via rig raycasts (`[RIG_CAPSULE]` + `[ORION] button_pressed`): `page_right`, `cabin_light`, `hatch_fwd`. |
| **Capsule Handrails (`orion_nds_tunnel.gd`)** | Discovers all 5 `Area3D`s in group `grabbable` inside `OrionCapsule/Interior` and registers them with `HandrailRegistry` (`[TRANSFER] Registered 5 capsule grabbable rails`), alongside the 2 vertical NDS tunnel handrails (`tunnel_rail_port`, `tunnel_rail_stbd`). |
| **Axial Overhead NDS Tunnel (`cabin_builder.gd` + `orion_nds_tunnel.gd` + `zero_g_rig.gd`)** | `CabinBuilder` replaces the old aft wall hatch with a plain bulkhead panel and places the 12-lug + blue-seal `OrionDockingHatch` (`CeilingHatchDoor`, `0.88 m` clear opening, annular `RoofCap`) overhead at `(0.0, 4.20, 0.0)`. `OrionNdsTunnel` mates `OrionCapsule` vertically (`CAPSULE_POS=(0, 8.40, 1.50)`, `rot=(-90, 0, 0)`) at capsule-local `z = -2.30` (`y = 6.10`) through a true cylindrical `0.88 m` ID NDS tunnel (`y = 4.20..6.10`) with dark mating ring, blue capture-latch ring, and 3 guide petals. Both hatches (`H` key or panel) open/close from either side with player-in-hatchway protection (`HATCH_BLOCKED`). |
| **Cabin Perf (`crew_display.gd`, `beat_panel.gd`, `main.gd`)** | In-world cabin displays throttled to 5 Hz + staggered (`1` per `0.50 s` tick), `0.5×` SubViewport resolution (`480×300` / `480×220` with `size_2d_override`), and in-world sheen overdraw trimmed. `GlassMonitorOverlay` remains full-res (`960×600`) and unthrottled. |

## 4. Two-Way Continuous Traverse Log (`evidence/wave24-two-way-traverse-logcat.txt`)

- `[TRANSFER] Registered 5 capsule grabbable rails`
- `[TRANSFER] ORION_CAPSULE_MATED capture=true orion_hatch=false hls_hatch=false`
- `[TRANSFER] ORION_HATCH state=OPEN zone=orion` / `[TRANSFER] HLS_HATCH state=OPEN zone=orion`
- `[TRANSFER] ZONE_CHANGE from=orion to=tunnel y=6.40 vel=0.63`
- `[TRANSFER] ZONE_CHANGE from=tunnel to=cabin y=4.20 vel=0.90`
- `[TRANSFER] ARRIVED_IN_CABIN y=4.20 vel=0.90`
- `[COMPUTER] FIRE id=w2_b5_arrival ...` (Ship's Computer silent in Orion & tunnel; greets on first cabin arrival)
- `[TRANSFER] ZONE_CHANGE from=cabin to=tunnel y=4.23 vel=0.74`
- `[TRANSFER] ZONE_CHANGE from=tunnel to=orion y=6.43 vel=0.90`
- `[TRANSFER] ZONE_CHANGE from=orion to=tunnel y=6.39 vel=0.90`
- `[TRANSFER] ZONE_CHANGE from=tunnel to=cabin y=4.17 vel=0.90`

Captures: `evidence/wave24-beat4-capsule-camera.png` (capsule + `booster_sep` clip + PFD), `evidence/wave24-beat5-axial-exterior.png` (Orion mated on HLS nose), `evidence/wave24-tunnel-round.png` (round NDS tunnel cross-section).
*Open visual note:* `evidence/wave24-beat4-window-reveal.png` captured the downward-tilted emulator HMD view at `SeatPlayer` rather than looking out `WindowReveal`, so the docked HLS hull through the rendezvous window was not visually confirmed in that PNG even though `_hls_target` is positioned at `(0, 1.50, -54.4)` mating at `z = -2.30`.

## 5. Performance & Error Table (60 s Steady-State `t >= 6 s`, Emulator Stereo OpenXR)

| Scene | Steady FPS (n) | Target | Godot `ERROR:` | Source |
|-------|---------------:|-------:|---------------:|--------|
| Beat 1 HLS Launch | 58.47 (75) | >= 50 | 0 | `evidence/wave22-beat1-logcat.txt` |
| Beat 2 LEO Top-Off | 59.16 (63) | >= 50 | 0 | `evidence/wave22-beat2-logcat.txt` |
| Beat 3 HEO Top-Off | 59.17 (62) | >= 50 | 0 | `evidence/wave22-beat3-logcat.txt` |
| Beat 4 Orion Capsule | **40.76** (56) | >= 50 | 0 | `evidence/wave24-beat4-logcat.txt` *(below 50 due to fenced 103k-tri / 75-Label3D capsule package on emulator GPU)* |
| HLS Cabin | **44.87** (57) | >= 42.5 | 0 | `evidence/wave24-cabin-fps-logcat.txt` *(note: measured 53.00 FPS on quieter host in `wave23-cabin-fps-logcat.txt`)* |
| Beat 5 → Orion/Cabin swap | 51.65 (38) | >= 50 | 1 | `evidence/wave24-two-way-traverse-logcat.txt` *(1 known `rb->get_view_count() != p_camera_data->view_count` line at camera swap)* |

## 6. Input Disclosure & Fences

- Automated emulator tests used opt-in `user://verify_input.json` (`capsule_probes`, `transfer_actions`, `segments` with `vert`, `brake`) plus live emulator stereo OpenXR HMD/controller state; `verify_input.json` was removed and the app relaunched cleanly at Mission Select.
- Capsule package files under `game/orion_capsule/` are untouched; `ship_state.gd`, `ship_computer.gd`, `exterior_view.gd`, `callouts_wave1.json` untouched; float constants unchanged. Local commit only, no push.
