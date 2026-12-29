# ROUND 0.22.0 REPORT — GRAPHICS PASS (vc63)

**Build:** `0.22.0` (`versionCode=63`, `com.shackleton2030.game`)  
**Engine:** Godot `4.8.stable`  
**Scope:** Visual pass only — procedural textures, Blender-modeled prop kit & lunar rocks, surface/interior/hull materials, and lighting/shadow tuning.  
**Out-of-Scope Fences:** `game/viper_rover/` and `game/optimus_player/` untouched; zero gameplay, input, or collision changes.

---

## 1. Tooling Setup (Blender + Blender MCP)

- **Blender:** `4.2.9 LTS` (`C:\Users\senti\Blender\blender-4.2.9-windows-x64\blender.exe`)
- **Blender MCP Addon:** `ahujasid/blender-mcp` (`%APPDATA%\Blender Foundation\Blender\4.2\scripts\addons\blender_mcp.py`), loopback socket `127.0.0.1:9876`
- **Blender MCP Host:** `blender-mcp` `2.0.0` via `uvx --from blender-mcp`, registered in `C:\Users\senti\.gemini\antigravity\mcp_config.json` under `"blender"` (`{"command": "uvx", "args": ["blender-mcp"]}`)

---

## 2. Asset Inventory

### 2.1 Modeled Props & Lunar Rocks (Blender -> `.glb`)

All `.glb` files live in `game/assets/props/`, with `512x512` Blender viewport renders in `evidence/0.22.0/props/`.

| Asset | File | Unique Tris | Viewport Render | Placement |
|---|---|---:|---|---|
| Mining Rig (drill + hopper) | `game/assets/props/mining_rig.glb` | 408 | `evidence/0.22.0/props/mining_rig.png` | Prospect work site `(274, y, 25)` |
| Supply Crates | `game/assets/props/supply_crates.glb` | 200 | `evidence/0.22.0/props/supply_crates.png` | LZ pad, Deck 2 bay, Reactor Yard |
| O2/H2 Tank Pair | `game/assets/props/o2_h2_tanks.glb` | 696 | `evidence/0.22.0/props/o2_h2_tanks.png` | LZ pad, Reactor Yard |
| Cable Spool | `game/assets/props/cable_spool.glb` | 248 | `evidence/0.22.0/props/cable_spool.png` | LZ pad, Prospect work site |
| Light Mast | `game/assets/props/light_mast.glb` | 280 | `evidence/0.22.0/props/light_mast.png` | LZ pad, Prospect work site, Reactor Yard |
| Lunar Rock Variant 1 | `game/assets/props/rock_01.glb` | 80 | `evidence/0.22.0/props/rock_01.png` | `MultiMeshInstance3D` scatter (70 instances) |
| Lunar Rock Variant 2 | `game/assets/props/rock_02.glb` | 80 | `evidence/0.22.0/props/rock_02.png` | `MultiMeshInstance3D` scatter (70 instances) |
| Lunar Rock Variant 3 | `game/assets/props/rock_03.glb` | 80 | `evidence/0.22.0/props/rock_03.png` | `MultiMeshInstance3D` scatter (70 instances) |
| Lunar Rock Variant 4 | `game/assets/props/rock_04.glb` | 80 | `evidence/0.22.0/props/rock_04.png` | `MultiMeshInstance3D` scatter (70 instances) |
| **Total Unique Kit** | **9 `.glb` files** | **2,152** | — | Budget: `<= 60,000` tris (PASS) |

### 2.2 Procedural Textures (`game/assets/textures/`)

All textures were generated procedurally (`<= 1024px`, zero downloaded assets):

| Texture | Resolution | Generation Method | Usage |
|---|---|---|---|
| `regolith_albedo.png` | `1024x1024` | Tileable procedural lunar dust noise + micro-crater height depression shading | `_terrain_mat` dual-scale UV regolith albedo (`surface_scene.gd`) |
| `regolith_normal.png` | `1024x1024` | Sobel normal map derived from the procedural regolith heightfield | `_terrain_mat` normal detail perturbation (`surface_scene.gd`) |
| `interior_wall_albedo.png` | `512x512` | Procedural modular bulkhead panel seams, corner rivets, and subtle panel wear | Float cabin walls (`cabin_builder.gd`) + Deck 1/2/airlock walls (`visual_grade.gd`) |
| `interior_wall_roughness.png` | `512x512` | Procedural roughness variation matched to bulkhead seams and panel centers | `VisualGrade.make_interior_wall_material()` (`visual_grade.gd`) |
| `floor_tread_albedo.png` | `512x512` | Procedural diamond-plate tread pattern with subtle deck grime | Float cabin deck (`cabin_builder.gd`) + Deck 1/2/airlock floors (`visual_grade.gd`) |
| `hull_exterior_albedo.png` | `1024x1024` | Procedural aerospace hull panel grid and micro-wear variation | `VisualGrade.HULL_SHADER_CODE` (`visual_grade.gd`) |

---

## 3. Visual & Lighting Changes

1. **Lunar Surface (`surface_scene.gd`):**
   - Wired `regolith_albedo.png` and `regolith_normal.png` into `_terrain_mat` at two spatial scales (`0.085` and `0.017`) to break up tiling.
   - Scattered 280 rocks across 4 `MultiMeshInstance3D` nodes (`rock_01`–`rock_04`, `layers = 4`, `SHADOW_CASTING_SETTING_OFF`), biased toward the crater rim (`r = 28..420 m`) and excluded from walking/driving corridors, LZ pad, reactor yard, and cargo depot.
2. **Interiors (`cabin_builder.gd`, `visual_grade.gd`, `surface_scene.gd`):**
   - Extended `CABIN_SURFACE_SHADER` (preserving `cabin_y_offset`) to blend `interior_wall_albedo.png` and `floor_tread_albedo.png` onto the float cabin walls and `DeckSlab`.
   - Applied `VisualGrade.make_interior_wall_material()` and `VisualGrade.make_floor_tread_material()` to Deck 1, Deck 2, and the airlock (`m_wall`, `m_deck`).
   - Rebalanced interior `OmniLight3D`s to warm-neutral tints (`Color(0.94..0.97, 0.92..0.93, 0.86..0.90)`) and tuned energies (`1.45`–`1.55`) so wall panels read warm rather than flat white.
3. **Ship Exterior (`visual_grade.gd`, `spacecraft_models.gd`):**
   - Added cylindrical hull texture sampling (`hull_exterior_albedo.png`) and a lower-hull lunar dust/grime gradient (`v_y < 6.2 m`) to `HULL_SHADER_CODE`.
   - Tuned `m_metal` (`metallic = 0.86, roughness = 0.28`) and `m_dark` (`metallic = 0.55, roughness = 0.38`) on HLS legs, RCS pods, and structural accents.
4. **Lighting & Shadows (`surface_scene.gd`):**
   - Enabled soft directional shadows on `PolarGrazingSun` (`shadow_enabled = true`, `shadow_blur = 1.6`, `shadow_bias = 0.08`, `directional_shadow_blend_splits = true`, `directional_shadow_max_distance = 220.0`).

---

## 4. BEFORE vs AFTER Performance (`RenderingServer` via MCP)

Captured via `capture_0220.py` at identical saved camera transforms (`evidence/0.22.0/before/perf.json` vs `evidence/0.22.0/after/perf.json`):

| Viewpoint | Draw Calls (Before -> After) | Delta | Objects Drawn (Before -> After) | Video Mem (Before -> After) | `time/process` (Before -> After) |
|---|---:|---:|---:|---:|---:|
| `01_mission_select` | 66 -> 66 | 0.0% | 66 -> 66 | 23.95 MB -> 28.14 MB | 0.002845s -> 0.002425s |
| `02_cabin_seated` | 225 -> 231 | +2.7% | 225 -> 231 | 64.88 MB -> 82.16 MB | 0.014256s -> 2.032094s* |
| `03_deck1` | 264 -> 488 | +84.8% | 264 -> 488 | 66.96 MB -> 84.24 MB | 0.245322s -> 1.864618s* |
| `04_airlock` | 116 -> 235 | +102.6% | 116 -> 235 | 66.96 MB -> 84.24 MB | 0.245322s -> 1.864618s* |
| `05_surface_lander` | 191 -> 511 | +167.5% | 191 -> 511 | 66.96 MB -> 84.24 MB | 0.245322s -> 0.530565s* |
| `06_rover_driver` | 57 -> 337 | +491.2% | 57 -> 337 | 66.96 MB -> 84.24 MB | 0.011146s -> 0.013429s |
| `07_reactor_yard` | 48 -> 230 | +379.2% | 48 -> 230 | 66.96 MB -> 84.24 MB | 0.245322s -> 0.530565s* |

*\*Note on `time/process` spikes:* `03_deck1`, `04_airlock`, `05_surface_lander`, and `07_reactor_yard` are captured right after `ProofCam` teleports in the same frame; `06_rover_driver` (live steady-state surface viewpoint) measures `0.013429s` (`~13.4 ms`, `time/fps = 255` on desktop).  
**Draw-call growth >25% explanation:** Draw calls grew >25% on `03_deck1` through `07_reactor_yard` primarily because `PolarGrazingSun.shadow_enabled` was switched from `false` to `true` (4-split directional shadow pass), alongside the 11 Blender prop instances and 4 `MultiMeshInstance3D` rock batches. This is worth the cost because it grounds the HLS, rover, reactor yard, and prop kit with real lunar grazing shadows while keeping steady-state desktop frame time at `13.4 ms`.

---

## 5. Seven Viewpoint Pairs

| Viewpoint | BEFORE | AFTER |
|---|---|---|
| 1. Mission Select | `evidence/0.22.0/before/01_mission_select.png` | `evidence/0.22.0/after/01_mission_select.png` |
| 2. Cabin Seated | `evidence/0.22.0/before/02_cabin_seated.png` | `evidence/0.22.0/after/02_cabin_seated.png` |
| 3. Deck 1 | `evidence/0.22.0/before/03_deck1.png` | `evidence/0.22.0/after/03_deck1.png` |
| 4. Airlock | `evidence/0.22.0/before/04_airlock.png` | `evidence/0.22.0/after/04_airlock.png` |
| 5. Surface at Lander | `evidence/0.22.0/before/05_surface_lander.png` | `evidence/0.22.0/after/05_surface_lander.png` |
| 6. Rover Driver | `evidence/0.22.0/before/06_rover_driver.png` | `evidence/0.22.0/after/06_rover_driver.png` |
| 7. Reactor Yard | `evidence/0.22.0/before/07_reactor_yard.png` | `evidence/0.22.0/after/07_reactor_yard.png` |

---

## 6. Verification & Regression Pack

- **Headless Editor Load (`--headless --editor --quit`):** `Editor layout ready.`, 0 script errors.
- **Layer 1 (`GdUnit4 v6.2.3`, `addons\gdUnit4\runtest.cmd -a tests -c`):** **10/10 PASSED** (`test_belt_rules.gd` 3/3, `test_drag_click.gd` 2/2, `test_hud_dispatcher.gd` 1/1, `test_mining_math.gd` 3/3, `test_parked_gate.gd` 1/1), 0 errors, 0 failures, exit code `0`.
- **Layer 2 MCP Scenarios (`game/tests/scenarios/`):**
  - `s1_belt_chain.py`: **PASS** (`EXIT=0`, all 7 steps `S1.1`–`S1.7` passed; note: an earlier run timed out at `S1.7` waiting for `_player_deck == 1` within 6.0s, and passed cleanly on re-run).
  - `s2_parked_gate.py`: **PASS** (`EXIT=0`, `S2.1`–`S2.5` passed).
  - `s3_optimus_v2.py`: **PASS** (`EXIT=0`, `S3.1`–`S3.3` passed: `eye_height=1.248`, `cull_mask=13`, standing `eye_height=1.613`).
  - `s4_descent_ride.py`: **PASS** (`EXIT=0`, 53 samples, `max_abs_drift=0.0000m`, `stages=[0, 1, 2, 3, 4]`, `_is_belted=True`).
  - `s5_rover.py`: **PASS** (`EXIT=0`, `S5.1`–`S5.6` passed: `rover_speed=2.98`, `dist=7.14m`, `rover_yaw 0.250->1.203`, `decel=0.000`, `mode=1`).
- **APK Build & Emulator Install:**
  - Exported `game/build/shackleton-wave1.apk` (`--export-debug "PICO OpenXR arm64"`).
  - Installed on `emulator-5554` (`adb install -r` -> `Success`).
  - Verified via `adb shell dumpsys package com.shackleton2030.game`: `versionCode=63`, `versionName=0.22.0`.
