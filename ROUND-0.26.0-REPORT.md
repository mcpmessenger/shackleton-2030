# ROUND 0.26.0 — EVA JETPACK REPORT

- **Version:** `0.26.0` (`versionCode=79`)
- **Base:** `0.25.2` / `vc78` (`c37a9d2`)
- **Headless Editor Load:** `0` errors (`exit code 0`)
- **APK Installed & Verified (`emulator-5554`):**
  - `versionCode=79 minSdk=24 targetSdk=36`
  - `versionName=0.26.0`
- **Code Commit `git ls-remote` (`refs/heads/main`):**
  `b5581c49ebe2c44582a9f2fb55f1bd4bd7dce59e	refs/heads/main`

---

## 1. Constants & Physics (As Built in `game/scripts/surface_scene.gd`)

| Constant | Value | Purpose |
| --- | --- | --- |
| `LUNAR_GRAVITY` | `1.62` | Lunar gravity (`m/s²`) |
| `JETPACK_ACCEL` | `4.9` | Upward thrust acceleration (`m/s²`), scaled by cargo (`1.0 - 0.30 * cargo/200`, floor `0.70`) |
| `JETPACK_MAX_V` | `7.0` | Vertical speed clamp (`±7.0 m/s`) |
| `JETPACK_CEIL_M` | `40.0` | Soft ceiling AGL (`m`), fading thrust to hover between `34 m` and `40 m` |
| `JETPACK_BURN_RATE` | `3.0` | Propellant burn rate (`propellant/s`) |
| `JETPACK_REFILL_RATE` | `20.0` | Refill rate (`propellant/s`) when within `6.0 m` of airlock exterior or rover |
| `JETPACK_REFILL_RADIUS` | `6.0` | Refill proximity radius (`m`) |
| `JETPACK_TILT_DEG` | `20.0` | Max thrust vector tilt (`°`) toward move input |
| `JETPACK_SOFT_LAND_MAX` | `2.5` | Soft landing threshold (`<= 2.5 m/s`) |
| `JETPACK_HARD_LAND_MAX` | `5.0` | Hard landing threshold (`2.5–5.0 m/s`, `0.8 s` recovery); `> 5.0 m/s` triggers `respawn_at_airlock("jetpack_crash")` |
| `JETPACK_HARD_RECOVER_S` | `0.8` | Hard landing recovery duration (`s`) |

- **Controls & HUD:** Registered `"jet_thrust"`, added held chip `{"id": "jetpack", "icon": "hop", "label": "JET"}` at position 2 of surface EVA (`[SCAN, JET, LAMP, HOP, MARK, MENU]`), bound Space hold and XR right trigger hold, and switched surface EVA `StatusStrip` slot 4 (`ctx4`) to `PROP` (`jetpack_propellant`).
- **Feedback:** Reuses `_spawn_hop_dust()` (`CPUParticles3D`) every `0.12 s` when thrusting within `5.0 m` AGL, plus `SurfaceAudio.set_jetpack_active()` on the `Conduction` bus (`52 Hz / 104 Hz` `2.0 s` steady thruster rumble).
- **Float Cabin Hatch Zone Adjustment:** Expanded `_float_hatch_ctrl` vertical trigger (`zone_center=(0, -0.5, -0.55)`, `zone_size=(3.2, 5.8, 3.6)`) so `S13.5` / `S6.1` unbuckle push-off hover stays within the hatch zone during door opening.

---

## 2. `s14_jetpack.py` Step Log

```text
[PASS] S14.0 launch_game — bridge_ready=True
[PASS] S14.1 jet_chip_rise_and_burn — dy=+3.52m, prop 100.0->96.2
[PASS] S14.2 soft_landing_no_respawn — _airborne=False, _on_airlock_deck=False
[PASS] S14.3 prop_under_30_amber — prop=29.80, ctx4_col={'__type__': 'Color', 'a': 1, 'b': 0.330000013113022, 'g': 0.705999970436096, 'r': 1}
[PASS] S14.4 refill_near_airlock — prop 29.8->100.0
[PASS] S14.5 high_fall_crash_respawn — agl_peak=22.13m, deck=2, prop=100.0
```

---

## 3. Regression Results

| Suite / Scenario | Result | Key Output |
| --- | --- | --- |
| **GdUnit4 (`addons\gdUnit4\runtest.cmd -a tests -c`)** | **PASSED (`8/8` suites, `14/14` cases)** | `0 errors \| 0 failures \| 0 skipped` |
| **Headless Editor Load (`--editor --quit`)** | **PASSED (`exit code 0`)** | `0` script errors |
| **`s14_jetpack.py`** | **PASSED (`6/6`)** | Rise `+3.52m`, soft land, `PROP 29.80` amber, refill `29.8->100.0`, crash respawn `agl_peak=22.13m` |
| **`s9_rover_exit.py`** | **PASSED (`7/7`)** | `S9.2` `driven=5.46m`, `S9.4–S9.6` ground clicks walk, `S9.7` body click reboards |
| **`s13_human_float.py`** | **PASSED (`6/6`)** | `S13.2b` `y=41.349`, `S13.4` `dy_rise=0.743m`, `floor_3d=(dxz=1.459m, dy=-0.170m)`, `S13.5` `deck=1` |
| **`s6_mining_loop.py`** | **PASSED (`7/7`)** | `S6.1–S6.7` full loop (`52.7kg` extracted, `water=28.6`, `o2=17`, `h2=2.1`, `shipments=1`, `depot_water_L=25`) |

---

## 4. Screenshots

- `evidence/0.26.0/01_jetpack_midflight_plume.png` — Mid-flight under `JET` thrust (`JET` chip active, `PROP` slot 4 live)
- `evidence/0.26.0/02_prop_amber_strip.png` — `StatusStrip` slot 4 reading `PROP` (`30%` / `29.80`) with amber state
