# SHACKLETON 2030 — FEATURE 0.30.0 REPORT (versionCode 89)

**Version:** `0.30.0` (`versionCode=89`)  
**Base:** `0.29.4` / `vc88` (`6971ea0`)  
**Code Commit:** `d32ce84`  
**Remote (`origin/main` at code push):** `d32ce8403f531dc59930a170bacd8b618218811b	refs/heads/main`

---

## Summary of Changes & As-Built Numbers

### Part 1 — Lunarlink Sky (`game/scripts/lunarlink_sky.gd`, `suit_map_panel.gd`, `surface_scene.gd`)
- **Constellation:** `9` satellites across `3` polar orbital planes (`inclination = 84°`, `RAAN = 18°, 78°, 138°`, `120°` phase spacing, `ORBIT_PERIOD_S = 180.0 s`) on a `SKY_RADIUS_M = 2800.0 m` dome (`layers = 4`).
- **Train:** `6` satellites in close line formation (`TRAIN_SPACING_RAD = 0.042 rad ≈ 2.4°`), `inclination = 88°`, `RAAN = 25°`, `TRAIN_PERIOD_S = 240.0 s` (~4 minutes).
- **Two-Pass Glow:** `MultiMeshInstance3D` core (`radius = 6.0 m`, unshaded white) + halo (`radius = 16.0 m`, transparent `alpha = 0.22`).
- **LINK Readout:** placed in the **Suit Map header** (`_link_lbl` in `VisorMapPanel`, `"LUNARLINK · %d SATS"` or `"LUNARLINK · NO PASS"`), driven by flat-horizon visibility (`pos.y > 0.0`).
- **Surface Performance:** `15` total satellites (`30` `MultiMesh` sphere instances) added alongside the `300`-star `Starfield` `MultiMesh` with negligible overhead (`SurfaceScene` physics & rendering unchanged).

### Part 2 — Earth Radio (`game/scripts/lunarlink_radio.gd`, `radio_panel.gd`, `default_bus_layout.tres`, `chip_rail.gd`)
- **6-Chip Rail (`chip_rail.gd`, `surface_scene.gd`):** expanded `VisorChipRail.MAX_CHIPS` to `6` (`92 px` compact chips, `6 px` separation = `582 px` at `x = 996`, zero overlap with `StatusStrip`). Surface rail order: `SCAN · HOP · JET · RADIO · MAP · MENU`.
- **Radio Overlay (`VisorRadioPanel`):** non-blocking monochrome VisorKit glass panel (`540 x 440` at `(530, 170)`) with `"VIA LUNARLINK · EARTH DELAY 1.3 S"`, channel buttons, `PLAY / STOP`, `VOL - / +`, and status line. Movement and world clicks pass through outside panel buttons.
- **Audio Architecture & Persistence:** static `"Radio"` bus in `game/default_bus_layout.tres` (zero runtime bus mutation); double-buffered `AudioStreamMP3` chunks via non-blocking `HTTPClient` `GET` + in-code `4.0 s` `AudioStreamWAV` `SYNTH` ambient loop. Radio lives on `SurfaceScene` (persists across cabin/descent/surface and stops cleanly in `_exit_tree()` on return to Mission Select).

#### Per-Channel Live Stream Results (Desktop `HTTPClient` GET)
| Channel | URL | Result |
|---|---|---|
| `COUNTRY` (default) | `https://listen.181fm.com/181-kickincountry_128k.mp3` | **PASS** — `PLAYING · COUNTRY` (`79,830 B` streamed) |
| `REGGAE` | `http://hd.lagrosseradio.info/lagrosseradio-reggae-192.mp3` | **PASS** — `PLAYING · REGGAE` (`34,075 B` streamed via `GET`) |
| `RAP` | `https://listen.181fm.com/181-beat_128k.mp3` | **PASS** — `PLAYING · RAP` (`32,768 B` streamed) |
| `SYNTH` | In-code `AudioStreamWAV` ambient loop | **PASS** — `PLAYING · SYNTH` (no network; also auto-fallback on error/stall `> 5.0 s`) |

---

## Disclosed Test Hooks
- `SurfaceScene.set_lunarlink_sky_clock(t_s)` / `LunarlinkSky.set_sky_clock(t_s)` — advances orbital phase clock to `120.0 s` so all `6` train satellites cross overhead for `S22.2`.
- `LunarlinkRadio.force_stream_url(url)` — connects to an invalid endpoint (`http://127.0.0.1:1/bad.mp3`) to verify real error-path fallback to `"SIGNAL LOST — SYNTH"` in `S22.6`.

---

## Verification Results

- **`S6` (Mining Loop):** **DEFERRED** (no loop mechanics or numbers changed).
- **GdUnit4 (`addons\gdUnit4\runtest.cmd -a tests -c`):** **8/8 suites, 14/14 test cases PASSED** (`0 errors | 0 failures | 0 skipped`).
- **`s21_sensor_map.py`:** **PASS (all 14 checks)** — zero edits required with the 6-chip rail.
- **`s22_lunarlink_radio.py`:** **PASS (all 9 checks)**
  - `S22.0 launch_game` — `bridge_ready=True`
  - `S22.1 constellation_and_link_count` — `visible_count=5, link='LUNARLINK · 5 SATS'`
  - `S22.2 train_six_sats_in_sky` — `train_visible=6, link='LUNARLINK · 11 SATS'`
  - `S22.3 radio_default_country_plays` — `ch=COUNTRY, status='PLAYING · COUNTRY', bytes=79830`
  - `S22.3b reggae_and_rap_streams` — `REGGAE='PLAYING · REGGAE' (34075B), RAP='PLAYING · RAP' (32768B)`
  - `S22.4 synth_plays_no_network` — `ch=SYNTH, status='PLAYING · SYNTH'`
  - `S22.6 invalid_url_flips_to_signal_lost_synth` — `status='SIGNAL LOST — SYNTH', err='timeout_status=3'`
  - `S22.5 descent_with_radio_playing_no_crash` — `stage=0, ch=COUNTRY, radio_playing=True`

### Screenshots (`evidence/0.30.0/`)
- `evidence/0.30.0/01_sky_satellites.png` — Glowing Lunarlink constellation satellite above the HLS nose + 6-chip rail (`SCAN · HOP · JET · RADIO · MAP · MENU`).
- `evidence/0.30.0/02_sky_train.png` — 6-satellite Lunarlink train formation crossing overhead.
- `evidence/0.30.0/03_radio_country.png` — `EARTH RADIO` overlay open on `COUNTRY` (`PLAYING · COUNTRY`), `"VIA LUNARLINK · EARTH DELAY 1.3 S"`.

### Android APK & Emulator Verification
- Exported `game/build/shackleton-wave1.apk` (`--export-debug "PICO OpenXR arm64"`).
- Installed on `emulator-5554` (`Performing Streamed Install` -> `Success`).
- `adb -s emulator-5554 shell dumpsys package`: `versionCode=89`, `versionName=0.30.0`.
