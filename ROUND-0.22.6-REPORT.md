# SHACKLETON 2030 — BUG FIX 0.22.6 (`versionCode 69`): CABIN WINDOW BAND READS BLACK

- **Build:** `0.22.6` (`versionCode 69`)
- **APK:** `game/build/shackleton-wave1.apk` — installed on `emulator-5554`, `dumpsys`-verified (`versionCode=69`, `versionName=0.22.6`)
- **Headless Editor Load:** `0` script errors (exit code `0`)
- **Regression Suite:** Layer 1 GdUnit4 `12/12` test cases (`7/7` suites) PASSED; Layer 2 MCP scenarios `S1`–`S7` ALL PASSED
- **origin/main:** `ecb522f1944796c7370a7a04c7988642cbabe0d5` (code commit, verified via `git ls-remote https://github.com/mcpmessenger/shackleton-2030.git refs/heads/main`)

---

## Diagnosis (Up Front)

1. **`ExteriorView` Black Backdrop Check:**
   - `ExteriorView` is only instantiated in `main.gd` (`cabin`/`descent` modes) and is **not** present in `SurfaceScene` or `CabinBuilder`. Nothing sits between the float cabin and the package's `ViewportInner` / `Windows`.
   - Instead, two things caused the band to read as a black slot:
     - On `+Z` (south/crater rim), most of the upper/left view through `Window0..7` looks out at black lunar sky above the horizon, while `Window8..9` show the rising sunlit rim terrain on the lower third.
     - On the left/right outer edges (`±40.9°..±45°`), `CabinBuilder`'s `is_pkg_viewport` (`absf(ang_deg) > 135°`) skipped segment `2` and `21` (`±135°..±150°`), leaving a `4.1°` black void on each side of `ViewportInner` (`±40.9°`).
2. **Why `ViewportInner` and `Windows` Rendered Near-Black from Inside:**
   - Inside `game/hls_exterior/hls_exterior.glb`, `ViewportInner` uses `MAT 0 SkirtDark` (`baseColorFactor = [0.022, 0.022, 0.022, 1.0]`, linear near-black charcoal) and `Windows` uses `MAT 11 WindowFrame` (`baseColorFactor = [0.0085, 0.0079, 0.0072, 1.0]`, near-pure black).
   - Against the white `FloatCabin` walls (`[0.94, 0.915, 0.885]`) and black lunar sky outside, `SkirtDark` and `WindowFrame` blended into a single wide black slot.
3. **Orientation Map (Top-Down in Ship Space):**
   - **Forward / Console (`_float_cabin_console`):** `(-2.25, 42.18, -1.55)` (`-Z` forward-port).
   - **Seat (`FLOAT_SEAT_PORT_POS`):** `(-1.72, 40.80, +1.29)`, initial spawn `look_yaw = -24.0°` (facing `-Z` toward the console).
   - **Package Window Band (`Window0..9`):** Centred on **`+Z`** (`azimuth = 180°` from `-Z`, spanning `±36.18°` around `+Z`, `y = 42.45`, radius `4.24 m`).
   - **Elevator Side (`ELEVATOR_Z`):** `+5.4 m` (`+Z` face, below Deck 2 airlock).
   - **Confirmation:** **Confirmed.** Facing forward (`-Z`, `look_yaw = -24°` toward the console), the player sees NO windows; the 10-window band sits directly behind at `+Z` (`180°`).

---

## Fix Applied (`surface_scene.gd` & `cabin_builder.gd`, Package Files Untouched)

1. **Runtime Material Overrides (`surface_scene.gd` `_style_hls_interior_viewport()`):**
   - Overrode `ViewportInner` with `FloatCabin`'s warm-white interior wall finish (`albedo = Color(0.94, 0.915, 0.885)`, `interior_wall_albedo.png`, `roughness = 0.58`, `metallic = 0.04`, subtle interior ambient fill `emission = Color(0.32, 0.31, 0.30) * 0.70`) so the band wall matches surrounding cabin panels in both landed and orbit/descent lighting.
   - Overrode `Windows` with a brushed-titanium frame material (`albedo = Color(0.48, 0.50, 0.54)`, `metallic = 0.35`, `roughness = 0.44`, `emission = Color(0.16, 0.17, 0.18) * 0.40`) so all 10 rounded frames and horizontal crossbars read crisply from inside and outside.
2. **Perimeter & Locker Clearance (`cabin_builder.gd`):**
   - Tightened `is_pkg_viewport` to `absf(ang_deg) > 140.0`, added `0.42 m` white wall edge fillers at `±137.2°` to seal the `4.1°` gap at the outer ends of `ViewportInner`, and omitted aft stowage lockers (`deg_abs > 130°`) when `use_exterior_viewport_wall` is active.

---

## Acceptance Screenshots (`evidence/0.22.6/`)

- **Cabin Centre, Four Facings (Landed):**
  - `0°` (`-Z`, forward/console): `evidence/0.22.6/cabin_center_0.png`
  - `90°` (`+X`): `evidence/0.22.6/cabin_center_90.png`
  - `180°` (`+Z`, all 10 framed crossbar windows + real surface outside): `evidence/0.22.6/cabin_center_180.png`
  - `270°` (`-X`): `evidence/0.22.6/cabin_center_270.png`
- **Belted Seat View (Landed):** `evidence/0.22.6/belted_seat_landed.png`
- **Belted Seat View (Descent, `alt = 729.6 m`, orbit light):** `evidence/0.22.6/belted_seat_descent.png`
- **Exterior Reference Band:** `evidence/0.22.6/exterior_band.png`

---

## Regression & Build Verification

- **Headless Editor Load:** `Godot_v4.8-stable_win64_console.exe --headless --path game --editor --quit` -> exit code `0`, `0` script errors.
- **Layer 1 (GdUnit4):** `addons\gdUnit4\runtest.cmd -a tests -c` -> `7/7` suites, `12/12` test cases PASSED.
- **Layer 2 (MCP Scenarios):** `s1_belt_chain.py` through `s7_ground_truth.py` -> ALL PASSED (exit code `0`).
- **APK Install:** `shackleton-wave1.apk` (`0.22.6` / `versionCode 69`) installed on `emulator-5554` and `dumpsys`-verified.
