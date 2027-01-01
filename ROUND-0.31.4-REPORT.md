# SHACKLETON 2030 — ROUND 0.31.4 / vc95 REPORT

**Base:** `0.31.3/vc94` (`d4d4280`)
**Version:** `0.31.4` / `versionCode 95`
**Test Scope:** `GdUnit4` + `S14` (extended). `S6` **DEFERRED** (no loop mechanics or movement numbers changed).

## Root Cause & Reproduction
In `game/scripts/surface_scene.gd`, `fall_recovery` (`if player_pos.y < ground_y - 4.0: respawn_at_airlock("fall_recovery")`) ran **before** `if _airborne:`. When flying horizontally over rising lunar terrain/slopes where `ground_y - player_pos.y > 4.0`, `fall_recovery` fired mid-flight or at touchdown even on soft trajectories, silently teleporting the player back to the airlock (`_on_airlock_deck = true`). In addition, unbraked falls above ~7.7 m exceed `JETPACK_HARD_LAND_MAX = 5.0` m/s (`jetpack_crash`), and `_refresh_hud()` previously prioritized nearby interact prompts (`ctx`, e.g. `CLIMB UP — DECK 1 BERTHS` at `CABIN_BAY_POS`) ahead of `_refusal_hint`, hiding any respawn reason.
- **Soft landing reproduction (`S14.2`):** flying forward (`KEY_W` 0.8 s) and pulsing `JET` to brake softly touched down at `pos=[0.0, 1.222, 23.701]`, `disp=5.70m`, `_airborne=False`, `_on_airlock_deck=False` (no respawn).
- **Hard landing reproduction (`S14.5`):** `agl_peak=22.21m` unbraked fall triggered `jetpack_crash` respawn (`deck=2`, `prop=100.0`) with `PromptPill` reading `'CRASH LANDING — SUIT RESET TO AIRLOCK'`.

## Fix (`game/scripts/surface_scene.gd`)
1. Guarded `fall_recovery` with `if not _airborne and player_pos.y < ground_y - 4.0:` so airborne flight over rising terrain never triggers `fall_recovery`.
2. While `_airborne`, if `player_pos.y <= ground_y and _hop_vel_y > 0.0`, clamp `player_pos.y = ground_y`; otherwise evaluate landing impact using vertical speed `impact_v = absf(_hop_vel_y)` (`<= 5.0` m/s stays at landing site, `> 5.0` m/s respawns).
3. In `respawn_at_airlock(reason)`, when `reason != "spawn"`, display a 4.0 s HUD reason banner via `_show_refusal_hint(banner, 4.0)` (`"CRASH LANDING — SUIT RESET TO AIRLOCK"` for `"jetpack_crash"`, `"OUT OF BOUNDS — SUIT RESET TO AIRLOCK"` for `"out_of_bounds"`, `"FALL RECOVERY — SUIT RESET TO AIRLOCK"` for `"fall_recovery"`).
4. In `_refresh_hud()`, prioritized `elif not _refusal_hint.is_empty() and _refusal_timer > 0.0:` before `elif not ctx.is_empty():` so the respawn banner remains visible at `CABIN_BAY_POS`.

## Disclosed Test Edits (`game/tests/scenarios/s14_jetpack.py`)
- Updated `KEY_8` (`56`) -> `KEY_4` (`52`) for the `0.28.0` Mission Select numbering.
- Extended `S14.2` (`soft_landing_no_respawn`) to fly forward (`KEY_W` 0.8 s), pulse `JET` to brake softly, capture `evidence/0.31.4/01_soft_landing_site.png`, and assert `(not _on_airlock_deck) and disp_m >= 1.0`.
- Extended `S14.5` (`high_fall_crash_respawn`) to assert `"CRASH LANDING" in pill_txt`.

## Verification Results
- **S14 (`python -u game/tests/scenarios/s14_jetpack.py`):** **6/6 passed**
  - `S14.0`: menu -> surface ready
  - `S14.1`: `dy=+3.60m, prop 100.0->96.2`
  - `S14.2`: `_airborne=False, _on_airlock_deck=False, disp=5.70m, pos=[0.0, 1.222, 23.701]`
  - `S14.3`: `prop=29.32`, amber state
  - `S14.4`: `prop 29.3->45.6`
  - `S14.5`: `agl_peak=22.21m, deck=2, prop=100.0, pill='CRASH LANDING — SUIT RESET TO AIRLOCK'`
- **GdUnit4 (`.\addons\gdUnit4\runtest.cmd -a tests -c`):** **8/8 suites, 14/14 test cases passed**, `0 errors | 0 failures`, `Exit code: 0`.
- **S6:** **DEFERRED** (no loop mechanics or movement numbers changed).
- **Evidence screenshot:** `evidence/0.31.4/01_soft_landing_site.png` (visually verified: `ALT 0.0 M`, `PROP 95%`, standing on lunar terrain).
- **APK Export (`0.31.4 / vc95`):** `game/build/shackleton-wave1.apk` exported cleanly (`Exit code: 0`). Note: `emulator-5554` was not attached (`adb devices` empty) at install time.

## Git Remote
```
0420011190ef24483091b136d759d04430dd107e	refs/heads/main
```
(Updated with this report in the follow-up commit.)
