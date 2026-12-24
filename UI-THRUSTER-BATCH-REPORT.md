# UI-THRUSTER-BATCH-REPORT — Shackleton 2030 (0.2.2-wave2-uibatch, versionCode 13)

Base: `3ed50da` (`0.2.1-wave2-visual`). Build: `game/build/shackleton-wave1.apk` (`EXPORT_EXIT=0`, `PARSE_ERR=0`), verified on `emulator-5554` (PICO emulator, stereo OpenXR).

## Summary

| Part / AC | Status | Notes |
|-----------|--------|-------|
| Part 1: Glass HUD + bigger readable monitors + universal fullscreen system | **PASS** | `GlassMonitorOverlay` + `BeatPanel` + `CrewDisplay` unified; verified in Mission Select, Beat 1 fullscreen (`OPEN_FULLSCREEN` / `TAP` / `CLOSE_FULLSCREEN` with `vel=0.00` unchanged), and Cabin spawn (`wave22-cabin-spawn.png` legible at 1080p) |
| Part 2: Cold-gas RCS puffs on HLS, Depot, Orion | **PASS (logs)** | `RcsThrusterFx` + `MissionAudio.play_rcs_puff()` wired and logged (`start`, `capture`, `undock`, `stop`) across Beats 2, 3, 4, 5 |
| Part 3: Beat 2 & Beat 3 capture framing | **PASS** | `wave22-beat2-capture.png` & `wave22-beat3-capture.png`: both vehicles 100% in frame, glass panel cleanly below the ships |
| Part 4: Orion → NDS Tunnel → HLS Cabin continuous traverse | **PASS** | `OrionNdsTunnel` mates directly onto `CabinBuilder/OrionDockingHatch` with zero fades/teleports; logged `ORION_INTERIOR_READY` → `ORION_HATCH state=OPEN` → `ENTERED_NDS_TUNNEL z=5.48` → `HLS_HATCH state=OPEN` → `ARRIVED_IN_CABIN z=3.35` → `w2_b5_arrival` fired only after cabin arrival |
| Performance: Beats >= 50 FPS; Cabin >= 42.5 baseline; 0 Godot ERRORs | **PARTIAL** | Beats 1–4 avg **58.00–59.17 FPS** (`0` errors). Cabin avg **33.81 FPS** (`0` errors) — below 42.5 baseline (larger display quads + host emulator load). Known Beat 5 handoff `view_count` error still occurs once (`1` line) |

## Part 1 — Glass HUD & Universal Monitor System

- **`game/scripts/glass_monitor_overlay.gd` (`GlassMonitorOverlay`):** Shared head-locked fullscreen glassmorphic overlay (`FS_DIST = 0.80`, `BASE_FS_WIDTH = 1.24`), used identically by `ZeroGRig` (HLS cabin + Comms + Orion hatch panel) and `main.gd` (Mission Select + Beats 1–5).
- **`game/scripts/beat_panel.gd` (`BeatPanel`) & `game/scripts/crew_display.gd` (`CrewDisplay`):**
  - Restyled with translucent dark glass (`Color(0.018, 0.032, 0.058, 0.78)`), thin light edge, subtle diagonal glass sheen, muted-blue accent (`#4e89c4`), and NASA dialect accent preserved for Beat 4 Orion & Orion NDS panel.
  - Enlarged in-world displays (`disp_mid_port`/`disp_aft_hatch` `1.36 × 0.85 m`, `disp_win_stbd` `1.40 × 0.88 m`, `comms_panel` `1.10 × 0.50 m`, Mission Select `2.65 × 1.66 m`, Beat 1–5 panels `1.24–2.60 m`) and bumped body/label typography to 15–25 px.
  - Added `[ EXPAND ]` / `[ X CLOSE ]` and identical `set_hover_uv` / `handle_tap(uv, is_fs)` / `get_screen_size` across all monitors; `ShipComputerUI` is now registered in `ZeroGRig.displays` directly.
- **Evidence:** `evidence/wave22-mission-select.png`, `evidence/wave22-beat1-fullscreen.png`, `evidence/wave22-cabin-spawn.png`, `evidence/wave22-beat1-logcat.txt` (`OPEN_FULLSCREEN` via `verify_probe` & `xr_ray`, `TAP id=beat1_panel ctrl=menu`, `CLOSE_FULLSCREEN`, `vel=0.00 drift=false` unchanged).

## Part 2 — Cold-Gas RCS Thrusters

- **`game/scripts/rcs_thruster_fx.gd` (`RcsThrusterFx`):** Attaches `plus_x`, `minus_x`, `plus_z`, `minus_z`, `plus_y`, `minus_y` vapor puff clusters to `depot`, `hls`, and `orion` with 0.45 s animated bursts + `MissionAudio.play_rcs_puff()`.
- **Observed logs:**
  - **Beat 2 (`wave22-beat2-logcat.txt`):** `depot` & `hls` `minus_x` (`start`) → `plus_x` (`capture`) → `plus_x` (`undock`) → `minus_x` (`stop`).
  - **Beat 3 (`wave22-beat3-logcat.txt`):** `depot` & `hls` `minus_x` (`start`) → `plus_x` (`capture`) → `plus_x` (`undock`) → `minus_x` (`stop`).
  - **Beat 4 (`wave22-beat4-logcat.txt`):** `hls` `minus_z` (`start`) → `plus_z` (`stop`) → `plus_z` (`capture`).
  - **Beat 5 (`wave22-transfer-logcat.txt`):** `hls` `plus_z` / `orion` `minus_z` (`start`) → `hls` `minus_z` / `orion` `plus_z` (`stop`) → `hls` `plus_z` / `orion` `minus_z` (`undock`).

## Part 3 — Beat 2 & Beat 3 Framing

- Pulled `camera_anchor` to `(0, 26, 102)` (Beat 2) and `(0, 26, 100)` (Beat 3), looking at `(0, 22, 0)`, with the glass `BeatPanel` at `y = 24.30` pitched `15°`.
- **Evidence:** `evidence/wave22-beat2-capture.png` and `evidence/wave22-beat3-capture.png` — both 52–58 m vehicles are completely inside the frame from Raptor bells to nosecones, with the glass HUD cleanly below them.

## Part 4 — Orion → NDS Tunnel → HLS Cabin Continuous Traverse

- **`game/scripts/orion_nds_tunnel.gd` (`OrionNdsTunnel`):** Models the Orion forward interior (`z = 5.65..7.70`), forward docking hatch (`z = 5.65`), ~0.88 m ID NDS docking tunnel (`z = 3.74..5.65`) with androgynous mating ring, capture-latch ring, 3 guide petals, and 2 grabbable handrails (`tunnel_rail_port`, `tunnel_rail_stbd`), mating flush onto `CabinBuilder/OrionDockingHatch` (`z = 3.68`) with `cabin_builder.gd` untouched.
- **`ZeroGRig` tunnel containment:** Added `tunnel_bounds_enabled` + `spawn_head_override` so `ZeroGRig` spawns in Orion (`z = 6.75`), enforces closed hatches and tunnel radius under normal float physics, and transitions seamlessly into cabin bounds at `z <= 3.35`. `ShipComputer` remains silent on the Orion/tunnel side and speaks `w2_b5_arrival` only after `ARRIVED_IN_CABIN`.
- **Evidence:** `evidence/wave22-transfer-tunnel.png`, `evidence/wave22-transfer-cabin.png`, `evidence/wave22-transfer-logcat.txt`.

## Performance & Input Disclosure

- **Input method disclosure:** All automated verification runs on `emulator-5554` used opt-in `user://verify_input.json` synthetic inputs (`menu_probe`, `transfer_script`, `segments` with `thrust`, `gamepad_a`, `lmb`, `aim_fs_uv`) plus live emulator stereo OpenXR HMD/controller state; `verify_input.json` was removed and the app relaunched cleanly after testing.
- **60 s FPS & Error summary:**
  - Beat 1: **58.47 FPS** (n=75), `0` `ERROR:`
  - Beat 2: **59.16 FPS** (n=63), `0` `ERROR:`
  - Beat 3: **59.17 FPS** (n=62), `0` `ERROR:`
  - Beat 4: **58.00 FPS** (n=62), `0` `ERROR:`
  - Cabin (60 s): **33.81 FPS** (n=61), `0` `ERROR:` (open perf note: larger 1.36–1.40 m display quads increased pixel fillrate on emulator GPU)
  - Beat 5 → Orion/Cabin handoff: `1` known `ERROR: Condition "rb->get_view_count() != p_camera_data->view_count" is true.` at camera swap.

## Manifest & Fences

- `pipeline/manifest.json`: added `AST-0047` (`glass_monitor_overlay.gd`), `AST-0048` (`rcs_thruster_fx.gd`), `AST-0049` (`orion_nds_tunnel.gd`) and refreshed `.gd` SHA-256 hashes (49 total entries).
- Fenced files untouched: `cabin_builder.gd`, `handrail_registry.gd`, `exterior_view.gd`, `ship_state.gd`, `ship_computer.gd`, `callouts_wave1.json`. Local commit only, no push.
