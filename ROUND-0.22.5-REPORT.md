# SHACKLETON 2030 — ROUND 0.22.5 (`versionCode 68`) REPORT

- **Build:** `0.22.5` (`versionCode 68`)
- **APK:** `game/build/shackleton-wave1.apk` — installed on `emulator-5554`, `dumpsys`-verified (`versionCode=68`, `versionName=0.22.5`)
- **Headless Editor Load:** `0` script errors (exit code `0`)
- **Regression Suite:** Layer 1 GdUnit4 `11/11` test cases (`6/6` suites) PASSED; Layer 2 MCP scenarios `S1`–`S7` ALL PASSED
- **origin/main:** `1ce91c8ece6ea70bb9d7d869020fb2b7752ce6b4` (code commit, verified via `git ls-remote https://github.com/mcpmessenger/shackleton-2030.git refs/heads/main`)

---

## Step 0 — Pre-Swap Recon Inventory

1. **Main Ship Node (`game/scripts/surface_scene.gd`):**
   - `_hls_main = SpacecraftModels.build_hls_starship(true, false)` named `"LandedHLS_Main"` under `_ship_root` (`HlsShipRoot`), originally at `Vector3(0.0, sample_terrain_y(0.0, 0.0) + 1.8, 0.0)`.
2. **`LowerHullDustBand` (`surface_scene.gd`):**
   - `MeshInstance3D` cylinder (`top_radius=4.56`, `bottom_radius=4.58`, `height=5.2`, `cast_shadow=OFF`) parented under `_hls_main`, using `_hull_dust_mat` whose alpha scales with `dust_pct` (`clampf(dust_pct / 100.0 * 0.55, 0.0, 0.55)`).
3. **Recursive Visual Layer (`surface_scene.gd`):**
   - `_set_layer_recursive(_hls_main, 4)` sets `VisualInstance3D.layers = 4` (layer 3 exterior/world camera mask).
4. **Interact Target (`surface_scene.gd`):**
   - `{"id": "legs", "kind": "stop", "pos": Vector3(5.6, 0.0, 4.8), "title": "INSPECT LANDING LEG", ...}` — adjacent to Leg 0 (`(6.37, 6.37)`), outside the `0.80 m` pad radius.
5. **Interior Visibility Gate (`surface_scene.gd`):**
   - `_hls_main.visible` was previously `false` on Decks `0, 1, 2` because the old `SpacecraftModels` cylinder had no window openings; updated to keep `_hls_main` visible on Deck `0` (`_player_deck == 0`) so `ViewportInner` and `Windows` serve as the float cabin's `+Z` wall.
6. **Cargo Ship (`surface_scene.gd`):**
   - `_hls_cargo = SpacecraftModels.build_hls_starship(true, false)` at `(-35.0, sample_terrain_y(-35.0, -195.0) + 1.8, -195.0)` rotated `32°` — untouched, out of scope.
7. **Old Float Cabin Walls (`game/scripts/cabin_builder.gd`):**
   - `HullShell` (`SEGMENTS = 24` curved wall panels), `PanoramicWindowBay` (3 panoramic bays on `-Z`), and `AftBulkheadPanel` (`Vector3(0.0, 1.95, 3.68)` on `+Z`).

---

## Stop & Fix History (Objective 2)

1. **Initial Stop (`_hls_main.position.y = terrain(0,0) + 1.8`):**
   - Because `hls_exterior.tscn` rest pads sit at `y = 0.0` (unlike the old builder whose legs extended `-1.8 m`), placing the package at `+1.8 m` caused Legs `0`, `1`, and `2` to hit the `2.5 m` extension clamp (`extensions=[2.5, 2.5, 2.5, 2.037]`, `errors_m=[0.2305, 0.7727, 0.6457, 0.0001]`) and pushed `ViewportInner` `1.8 m` above float cabin eye height.
   - Stopped and reported per Objective 2.
2. **Approved Continuation Fix:**
   - Placed `_hls_main.position = Vector3(0.0, sample_terrain_y(0.0, 0.0), 0.0)` (package instance only; cargo ship keeps `+1.8`).
   - Adjusted `LowerHullDustBand` local `y` from `2.8` to `4.2` (`y = 1.6..6.8 m` in ship space) so the `5.2 m` band sits flush over the engine skirt (`1.6..4.0 m`) and lower hull (`3.1..6.8 m`) without floating below the skirt.
   - Hidden package `Lights` node by default (`Lights.visible = false`; note: enabling the 3 shadowless package lights later adds ~3 light passes on the exterior layer).

---

## Objective 2 — Two-Pass Leg Terrain Fit

| Leg | Foot World `(x, z)` | `sample_terrain_y` (m) | Foot World `y` (m) | Extension (`0..2.5` m) | Final Error (m) | Status |
|---|---|---|---|---|---|---|
| Leg 0 (`+X, +Z`) | `(6.367, 6.367)` | `-0.6143` | `-0.6136` | `0.6851` | `+0.0007` | PASS |
| Leg 1 (`+X, -Z`) | `(6.552, -6.552)` | `-1.1442` | `-1.1401` | `1.2731` | `+0.0041` | PASS |
| Leg 2 (`-X, -Z`) | `(-6.508, -6.508)` | `-1.0173` | `-1.0144` | `1.1327` | `+0.0030` | PASS |
| Leg 3 (`-X, +Z`) | `(-6.160, 6.160)` | `-0.0221` | `-0.0221` | `0.0246` | `+0.0000` | PASS |

- **Touchdown Leg Fit (end of full `NEW GAME` descent):** `extensions=[0.6851, 1.2731, 1.1327, 0.0246]`, `errors_m=[0.0007, 0.0041, 0.0030, 0.0000]`.
- **Pad Close-Ups:** `evidence/0.22.5/leg0_pad.png`, `evidence/0.22.5/leg2_pad.png`.

---

## Objective 3 — Float Cabin Windows & Sightlines

- Added `CabinBuilder.use_exterior_viewport_wall = true` for `FloatCabin`:
  - Removed the 3 `-Z` `PanoramicWindowBay` bays/mullions (replaced with solid curved wall panels).
  - Removed `AftBulkheadPanel` on `+Z` and replaced `+Z` full-height wall panels (`abs(ang) > 135°`) with skirt/header framing only around `ViewportInner` (`y = 41.50..43.40`).
- **Screenshot Trio:**
  - Cabin center (`+Z` 10-window band): `evidence/0.22.5/cabin_center_windows.png`
  - Exterior hull band: `evidence/0.22.5/exterior_windows.png`
  - Belted seat sightline: `evidence/0.22.5/belted_seat_view.png`

---

## Objective 4 — Fit Checks Around the Ship

- **Elevator Clearance (`ELEVATOR_Z = 5.4`):** Car rides along the `+Z` package rail with zero leg intersection — `evidence/0.22.5/elev_top.png`, `evidence/0.22.5/elev_bottom.png`.
- **Footprint Clearance:** Feet at `(±6.16..6.55, ±6.16..6.55)` clear all gameplay props and interact rings (`evidence/0.22.5/footprint_check.png`).
- **`INSPECT LANDING LEG`:** Triggered cleanly at `(5.6, 0.0, 4.8)` via `KEY_F` targeting Leg 0.
- **Full Descent Touchdown:** Verified via `KEY_0` -> `begin_cabin_descent` -> `LANDED` with legs fitted at touchdown.

---

## Regression & Build Verification

- **Headless Editor Load:** `Godot_v4.8-stable_win64_console.exe --headless --path game --editor --quit` -> exit code `0`, `0` script errors.
- **Layer 1 (GdUnit4):** `addons\gdUnit4\runtest.cmd -a tests -c` -> `6/6` suites, `11/11` test cases PASSED.
- **Layer 2 (MCP Scenarios):** `s1_belt_chain.py` through `s7_ground_truth.py` -> ALL PASSED (exit code `0`).
- **APK Install:** `shackleton-wave1.apk` (`0.22.5` / `versionCode 68`) installed on `emulator-5554` and `dumpsys`-verified.
- **Visual Gate:** Will's emulator walk-around is the final visual gate.
