# ROUND 0.28.0 REPORT (versionCode 81) — MISSION SELECT, UPDATED ALL AROUND

- **Version / Build:** `0.28.0` / `versionCode 81` (`game/export_presets.cfg`, installed & verified on `emulator-5554`)
- **Code Commit:** `307fafa` (`master -> main`)
- **Test Scope:** `GdUnit4` + `S12` + `S12b` + `S13` + `s18_menu.py` (`S6` **DEFERRED**)

---

## Part 1 — VisorKit Monochrome Restyle (`beat_panel.gd`, `mission_select.gd`)
- Added `"visorkit"` dialect in `game/scripts/beat_panel.gd`: off-black glass (`Color(0.055, 0.059, 0.067, 0.90)`), neutral borders (`Color(0.32, 0.34, 0.38)`), white/off-white primary & text, amber (`Color(0.96, 0.65, 0.14)`) for parked notice only — **zero blue** anywhere on the panel, floor disc (`Color(0.050, 0.053, 0.058)`), or background (`Color(0.012, 0.013, 0.015)`).
- Removed the illegible top-right status badge (`LOCAL MODE`) and `[ EXPAND ]` button (`badge = ""`, `hide_fs_btn = true`). The 1:22 rotating HLS model remains unchanged.
- Prevented `main.gd` from opening `MissionSelectPanel` inside `MenuOverlay` on background/parked clicks (`mission_select_panel` added alongside `hatch_locked_panel`).

## Part 2 — Content, Sequential Numbering, Parked Demotion & Input Line (`mission_select.gd`, `main.gd`)
1. **Primary Front Door:** `1 · NEW GAME · HLS SHACKLETON (CABIN → DESCENT → SURFACE)` (`primary = true`, solid off-white fill, dark text, full width `908 x 86` at top).
2. **Direct Entries (play order):**
   - `2 · HLS CABIN` (`cabin`, `KEY_2`)
   - `3 · POWERED DESCENT` (`descent`, `KEY_3`)
   - `4 · SURFACE / EVA` (`surface`, `KEY_4`)
3. **Separated Parked Section (bottom, visibly disabled):**
   - Section divider `PARKED PROLOGUE — NOT IN THIS BUILD` at `y = 294`:
   - `5 · MISSION CONTROL` (`mission_control`, `KEY_5`, `disabled = true`)
   - `6 · ORION RIDE` (`beat4`, `KEY_6`, `disabled = true`)
   - `7 · TLI, COAST & TRANSFER` (`beat5`, `KEY_7`, `disabled = true`)
   - Clicking any parked entry keeps `active_mode == "mission_select"`, highlights that card in amber with `PARKED — NOT IN THIS BUILD`, and updates the bottom `NOTICE` box.
4. **Input & Footer:**
   - Input line: `SELECT WITH RAY + TRIGGER OR CLICK  ·  DESKTOP KEYS: 1 NEW GAME, 2–4 DIRECT`
   - Footer ledger: `DEPOT (SESSION) — SHIPMENT %d · WATER %.1f L · PROPELLANT %.1f KG` (monochrome VisorKit styling).
   - Updated `s12_visorkit.py`, `s12b_hud_follow.py`, and `s17_monitors.py` direct surface shortcut from `KEY_8` to `KEY_4` (`52`).

## Part 3 — Fit Every Display (`1:1` Square & `16:9`)
- Added `_fit_panel_to_view()` and `set_viewport_size(w, h)` to `MissionSelectScene` (`game/scripts/mission_select.gd`):
  - `fit_s = minf(1.0, minf(0.92 * vis_w / panel_w, 0.92 * vis_h / panel_h))`
  - At `1600x900`: `menu_fit_scale = 1.0000`, position `(-0.34, 1.72, -2.55)`, yaw `8°`.
  - At `900x900` (`aspect < 1.35`): centers panel at `(0.0, 1.72, -2.55)`, yaw `0°`, all 4 corners inside normalized square frustum `[(-0.787, 0.293), (-0.787, -0.493), (0.432, 0.293), (0.432, -0.493)]`.

---

## Verification & Regression Results

| Suite / Check | Result | Details |
| --- | --- | --- |
| GdUnit4 (`tests/`) | **PASS** (`8/8` suites, `14/14` cases) | `0 errors \| 0 failures \| 0 skipped` |
| `s18_menu.py` | **PASS** (`8/8`) | `1600x900` scale `1.0000`; `900x900` all 4 corners inside frustum; all 3 parked clicks blocked with notice; `NEW GAME` starts wake (`_wake_active=True`); `SURFACE / EVA` loads `surface` |
| `s12_visorkit.py` | **PASS** (`4/4`) | Airlock tile panel, O2 red vs coolant, driving primary chip |
| `s12b_hud_follow.py` | **PASS** (`3/3`) | Head follow `0.000 deg`, `LAMP` chip active toggle |
| `s13_human_float.py` | **PASS** (`6/6`) | Human mouse-only float, push-off, hatch-beats-rise |
| `s6_mining_loop.py` | **DEFERRED** | Skipped per 0.28.0 test scope |

### Screenshots (`evidence/0.28.0/`)
- `evidence/0.28.0/01_menu_1600x900.png`
- `evidence/0.28.0/02_menu_900x900.png`
- `evidence/0.28.0/03_parked_gate_notice.png`
- `evidence/0.28.0/04_new_game_highlighted.png`

---

## APK Install & Git Remote
- **APK (`emulator-5554`):** `Performing Streamed Install` / `Success`, `versionCode=81`, `versionName=0.28.0`, `lastUpdateTime=2026-12-31 16:07:42`.
- **`git ls-remote`:** Quoted in final delivery after report push.
