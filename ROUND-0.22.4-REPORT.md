# SHACKLETON 2030 — COMBINED ROUND 0.22.4 (`versionCode 67`) REPORT

- **Build:** `0.22.4` (`versionCode 67`)
- **APK:** `game/build/shackleton-wave1.apk` — installed on `emulator-5554`, `dumpsys`-verified (`versionCode=67`, `versionName=0.22.4`)
- **Headless Editor Load:** `0` script errors (exit code `0`)
- **Regression Suite:** Layer 1 GdUnit4 `11/11` test cases (`6/6` suites) PASSED; Layer 2 MCP scenarios `S1`–`S7` ALL PASSED
- **origin/main:** `3ba6721b47e85deefac5b43d4dfcb00aac0bbc62` (code commit, verified via `git ls-remote https://github.com/mcpmessenger/shackleton-2030.git refs/heads/main`)

---

## Objective 1 — Close the Mining Loop

### 1.1 Wired Player Surfaces & Prompt-Priority Fix (`game/scripts/surface_scene.gd`)
- Added player-accessible interact points in `_register_interact_points()` for all four previously unreachable actions:
  - `freight_up` (elevator base, radius `4.5 m`, registered before `elev_up`)
  - `unload_rover` (`_rover.to_global(Vector3(0, 0, 1.35))`, radius `2.8 m`)
  - `fill_water` (Deck 2 depot `(2.10, ELEVATOR_TOP_Y, 0.15)`, radius `2.4 m`)
  - `fill_propellant` (Deck 2 depot `(2.10, ELEVATOR_TOP_Y, -0.55)`, radius `2.4 m`)
- Fixed `board_rover` vs `extract_marker` prompt shadowing:
  - Registered `extract_marker_*` before `board_rover` (`_rover.to_global(Vector3(-0.5, 0, 0))`).
  - Placed `Mode.DRIVING` scanner/marker sampling `1.8 m` ahead of the rover nose so `extract_marker` and `board_rover` separate cleanly by distance (`SharedInteract.resolve_active` picks nearest).
  - Removed the 6 m step-away workaround from `game/tests/scenarios/s6_mining_loop.py`.

### 1.2 Registry-to-Surface Completeness Test & Teeth Check (`game/tests/test_registry_surfaces.gd`)
- Added `test_every_registered_action_has_player_surface_or_whitelist()` checking all `_registry.register_action(...)` IDs against player surfaces + `WHITELIST`.
- **Teeth check:** Temporarily removed `freight_up` from `_register_interact_points()` and ran `addons\gdUnit4\runtest.cmd -a tests\test_registry_surfaces.gd -c`:
  - Result: **FAILED** (`Exit code: 100`) — `Registered action 'freight_up' has no player surface (_register_interact_points / _on_hud_button) and is not whitelisted`.
  - Restored `freight_up` and re-ran: `1/1 PASSED` (exit code `0`).

### 1.3 Full S6 End-to-End Stage Table (`game/tests/scenarios/s6_mining_loop.py`)

| Stage | Description | Before | After | Verdict |
|---|---|---|---|---|
| `S6.1` | Enter surface (`_loop` + 4 reserves) | `active_mode=mission_select` | `player_pos=[0, 0.35, 5.4]`, reserves `[256.8, 509.4, 219.2, 283.3]` kg | PASS |
| `S6.2` | Prospect teaching hotspot `(268, 18)` | `rover_pos=[-22, -3.83, -28]` | `conc=90.7` (`>= 60`), `rover_pos=[261.71, -65.90, 17.33]` | PASS |
| `S6.3` | Extract regolith at survey marker | `site1 remaining=256.8`, `rover_cargo=[]` | `site1 remaining=204.0` (`-52.8 kg`), `rover_cargo=[{kg: 52.8, ice_kg: 47.8}]` | PASS |
| `S6.4` | Haul loaded rover back to lander | `rover_pos=[261.71, -65.90, 17.33]` | `loaded=52.8 kg`, `expected_speed_scale=0.921`, `rover_pos=[8.91, -0.57, 12.94]` | PASS |
| `S6.5` | `unload_rover` + `freight_up` to Deck 2 | `rover_cargo=[52.8 kg]`, `stockpile=0` | `rover_cargo=[]`, `freight_cargo=[]`, `stockpile_kg=52.8` (`ice=47.8`) | PASS |
| `S6.6` | Process batch at Deck 2 hopper (`20 s`) | `stockpile_kg=52.8`, tanks `0/0/0` | `stockpile=0`, `tank_water_L=28.7`, `tank_o2_kg=17`, `tank_h2_kg=2.1`, `residue_kg=5` | PASS |
| `S6.7` | Fill water canister & ship to Depot | `depot_shipments=0`, `depot_water_L=0` | `depot_shipments=1`, `depot_water_L=25`, `tank_water_L=3.7`, `player_pos=[-35.27, -14.33, -194.97]` | PASS |

---

## Objective 2 — Ground Truth (`sample_terrain_y` vs Rendered Mesh)

- **Root Cause:** `sample_terrain_y(x, z)` used a bilinear blend across the four DEM quad corners, whereas the rendered terrain `ArrayMesh` splits each quad along `(0,0) -> (1,1)` into two flat triangles (`fu + fv <= 1.0` vs `fu + fv > 1.0`), causing up to `1.75 m` vertical error on steep crater slopes.
- **Fix:** Updated `sample_terrain_y(x, z)` in `game/scripts/surface_scene.gd` to evaluate the exact barycentric triangle plane matching the rendered mesh split.
- **Scenario:** `game/tests/scenarios/s7_ground_truth.py` (122 samples at 5 m spacing: elevator base `(0, 10)` -> hotspot `(268, 18)` -> crater rim `(290, -34)` -> back).

| Run | Samples | Max Deviation | Worst Location `(x, z)` | `player_pos.y` | Exact Mesh `y` | Result |
|---|---|---|---|---|---|---|
| **BEFORE** | 122 | `1.7521 m` | `(141.6, 14.2)` | `-24.5147 m` | `-22.7626 m` | FAIL (`> 0.05 m`) |
| **AFTER** | 122 | `0.0000 m` | `(260.0, -29.4)` | `-65.8839 m` | `-65.8839 m` | PASS (`<= 0.05 m`) |

- **Worst-Point Screenshot Pair:**
  - Before: `evidence/s7/before_worst.png` (camera 1.75 m below visible terrain mesh)
  - After (former worst point `(141.6, 14.2)`): `evidence/s7/after_former_worst.png`
  - After (overall max-dev point): `evidence/s7/after_worst.png`

---

## Objective 3 — Headlamp Follows the Headset

- **Fix (`game/scripts/surface_scene.gd` `_update_head_rig()`):** Derived `lamp_xform = _cam_node.global_transform` (falling back to `_head_rig.global_transform` if `_cam_node` is not in tree) after `sync_camera_origin()`, driving `_headlamp.global_transform`, `_terrain_mat` `lamp_pos`, and `_terrain_mat` `lamp_dir` (`-lamp_xform.basis.z`).
- **Desktop Proof (`scratch/verify_lamp_0224.py`):**

| Target Pose | Camera Forward `-Z` | Spotlight Angle Error | Shader `lamp_dir` Error | Screenshot |
|---|---|---|---|---|
| `yaw -60°, pitch -10°` | `[0.840, -0.174, -0.513]` | `0.0000°` | `0.0000°` | `evidence/0.22.4/lamp/lamp_yaw_neg60.png` |
| `yaw +60°, pitch -10°` | `[-0.863, -0.174, -0.474]` | `0.0000°` | `0.0000°` | `evidence/0.22.4/lamp/lamp_yaw_pos60.png` |
| `yaw 0°, pitch -25°` | `[0.014, -0.418, -0.908]` | `0.0000°` | `0.0067°` | `evidence/0.22.4/lamp/lamp_pitch_neg25.png` |
| `yaw 0°, pitch +10°` | `[0.000, 0.169, -0.986]` | `0.0000°` | `0.0000°` | `evidence/0.22.4/lamp/lamp_pitch_pos10.png` |

> **Hand Gate:** Desktop angle alignment is proven (`<= 0.0067°`); live OpenXR headset head-turn verification on `emulator-5554` remains **Will's hand gate**.

---

## Objective 4 & 4b — Vacuum Audio & Re-Synthesized Sounds

### 4.1 Stream Classification & Anti-Fart Audit

| File | Stream | Class | Bus & Gate | Loop / Anti-Fart Status |
|---|---|---|---|---|
| `descent_audio.gd` | `_raptor_player` | `CONDUCTION` | `"Conduction"` (LPF 520 Hz, dry); gated by `_is_belted`; `2.0 s` fade via `fade_raptor_out(2.0)` | Rebuilt `2.5 s` (`40,000` samples) filtered broadband noise only; pure-tone buzzes removed; `tanh <= 0.88` |
| `descent_audio.gd` | `_ring_player` (`_make_ring_loop`) | **DELETED** | Replaced by event-scheduled **SETTLE SEQUENCE** (`start_settle_sequence()`) | Killed `0.75 s` `sin(29)*sin(71) + 165 Hz` buzz loop |
| `descent_audio.gd` | `_creak_player` | `CONDUCTION` | `"Conduction"` (LPF 520 Hz, dry); gated by `_is_belted`; randomized `1.5–4.0 s` ticks (`0.75–1.30` pitch) | `0.60 s` one-shot decaying partials, `<= 0.90` |
| `descent_audio.gd` | `_rcs_puff_player` | `CONDUCTION` | `"Conduction"` (LPF 520 Hz, dry); gated by `_is_belted`; `2–4` irregular puffs per terminal phase | `0.28 s` one-shot filtered noise burst, `<= 0.90` |
| `descent_audio.gd` | `_thud_player` | `CONDUCTION` | `"Conduction"` (LPF 520 Hz, dry); gated by `_is_belted` | `0.70 s` one-shot impact thud, `<= 0.90` |
| `descent_audio.gd` | `_chime_player` | `RADIO` | `"Master"` (full fidelity, unchanged) | `0.20 s` one-shot chime, `<= 0.90` |
| `surface_audio.gd` | `_elev_player` | `CONDUCTION` | `"Conduction"` (LPF 520 Hz, dry); active only while riding or standing on platform (`call_elevator` off-platform gated to `SILENCE`) | Rebuilt `2.0 s` (`32,000` samples) steady motor hum, `<= 0.90` |
| `surface_audio.gd` | `_rover_player` | `CONDUCTION` | `"Conduction"` (LPF 520 Hz, dry); active only while `Mode.DRIVING` with `speed > 0` (`SILENCE` off-rover) | Rebuilt `2.0 s` (`32,000` samples) steady drive hum, `<= 0.90` |
| `surface_audio.gd` | `_step_player` | `CONDUCTION` | `"Conduction"` (LPF 520 Hz, dry); own walking footsteps only (zero-g drift & companion steps = `SILENCE`) | `0.15 s` one-shot dry crunch, `<= 0.90` |
| `surface_audio.gd` | `_action_player`, `_chime_player` | `RADIO` | `"Master"` (full fidelity, unchanged) | `0.10 s` / `0.20 s` one-shots, `<= 0.90` |
| `mission_audio.gd` | `_voice` | `RADIO` | `"Master"` (full fidelity) | Comms callout WAVs |
| `mission_audio.gd` | `_rumble`, `_puff` | `CONDUCTION` | `"Conduction"` (LPF 520 Hz, dry) | `_rumble` rebuilt `2.5 s` (`40,000` samples) filtered noise only (42/68 Hz sines removed); `<= 0.90` |

### 4.2 MCP Vacuum-Gating Verification
- `audio_elev_active` off platform (`30 m` away during `call_elevator("bottom")`): **`False`**
- `audio_elev_active` on platform (`start_elevator(-1)`): **`True`**
- `audio_rover_active` standing `30 m` away: **`False`**
- `audio_rover_active` while driving (`Mode.DRIVING`, `rover_speed=0.48`): **`True`**
- `audio_own_step_gated` while walking: **`True`**; `audio_companion_step_active`: **`False`**

### 4.3 Terminal-Phase Settle Event Schedule (Captured Live via `get_settle_event_log`)

| # | Elapsed `t` (s) | Event Type | Pitch Scale |
|---|---|---|---|
| 1 | `1.04` | `creak_tick` | `1.18` |
| 2 | `1.23` | `rcs_puff` | `0.87` |
| 3 | `3.68` | `rcs_puff` | `0.90` |
| 4 | `5.04` | `creak_tick` | `1.00` |
| 5 | `6.93` | `creak_tick` | `1.08` |
| 6 | `6.97` | `rcs_puff` | `1.09` |
| 7 | `8.82` | `creak_tick` | `1.21` |
| 8 | `10.92` | `creak_tick` | `1.10` |

> **Ear Gate:** All periodic AM `< 20 Hz`, constant sine-over-noise buzzes, `< 2 s` loops, and `> 0.90` clips have been eliminated in code, and the irregular settle schedule is verified above. **Final perceptual audio quality in the headset remains Will's ear gate on `emulator-5554`.**

---

## Regression & Build Summary

- **Headless Editor Load:** `Godot_v4.8-stable_win64_console.exe --headless --path game --editor --quit` -> exit code `0`, `0` script errors.
- **Layer 1 (GdUnit4):** `addons\gdUnit4\runtest.cmd -a tests -c` -> `6/6` suites, `11/11` test cases PASSED (`test_belt_rules`, `test_drag_click`, `test_hud_dispatcher`, `test_mining_math`, `test_parked_gate`, `test_registry_surfaces`).
- **Layer 2 (MCP Scenarios):** `s1_belt_chain.py` through `s7_ground_truth.py` -> ALL PASSED (exit code `0`).
- **APK Install:** `shackleton-wave1.apk` (`0.22.4` / `versionCode 67`) installed on `emulator-5554` and verified via `adb shell dumpsys package com.shackleton2030.game`.
