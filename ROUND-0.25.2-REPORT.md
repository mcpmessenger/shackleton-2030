# ROUND 0.25.2 — FLOAT: THE HUMAN PATH + HATCH WART REPORT

- **Version:** `0.25.2` (`versionCode=78`)
- **Base:** `0.25.1` / `vc77` (`35adc7b`)
- **Headless Editor Load:** `0` errors (`exit code 0`)
- **APK Installed & Verified (`emulator-5554`):**
  - `versionCode=78 minSdk=24 targetSdk=36`
  - `versionName=0.25.2`
- **Code Commit `git ls-remote` (`refs/heads/main`):**
  `99389d70ed34ff6a1728b8269b9a049a27a6ad35	refs/heads/main`

---

## 1. Part 0 — Human-Path Float Diagnosis (Before Float Edits)

Running `game/tests/scenarios/s13_human_float.py` (cold start from `mission_select`, mouse clicks only, real wake + click-to-take-control + UV `UNBUCKLE` click, no harness shortcuts) produced:

```text
[S13_STATE:after_new_game] mode=1 stage=1 _is_belted=True _on_airlock_deck=True _player_deck=0 is_zero_g_drift=False y=40.800 pos=(-1.72,40.80,1.29)
[S13_STATE:after_wake_click] mode=1 stage=1 _is_belted=True _on_airlock_deck=True _player_deck=0 is_zero_g_drift=False y=40.800 pos=(-1.72,40.80,1.29)
[PASS] S13.2 unbuckle_chip_visible — pt=[725.209228515625, 525.923278808594]
[S13_STATE:after_unbuckle] mode=1 stage=1 _is_belted=False _on_airlock_deck=True _player_deck=0 is_zero_g_drift=True y=41.350 pos=(-1.15,41.35,1.10)
[S13_STATE:after_floor_click] mode=1 stage=1 _is_belted=False _on_airlock_deck=True _player_deck=0 is_zero_g_drift=True y=41.123 pos=(-0.93,41.12,0.77)
[PASS] S13.3 rise_chip_visible — pt=[725.824768066406, 527.0703125]
[S13_STATE:after_rise] mode=1 stage=1 _is_belted=False _on_airlock_deck=True _player_deck=0 is_zero_g_drift=True y=41.586 pos=(-0.42,41.59,-0.00)
```

- **Named Broken Link — `(d) other` (zero push-off on unbuckle + flat-plane click-move):**
  1. `unbuckle_cabin_seat()` placed the player at `y=41.150` with `player_vel = Vector3.ZERO` — with zero input there was no push-off impulse, leaving the player motionless.
  2. In `is_zero_g_drift()`, `_try_ground_click_move()` projected clicks onto `FLOAT_CABIN_Y` (`40.80`), `_gather_move_input()` computed 2D `delta_xz` only, and `_tick_walking()` moved along camera `fwd_3d` rather than toward `_click_move_target` in 3D — so a floor click moved virtually flat (`y=41.150 -> 41.123`).

---

## 2. Part 1 — Float Fixes

- **Push-off Impulse (`surface_scene.gd` `unbuckle_cabin_seat()`):** Sets `player_vel = Vector3(0.0, 0.25, 0.0)` when `is_zero_g_drift()` is true, so unbuckling visibly lifts the player into a gentle hover (`41.15 -> 41.35 m` with zero input).
- **3D Click-Drift (`surface_scene.gd` `_try_ground_click_move()`, `_gather_move_input(manual_only)`, `_tick_walking()`):**
  - `_try_ground_click_move()` allows clicking anywhere in the cabin in `is_zero_g_drift()` (converting `p.y - ship_y` into player coordinates clamped to `[FLOAT_CABIN_Y + 0.35, FLOAT_CABIN_Y + 4.20 - 0.45]`).
  - `_tick_walking()` steers `wish_3d = (_click_move_target - player_pos).normalized()` when `_click_move_active` is active and no manual WASD/stick/RISE/SINK input is held.

---

## 3. Part 2 — Hatch / `RISE` Overlap Mechanism

- **Mechanism Chosen — Raycast Priority (`is_ray_on_float_hatch` in `surface_scene.gd` + monitor skip in `main.gd`):**
  - Added `SurfaceScene.is_ray_on_float_hatch(ray_orig, ray_dir)` testing the `FloatFloorHatchTransit` AABB (`6.0 m` max range) when in `Mode.WALKING`, `_on_airlock_deck`, `_player_deck == 0`, `not _is_belted`.
  - In `main.gd`, when `is_ray_on_float_hatch(ray_orig, ray_dir)` is true and `tile_panel` is not open, the `VisorHudPanel` monitor is skipped in ray selection so `handle_world_tap` (and the hatch transit) always wins over `ChipRail` (`RISE`) and `set_hud_hold("")` clears any hold.
- **Restored S6 Click Path:** `game/tests/scenarios/s6_mining_loop.py` `S6.1` was restored from `KEY_F` back to centered `FloatFloorHatchTransit` click activation.

---

## 4. Part 3 — Housekeeping

- Committed `game/crew/PROMPT-original-v1.md` and `game/crew/PROMPT-v3-detail-pass.md`.

---

## 5. Test Scope & Results

| Suite / Scenario | Result | Key Output |
| --- | --- | --- |
| **GdUnit4 (`addons\gdUnit4\runtest.cmd -a tests -c`)** | **PASSED (`8/8` suites, `14/14` cases)** | `0 errors \| 0 failures \| 0 skipped` |
| **Headless Editor Load (`--editor --quit`)** | **PASSED (`exit code 0`)** | `0` script errors |
| **`s13_human_float.py`** | **PASSED (`6/6`)** | `S13.2b` `y=41.351` (`>41.22m`); `S13.4` `dy_rise=0.747m`, `floor_3d=(dxz=1.454m, dy=-0.175m)`; `S13.5` `deck=1, _hud_drive_held=''` |
| **`s8b_float_landed.py`** | **PASSED (`3/3`)** | `S8b.1` `is_zero_g_drift=True`, `S8b.2` `dy=+0.84m`, `S8b.3` `dy=-0.63m` |
| **`s9_rover_exit.py`** | **PASSED (`7/7`)** | `S9.2` `driven=5.48m`, `S9.4–S9.6` ground clicks walk, `S9.7` body click reboards |
| **`s12_visorkit.py`** | **PASSED (`4/4`)** | `S12.2` airlock `TilePanel`, `S12.3` `o2` vs `ctx4`, `S12.4` driving chips |
| **`s12b_hud_follow.py`** | **PASSED (`3/3`)** | `S12b.2` `ang_pos60=0.000 deg`, `ang_neg60=0.000 deg`; `S12b.3` `lamp_on=True` |
| **`s6_mining_loop.py`** | **DEFERRED** | Restored `S6.1` click path; not run per round test scope |

---

## 6. Screenshots

- `evidence/0.25.2/01_unbuckled_hover.png` — Unbuckled push-off hover in the float cabin (`y=41.351 m`) after real wake + UV `UNBUCKLE` click
- `evidence/0.25.2/02_mid_drift.png` — Mid-drift elevated near the cabin ceiling (`y=42.098 m`) with `RISE` chip active
