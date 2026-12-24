# Shackleton 2030 — Mission Control Integration Report (v0.3.0)

**Version:** `0.3.0` (`version/code=18`)  
**Base:** `0.2.5` (`84da81f`)  
**Target:** `com.shackleton2030.game` on `emulator-5554` (PICO OpenXR arm64, stereo)  
**Directive:** `shackleton-mission-control-integration-directive.md`

---

## 1. Step 0 — Shakedown
- Installed `C:\Users\senti\Downloads\mission_control\mission_control\` to `game/mission_control/`.
- Ran `res://mission_control/test/test_room.tscn` in headless Godot (`evidence/wave30-shakedown.txt`):
  - `PASS  triangles (excluding text): 4870`
  - `PASS  SubViewports: 5`
  - `PASS  anchor PlayerStand / ScreenMain / ScreenLeft / ScreenRight / ConsoleFlight`
  - `PASS  unregistered clip emits nothing / clip_started fired / clip_finished fired at end of clip / stop_clip does not emit clip_finished`
  - Result: **`Done, 0 failure(s).`**
- **Package patches made:** **None (0 patches).** Every script and scene inside `game/mission_control/` ran cleanly on first load with zero edits.
- **Test exclusion:** Deleted `game/mission_control/test/` after the shakedown passed so test assets are excluded from the exported APK.

---

## 2. Part 1 & Part 2 — Room Destination & Coverage Director (`mission_control_scene.gd`)
- **Clips:**
  - Transcoded `C:\Users\senti\shackleton-clips\clip01-hls-launch.mp4` → `game/media/hls_launch.ogv` (640×360, 24 fps Ogg Theora, `525,879` bytes).
  - Registered `hls_launch` (`res://media/hls_launch.ogv`) and `sls_launch` (`res://media/pad.ogv`).
  - `leo_topoff` and `heo_topoff` are not present in `shackleton-clips/` or `game/media/`, so they remain unregistered and are skipped with `"LEO TOP-OFF — COVERAGE PENDING"` / `"HEO TOP-OFF — COVERAGE PENDING"` banners.
- **Standing Destination & Environment:**
  - Entering **MISSION CONTROL** places `menu_origin` at `PlayerStand/Eye` (`(0.0, 2.30, 3.60)`) facing `ScreenMain` (`(0.0, 2.45, -4.94)`) with no float physics or drift.
  - Per-scene `WorldEnvironment` sets low ambient light (`ambient_light_energy = 0.14`) without altering any other scene's environment.
- **Coverage Timeline (`evidence/wave30-mc-logcat.txt`):**
  1. `15:25:00.009` — `[MC] CLIP_REGISTERED id=hls_launch path=res://media/hls_launch.ogv`
  2. `15:25:00.013` — `[MC] CLIP_REGISTERED id=sls_launch path=res://media/pad.ogv`
  3. `15:25:03.807` — `[MC] COVERAGE_STARTED` → `[MC] clip_started id=hls_launch` (banner `LIFTOFF`, advancing `STARSHIP HLS` telemetry + `BOOSTER` / `FLIGHT` / `SHIP COMPUTER` transcript)
  4. `15:25:13.940` — `[MC] clip_finished id=hls_launch`
  5. `15:25:13.941` — `[MC] CLIP_SKIPPED id=leo_topoff reason=unregistered` (`LEO TOP-OFF — COVERAGE PENDING`)
  6. `15:25:15.936` — `[MC] CLIP_SKIPPED id=heo_topoff reason=unregistered` (`HEO TOP-OFF — COVERAGE PENDING`)
  7. `15:25:17.952` — `[MC] clip_started id=sls_launch` (banner `SLS LAUNCH`, advancing `SLS / ORION` telemetry + `CAPCOM` / `BOOSTER` transcript)

---

## 3. Part 3 — Mission Select Re-Point (`mission_select.gd`, `main.gd`)
- Removed Beat 1, Beat 2, and Beat 3 entries from `MissionSelectScene` (all beat scripts remain in the project).
- Menu entries are now: **FLY THE MISSION (BEAT 4 → 5 → CABIN)**, **MISSION CONTROL**, **HLS CABIN (FREE FLOAT)**, **BEAT 4 — ORION RIDE**, **BEAT 5 — TLI, COAST & TRANSFER**.
- Verified `start_mode: "full"` enters Beat 4 (`[W2] ENTER_MODE mode=beat4 full_run=true`, `evidence/wave30-full-start-logcat.txt`).

---

## 4. Performance & Error Summary
- **Mission Control steady FPS (`t >= 6.0 s`, `n=20`, clip playing):** **55.80 FPS** average (target `>= 50.0`), `0` `ERROR:` lines (`evidence/wave30-mc-logcat.txt`).

---

## 5. Input & Fence Disclosure
- Automated emulator verification used `user://verify_input.json` (`force_offline: true` and `menu_probe` tap on `RUN COVERAGE`), then removed `verify_input.json` and relaunched `0.3.0` cleanly at Mission Select.
- Beats 4–5, cabin, transfer, crew, computer, and existing scene files were untouched.
