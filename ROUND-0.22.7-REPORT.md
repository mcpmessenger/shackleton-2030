# SHACKLETON 2030 — ROUND 0.22.7 (`versionCode 70`): HLS PACKAGE v3 — DOUBLE BAND, FRONT FACE

- **Build:** `0.22.7` (`versionCode 70`)
- **APK:** `game/build/shackleton-wave1.apk` — installed on `emulator-5554`, `dumpsys`-verified (`versionCode=70`, `versionName=0.22.7`)
- **Headless Editor Load:** `0` script errors (exit code `0`)
- **Audio Stream Validation:** `0` violations across all 12 streams
- **Regression Suite:** Layer 1 GdUnit4 `12/12` test cases (`7/7` suites) PASSED; Layer 2 MCP scenarios `S1`–`S7` ALL PASSED
- **origin/main:** `68263d7e55bac7a6882d8241d00d3dc1785ccd2b` (code commit, verified via `git ls-remote https://github.com/mcpmessenger/shackleton-2030.git refs/heads/main`)

---

## Objective 1 — Swap to HLS Package v3

- Replaced `game/hls_exterior/` with v3 from `C:\Users\senti\OneDrive\Desktop\hls_exterior\hls_exterior` (`20,840` tris, `Window0..9` at `y = 42.45` and `WindowLower0..9` at `y = 41.48` on `-Z`, `ViewportInner` `y = 40.95..43.40` on `-Z`, `+Z` elevator rail unchanged).
- Verified `_style_hls_interior_viewport()` in `game/scripts/surface_scene.gd` resolves `ViewportInner` and `Windows` in v3 and applies the warm-white cabin wall finish and brushed-titanium frames to **both** rows.

---

## Objective 2 — Flip Cabin Clearance to the Front (`-Z`)

| Rule (`game/scripts/cabin_builder.gd`) | Before (`vc69`, `+Z` single band) | After (`vc70`, `-Z` double band) |
|---|---|---|
| `is_pkg_viewport` arc | `use_exterior_viewport_wall and absf(ang_deg) > 140.0` (`+Z`) | `use_exterior_viewport_wall and absf(ang_deg) < 40.0` (`-Z`) |
| `ViewportInner` vertical cutout | Skirt `0..0.72` + header `2.60..4.20` | Skirt `0..0.16` (`40.80..40.96`) + header `2.60..4.20` (`43.40..45.00`) |
| `4.1°` outer edge filler | `edge_ang = sign * 137.2°` | `edge_ang = sign * 42.8°` (`height = 2.48 m`) |
| Stowage locker omission | `deg_abs > 130.0` (restored on `+Z` now) | `deg_abs < 50.0` (none of `[76, 96, 102, 116, 120, 138]` fall inside `-Z`) |
| `AftBulkheadPanel` (`z = +3.68`) | Omitted on `+Z` | Restored on `+Z` |
| `wall_t` (hull shell thickness) | `0.24 m` (`WALL_THICKNESS`) | `0.08 m` when `use_exterior_viewport_wall` (prevents exterior nose poke-through) |

---

## Objective 3 — Leg Fit Confirmation (`vc69` Reproduction)

| Leg | Extension (`0..2.5` m) | Error (m) | Matches `vc69` (`<= 0.01`) |
|---|---|---|---|
| Leg 0 (`+X, +Z`) | `0.6851` | `+0.0007` | YES |
| Leg 1 (`+X, -Z`) | `1.2731` | `+0.0041` | YES |
| Leg 2 (`-X, -Z`) | `1.1327` | `+0.0030` | YES |
| Leg 3 (`-X, +Z`) | `0.0246` | `+0.0000` | YES |

---

## Acceptance Screenshots (`evidence/0.22.7/`)

- `evidence/0.22.7/belted_seat_landed.png` — from seat facing forward (`-Z`), both rows in frame with frames, crossbars, horizontal mullion, and real lunar surface outside.
- `evidence/0.22.7/belted_seat_descent.png` — same view during descent (`alt = 729.0 m`).
- `evidence/0.22.7/cabin_center_front.png` — cabin centre facing `-Z`, full 20-window double band unobstructed.
- `evidence/0.22.7/exterior_front.png` — ship from `-Z` showing double band on hull.
- `evidence/0.22.7/exterior_rear.png` — ship from `+Z` showing elevator rail and plain hull (no windows).

---

## Regression & Build Verification

- **Headless Editor Load:** `0` script errors (exit code `0`).
- **Audio Stream Validation:** `0` violations across all 12 streams (`validate_audio_streams.gd`).
- **Layer 1 (GdUnit4):** `7/7` suites, `12/12` test cases PASSED.
- **Layer 2 (MCP Scenarios):** `s1_belt_chain.py` through `s7_ground_truth.py` ALL PASSED (exit code `0`).
- **APK Install:** `shackleton-wave1.apk` (`0.22.7` / `versionCode 70`) installed on `emulator-5554` and `dumpsys`-verified.
