# ROUND 0.28.2 REPORT (versionCode 83) — ALTIMETER, NOT OXYGEN

- **Version / Build:** `0.28.2` / `versionCode 83` (`game/export_presets.cfg`, installed & verified on `emulator-5554`)
- **Code Commit:** `44740c5` (`master -> main`)
- **Test Scope:** `GdUnit4` + `S12` + `S12b` + `s19_altimeter.py` (`S6` **DEFERRED**)

---

## Where ALT Is Computed & Rendered
- **Computation (`game/scripts/surface_scene.gd` `get_player_agl_m()`):**
  ```gdscript
  func get_player_agl_m() -> float:
      var ground_y := sample_terrain_y(player_pos.x, player_pos.z)
      var world_y := player_pos.y
      if _on_airlock_deck and _ship_root != null:
          world_y += _ship_root.position.y
      return maxf(0.0, world_y - ground_y)
  ```
- **Slot 1 Registration (`game/scripts/visorkit/visor_hud_panel.gd`):**
  - Replaced `"o2"` with `strip.register_stat("alt", "hop", "ALT", "info")`.
- **Formatting & Bar Scale (`game/scripts/visorkit/status_strip.gd`, `visor_state.gd`, `surface_scene.gd`):**
  - Value formatted as `"%.1f M" % agl_m` (clamped at `>= 0.0`).
  - Segment bar mapped `0–50 m` (`clampf((agl_m / 50.0) * 100.0, 0.0, 100.0)`), stays full above `50 m` while the numeric readout carries exact altitude (e.g. `1040.8 M` in orbit).
  - `direction = "info"` always returns `VisorTheme.INK` (no amber/red warning zones).
  - Updated in `_refresh_hud()` (`5 Hz` baseline) and every frame (`60+ Hz`) in `_process(delta)` while `_airborne or mode == Mode.ELEVATOR`.
- **Fences Preserved:** Sim `o2_pct`, tank levels, electrolysis, processor console/readouts, `POWER`, `DUST`, and slot 4 (`CARGO` / `PROP` / `COOLANT`) are untouched.

---

## Verification & Regression Results

| Suite / Check | Result | Details |
| --- | --- | --- |
| GdUnit4 (`tests/`) | **PASS** (`8/8` suites, `14/14` cases) | `0 errors \| 0 failures \| 0 skipped` |
| `s19_altimeter.py` | **PASS** (`4/4`) | `S19.1 surface_alt_zero` (`agl=0.00m, bar_pct=0`); `S19.2 jetpack_alt_tracks_height` (`true_agl=11.95m, hud_m=11.93m, apex=11.16m`); `S19.3 elevator_ride_alt_drop` (`top=34.7m, bot=0.1m, drop=34.6m`) |
| `s12_visorkit.py` | **PASS** (`4/4`) | Airlock tile panel, `power_low_red_coolant_independent`, driving primary chip |
| `s12b_hud_follow.py` | **PASS** (`3/3`) | Head follow `0.000 deg`, `LAMP` chip active toggle |
| `s6_mining_loop.py` | **DEFERRED** | Skipped per 0.28.2 test scope |

### Screenshots (`evidence/0.28.2/`)
- `evidence/0.28.2/01_surface_alt_zero.png`
- `evidence/0.28.2/02_mid_jetpack_double_digit_alt.png`

---

## APK Install & Git Remote
- **APK (`emulator-5554`):** `Performing Streamed Install` / `Success`, `versionCode=83`, `versionName=0.28.2`, `lastUpdateTime=2026-12-31 18:56:27`.
- **`git ls-remote`:** Quoted in final delivery after report push.
