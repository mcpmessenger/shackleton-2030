# Shackleton 2030 — Universal Controls Batch Report (v0.3.2)

**Version:** `0.3.2` (`version/code=20`)  
**Base Commit:** `be35f23` (`0.3.1` — Transfer escape + Orion rail grab + tunnel guidance fix)  
**Target:** `com.shackleton2030.game` on `emulator-5554` (PICO OpenXR arm64, stereo)  
**Directive:** `shackleton-batch-universal-controls-directive.md`

---

## 1. Part 0 — Crew Package v3 Swap, Fit Check & FPS
- Replaced `game/crew/` verbatim from `C:\Users\senti\OneDrive\Desktop\crew_v3\crew` (`astronaut.tscn`, `scripts/astronaut.gd`, `scripts/suit_mesh.gd`, `scripts/visor.gdshader`, `INTEGRATION.md`, `BUILD_REPORT.md`, `tests/`) with zero edits to package files.
- Refreshed SHA-256 hashes in `pipeline/manifest.json` for `AST-0053`, `AST-0054`, `AST-0055`, and `AST-0058`.
- **Orion Fit Check (`ORION_SEAT_Z_OFFSET = -0.10`):**
  - `[CREW] ORION_SEATED count=3 z_offset=-0.10 empty_seat=SeatPlayer` + `[CREW] FIT_CHECK_CAMERA_READY` (`evidence/wave32-beat4-logcat.txt`, `evidence/wave32-orion-fitcheck.png`). The v3 PLSS backpack, whip antenna, and left hip tether clear the Orion couches cleanly.

| Scene (v3 Crew Aboard) | Steady Samples (`t >= 6.0s`) | Average FPS | Bar | Levers Used | Errors (`ERROR:`) | Evidence |
| :--- | :---: | :---: | :---: | :--- | :---: | :--- |
| **Beat 4 (Orion + 3 v3 Crew)** | `n=38` | **55.43 FPS** | `~41.0` | Standing 0.2.4 levers (`_disable_crew_shadows` on `Skeleton/Body` & `Harness`; `idle_enabled=false` on Commander & Specialist, `true` on Pilot) | `0` | `evidence/wave32-beat4-logcat.txt` |
| **HLS Cabin (+ v3 Companion)** | `n=50` | **55.80 FPS** | `>= 42.5` | Standing 0.2.4 levers (`_disable_crew_shadows`; `idle_enabled=true`, `set_look_target` at `5 Hz`) | `0` | `evidence/wave32-cabin-fps-logcat.txt` |

---

## 2. Item 1 — Universal Click-to-Seat (Orion Capsule + HLS Cabin)
- Registered `capsule`'s published `SeatCommander`, `SeatPilot`, `SeatPlayer`, and `SeatSpecialist` anchors via `OrionNdsTunnel.get_capsule_seat_targets()` into `ZeroGRig.set_seat_targets()` alongside `seat_port` and `seat_stbd`.
- Crew-occupied couches (`SeatCommander`, `SeatSpecialist` in Beat 5's 2+2 split) carry `occupied: true` and do not respond when clicked. Unoccupied couches (`SeatPilot`, `SeatPlayer`) glide the player smoothly over `0.45 s` to the anchor eye position and release on thrust or toggle click.

**Verified Log Excerpt (`evidence/wave32-universal-controls-logcat.txt`):**
```text
(clicks on SeatCommander @ x=-1.02 and SeatSpecialist @ x=+1.02 -> ignored, no [SEAT] transition)
[SEAT] OCCUPIED seat=SeatPlayer eye=(0.34,8.36,0.34)
[SEAT] RELEASED seat=SeatPlayer reason=thrust_input vel=0.25
[SEAT] OCCUPIED seat=SeatPilot eye=(-0.34,8.36,0.34)
[SEAT] RELEASED seat=SeatPilot reason=thrust_input vel=0.25
```

---

## 3. Item 2 — Every Screen Is an Anchor, Every Screen Opens Fullscreen
- Added integration-side `ExternalScreenMonitor` (`game/scripts/external_screen_monitor.gd`, `AST-0068`) and portrait aspect-ratio + `[ X CLOSE ]` pill support in `GlassMonitorOverlay` (`game/scripts/glass_monitor_overlay.gd`), leaving both `game/orion_capsule/` and `game/mission_control/` unedited.
- **Orion's 3 Display Units (`orion_left`, `orion_center`, `orion_right`):**
  - During Beat 5 float, clicking any MDU applies `GRAB_STOP` first (`velocity = 0.00`, ambient drift suppressed), opens the MDU in `GlassMonitorOverlay` (`evidence/wave32-orion-mdu-fullscreen.png`), and routes the click to Orion's MDU page/control handling; closing leaves the player motionless (`vel=0.00`). Clicking physical MDU bezel buttons (`page_left`, `page_center`, `page_right`, `feed_select`) while floating also applies `GRAB_STOP`. Seated Beat 4 display behavior is unchanged.
- **Mission Control's 3 Screens (`mc_main`, `mc_telemetry`, `mc_comms`):**
  - Wrapped `ScreenMain` (`_main_vp`), `ScreenLeft` (`_left_vp`), and `ScreenRight` (`_right_vp`) in `MissionControlScene.extra_monitors` (`evidence/wave32-mc-screen-fullscreen.png`).

**Orion Display Anchor Excerpt (`evidence/wave32-universal-controls-logcat.txt`):**
```text
[DISPLAY] GRAB_STOP display=orion_center vel_before=0.64
[DISPLAY] OPEN_FULLSCREEN id=orion_center via=mouse vel=0.00 drift=false
[DISPLAY] TAP id=orion_center ctrl=screen_tap state=PRESSED fs=false
[DISPLAY] CLOSE_FULLSCREEN id=orion_center reason=fullscreen_toggle vel=0.00 drift=false
... (5.3s later at t=14.2: pos=(0.00,8.02,0.52) vel=0.00 drift=false idle=5.3s)
```

**Mission Control 3-Screen Excerpt (`evidence/wave32-mc-screens-logcat.txt`):**
```text
[DISPLAY] GRAB_STOP display=mc_main vel_before=0.00
[DISPLAY] OPEN_FULLSCREEN id=mc_main via=mouse vel=0.00 drift=false
[DISPLAY] CLOSE_FULLSCREEN id=mc_main reason=fullscreen_toggle vel=0.00 drift=false
[DISPLAY] GRAB_STOP display=mc_telemetry vel_before=0.00
[DISPLAY] OPEN_FULLSCREEN id=mc_telemetry via=mouse vel=0.00 drift=false
[DISPLAY] CLOSE_FULLSCREEN id=mc_telemetry reason=fullscreen_toggle vel=0.00 drift=false
[DISPLAY] GRAB_STOP display=mc_comms vel_before=0.00
[DISPLAY] OPEN_FULLSCREEN id=mc_comms via=mouse vel=0.00 drift=false
[DISPLAY] CLOSE_FULLSCREEN id=mc_comms reason=fullscreen_toggle vel=0.00 drift=false
```

---

## 4. Item 3 — Click the Tunnel Bar to Insert (`tunnel_center_rail`)
- Clicking `tunnel_center_rail` from Orion (`y >= 6.40`) or HLS Cabin (`y < 4.20`) when the connecting hatch is **closed** blocks insertion and shows `"OPEN THE HATCH FIRST — PANEL IN THE TUNNEL, CONTROLS AT THE HATCH."` (`[TUNNEL] INSERT_BLOCKED`).
- When the connecting hatch is **open**, clicking `tunnel_center_rail` starts a two-stage `0.42 m/s` (`<= 0.45 m/s`) **INSERT** glide that centers radial offset to `0.000` before crossing the hatch plane (`max_hatch_radial = 0.000 < 0.24`, zero frame contact), aligns facing yaw-only (`roll = 0.000`), and latches grab state onto `tunnel_center_rail` at the near end (`y = 6.02` from Orion, `y = 4.48` from HLS) ready to slide.

**Two-Way Tunnel Insert Excerpt (`evidence/wave32-universal-controls-logcat.txt`):**
```text
[TUNNEL] INSERT_BLOCKED side=orion reason=hatch_closed
... (both hatches opened via tunnel_airlock_panel)
[TUNNEL] INSERT side=orion from=(0.55,7.10,0.20)
[TUNNEL] INSERT_ARRIVED side=orion y=6.02 min_radial=0.000 max_hatch_radial=0.000
[TUNNEL] RAIL_GRAB hand=left y=6.02
[TUNNEL] RAIL_SLIDE dir=-1 y=6.02
[TRANSFER] ZONE_CHANGE from=tunnel to=cabin y=4.20 vel=0.00
[TUNNEL] RAIL_RELEASE y=4.08 vel=0.00
[TUNNEL] INSERT side=hls from=(-0.60,3.10,0.25)
[TUNNEL] INSERT_ARRIVED side=hls y=4.48 min_radial=0.000 max_hatch_radial=0.000
[TUNNEL] RAIL_GRAB hand=left y=4.48
[TUNNEL] RAIL_SLIDE dir=+1 y=4.48
[TRANSFER] ZONE_CHANGE from=tunnel to=orion y=6.41 vel=0.00
[TUNNEL] RAIL_RELEASE y=6.45 vel=0.00
```

---

## 5. Regression, Input & Fence Disclosure
- **Regression:** `0.2.5` tunnel panel/rail/pose/cap drills and HLS cabin `seat_stbd` (`[SEAT] OCCUPIED` / `RELEASED`) + `disp_mid_port` (`[DISPLAY] GRAB_STOP vel_before=0.64` -> `OPEN_FULLSCREEN` -> `CLOSE_FULLSCREEN`) passed with **`0` `ERROR:` lines** across all 4 verification runs.
- **Input & Fences:** Automated verification used `user://verify_input.json` (`force_offline: true`), removed afterward before relaunching `0.3.2` cleanly at Mission Select. `game/orion_capsule/` and `game/mission_control/` were unedited; `game/crew/` is a verbatim copy of `crew_v3`; cabin float/slide/cap constants were unchanged.
