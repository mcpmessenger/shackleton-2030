# ROUND 0.25.1 — HUD: HEAD-FOLLOW, READABILITY, HEADLAMP REPORT

- **Version:** `0.25.1` (`versionCode=77`)
- **Base:** `0.25.0` / `vc76` (`a43fd83`)
- **Headless Editor Load:** `0` errors (`exit code 0`)
- **APK Installed & Verified (`emulator-5554`):**
  - `versionCode=77 minSdk=24 targetSdk=36`
  - `versionName=0.25.1`
- **Code Commit `git ls-remote` (`refs/heads/main`):**
  `a7245912a608437da6d84d494e6d71e162198be8	refs/heads/main`

---

## 1. Part 1 — Head-Follow Parenting & XR Camera Sync

- `VisorHudPanel` (`UnitHudPanel`) remains parented to `_head_rig` (`EvaHeadRig`) at the visor offset `Vector3(0.0, 0.0, -0.94)`.
- In `SurfaceScene._update_head_rig()`, `panel.global_transform` is also synced every frame to `lamp_xform * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -0.94))`, where `lamp_xform` is `_cam_node.global_transform` when `_cam_node` (`XRCamera3D` / `MenuXRCamera`) is in the tree, falling back to `_head_rig.global_transform`.
- This preserves desktop `_head_rig` yaw/pitch follow while ensuring OpenXR HMD head rotations in `XRCamera3D` also carry the HUD and `TilePanel` seamlessly.

---

## 2. Part 2 — Readability Levers (As Built)

| Lever | Old Value | New Value | File |
| --- | --- | --- | --- |
| Quad scale (`panel_size`) | `Vector2(1.48, 0.8325)` | `Vector2(1.998, 1.123875)` (`1.35×`) | `game/scripts/visorkit/visor_hud_panel.gd` |
| `VisorTheme.GLASS` alpha | `0.80` | `0.90` (`Color(0.063, 0.067, 0.078, 0.90)`) | `game/scripts/visorkit/visor_theme.gd` |
| `StatusStrip` value font size | `23` | `26` | `game/scripts/visorkit/status_strip.gd` |

---

## 3. Part 3 — Headlamp Chip (`LAMP`)

- Added chip `{"id": "headlamp", "icon": "lamp", "label": "LAMP", "state": "active" if headlights_on else "idle"}` in `SurfaceScene._refresh_hud()`.
- Wired `"headlamp"` (alongside `"headlights"`) in `SurfaceScene._on_hud_button()` to `toggle_headlights()`.
- **Chip Order (rail folds past 4 keeping first 3 + `MENU`):**
  - **Surface / EVA & Ship (`_on_airlock_deck`):** `[SCAN, LAMP, HOP, MARK, MENU]` (`MARK` folds under `MENU`).
  - **Driving:** `[EXIT ROVER (primary), LAMP, SCAN, MARK, MENU]` (`MARK` folds under `MENU`).
  - **Elevator:** `[RESPAWN, LAMP, TALK, MENU]`.
  - **Zero-G Drift:** `[RISE, LAMP, SINK, TALK, MENU]`.
  - **Belted:** `[UNBUCKLE, TALK, MENU]`.

---

## 4. Test & Scenario Results

| Suite / Scenario | Result | Key Output |
| --- | --- | --- |
| **GdUnit4 (`addons\gdUnit4\runtest.cmd -a tests -c`)** | **PASSED (`8/8` suites, `14/14` cases)** | `0 errors \| 0 failures \| 0 skipped` |
| **Headless Editor Load (`--editor --quit`)** | **PASSED (`exit code 0`)** | `0` script errors |
| **`s12b_hud_follow.py`** | **PASSED (`3/3`)** | `S12b.2` `ang_pos60=0.000 deg`, `ang_neg60=0.000 deg`; `S12b.3` `lamp_on=True`, `headlamp` chip `state=active` |
| **`s12_visorkit.py`** | **PASSED (`4/4`)** | `S12.2` airlock `TilePanel` (`CYCLE AIRLOCK` primary), `S12.3` `o2=15.49%` red vs `ctx4=100.0%`, `S12.4` driving `[EXIT ROVER, LAMP, SCAN, MENU]` |
| **`s9_rover_exit.py`** | **PASSED (`7/7`)** | `S9.2` `driven=5.48m`, `S9.4–S9.6` ground clicks walk, `S9.7` body click reboards |
| **`s6_mining_loop.py`** | **PASSED (`7/7`)** | `S6.1–S6.7` full loop (`52.7kg` extracted, `water=28.6`, `o2=16.9`, `h2=2.1`, `shipments=1`, `depot_water_L=25`) |

---

## 5. Screenshots

- `evidence/0.25.1/01_hud_follow_yaw_pos60.png` — HUD centred in frame at `+60°` yaw (`0.000°` angular offset), `1.35×` scale, `[SCAN, LAMP, HOP, MENU]`
- `evidence/0.25.1/02_lamp_dark_active.png` — Dark shadow zone with `LAMP` chip clicked `active` and headlamp beam illuminating the regolith
