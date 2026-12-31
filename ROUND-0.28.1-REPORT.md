# ROUND 0.28.1 REPORT (versionCode 82) — REAL HLS EXTERIOR ON MISSION SELECT

- **Version / Build:** `0.28.1` / `versionCode 82` (`game/export_presets.cfg`, installed & verified on `emulator-5554`)
- **Code Commit:** `6725fc1` (`master -> main`)
- **Test Scope:** `GdUnit4` + `S18` (`S6` **DEFERRED**)

---

## Native Bounds & Scale Applied (`game/scripts/mission_select.gd`)
- **Removed:** `SpacecraftModels.build_hls_starship(true, false)` procedural placeholder from `MissionSelectScene.build()`.
- **Instanced:** `res://hls_exterior/hls_exterior.tscn` (package files unmodified; `Lights` node hidden to match surface ship).
- **Native Bounds (`res://hls_exterior/hls_exterior.tscn`):**
  - `pos = (-7.2832, 0.0, -7.2832)`
  - `size = (14.5664, 50.0, 14.5664)`
  - `end = (7.2832, 50.0, 7.2832)`
- **Uniform Scale Applied:** `0.04376` (`Vector3(0.04376, 0.04376, 0.04376)` -> `2.188 m` height, matching `52.1 m * 0.042 = 2.1882 m` of the old outline).
- **Placement:** `Vector3(1.58, 0.0, -2.55)` — base pads seated flush on the `y = 0.0` pedestal disc, rotating at `0.25 rad/s`.
- **900x900 Clearance:** In `MissionSelectScene._fit_panel_to_view()`, square/narrow viewports (`aspect < 1.35`) cap `menu_fit_scale` at `0.88` at `x = -0.18` so the VisorKit menu panel stays completely clear of the wider `14.57 m` leg footprint at `900x900` as well as `1600x900`.

---

## Verification & Regression Results

| Suite / Check | Result | Details |
| --- | --- | --- |
| GdUnit4 (`tests/`) | **PASS** (`8/8` suites, `14/14` cases) | `0 errors \| 0 failures \| 0 skipped` |
| `s18_menu.py` | **PASS** (`8/8`) | `1600x900` scale `1.0000`; `900x900` scale `0.8800`, all 4 corners inside `[(-0.797, 0.246), (-0.797, -0.446), (0.276, 0.246), (0.276, -0.446)]`; all 3 parked clicks blocked; `NEW GAME` starts wake; `SURFACE / EVA` loads `surface` |
| `s6_mining_loop.py` | **DEFERRED** | Skipped per 0.28.1 test scope |

### Screenshots (`evidence/0.28.1/`)
- `evidence/0.28.1/01_menu_1600x900.png`
- `evidence/0.28.1/02_menu_900x900.png`

---

## APK Install & Git Remote
- **APK (`emulator-5554`):** `Performing Streamed Install` / `Success`, `versionCode=82`, `versionName=0.28.1`, `lastUpdateTime=2026-12-31 16:14:58`.
- **`git ls-remote`:** Quoted in final delivery after report push.
