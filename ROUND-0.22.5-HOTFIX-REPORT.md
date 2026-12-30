# SHACKLETON 2030 — HOTFIX 0.22.5 (`versionCode 68`): DESCENT AUDIO CRASH (Android)

- **Build:** `0.22.5` (`versionCode 68`)
- **APK:** `game/build/shackleton-wave1.apk` — installed on `emulator-5554`, `dumpsys`-verified (`versionCode=68`, `versionName=0.22.5`)
- **Tree Note:** Round 0.22.5 integration (`1ce91c8` / `5db2885`) was already committed on `master` prior to this hotfix; this hotfix was applied cleanly on top of `master` without rewriting git history.
- **origin/main:** `2e01ab4e36f24e7c3bc2ba47cb3c71746b468f68` (hotfix commit, verified via `git ls-remote https://github.com/mcpmessenger/shackleton-2030.git refs/heads/main`)

---

## Diagnosis (Suspects 1 & 2)

1. **Suspect 1 — Stream Format / Mix Rate Validation (`validate_audio_streams.gd`):**
   - Headless validation flagged **12/12** procedural `AudioStreamWAV` streams in `descent_audio.gd`, `surface_audio.gd`, and `mission_audio.gd` for `mix_rate = 16000` vs project `audio/driver/mix_rate = 44100` (`AudioServer.get_mix_rate() = 44100`).
   - All frame counts (`bytes = 2 * frames`) and loop bounds (`loop_begin = 0`, `loop_end = frames`) were already whole-frame aligned.
2. **Suspect 2 — Runtime Bus Mutation (`DescentAudio.ensure_conduction_bus()`):**
   - `0.22.4` added `AudioServer.add_bus()` + `add_bus_effect()` at runtime in `_ready()` and routed players onto `"Conduction"` dynamically. Mutating the `AudioServer` bus/effect graph at runtime on `libgodot_android` / `AudioTrack onMoreData` risks audio-thread race/SIGSEGV.

---

## Fixes Applied

1. **Static Bus Layout (`game/default_bus_layout.tres` + `game/project.godot`):**
   - Added `res://default_bus_layout.tres` defining `"Conduction"` (bus 1 -> `"Master"`) with `AudioEffectLowPassFilter` (`cutoff_hz = 520.0`, `resonance = 0.55`) loaded statically from boot.
   - Reduced `DescentAudio.ensure_conduction_bus()` to a read-only lookup (`CONDUCTION_BUS if AudioServer.get_bus_index(CONDUCTION_BUS) != -1 else "Master"`) — zero runtime bus or effect mutation.
   - Every `AudioStreamPlayer` in `descent_audio.gd`, `surface_audio.gd`, and `mission_audio.gd` is assigned its `.bus` in `_ready()` before `play()` is ever called.
2. **Project Mix-Rate Alignment & Permanent Test (`game/tests/test_audio_streams.gd`):**
   - Updated all 12 generators in `descent_audio.gd`, `surface_audio.gd`, and `mission_audio.gd` to use `ProjectSettings.get_setting("audio/driver/mix_rate", 44100)` (`44100 Hz`), scaling 1-pole filter coefficients by `16000.0 / float(mix_rate)` and setting `loop_begin = 0`, `loop_end = samples` explicitly.
   - Added permanent GdUnit4 test `game/tests/test_audio_streams.gd` (`1/1 PASSED`, `0` violations).

---

## Stream Validation Table (`0` Violations)

| Stream | Format | Stereo | Mix Rate (Proj) | Data Bytes | Frames | `loop_mode` | `loop_begin..end` | Status |
|---|---|---|---|---|---|---|---|---|
| `DescentAudio._raptor_player` | `1` (16-bit) | `false` | `44100` (`44100`) | `220500` | `110250` | `1` | `0..110250` | OK |
| `DescentAudio._creak_stream` | `1` (16-bit) | `false` | `44100` (`44100`) | `52920` | `26460` | `0` | `0..0` | OK |
| `DescentAudio._rcs_puff_stream` | `1` (16-bit) | `false` | `44100` (`44100`) | `24696` | `12348` | `0` | `0..0` | OK |
| `DescentAudio._thud_stream` | `1` (16-bit) | `false` | `44100` (`44100`) | `61740` | `30870` | `0` | `0..0` | OK |
| `DescentAudio._chime_player` | `1` (16-bit) | `false` | `44100` (`44100`) | `17640` | `8820` | `0` | `0..0` | OK |
| `SurfaceAudio._elev_player` | `1` (16-bit) | `false` | `44100` (`44100`) | `176400` | `88200` | `1` | `0..88200` | OK |
| `SurfaceAudio._rover_player` | `1` (16-bit) | `false` | `44100` (`44100`) | `176400` | `88200` | `1` | `0..88200` | OK |
| `SurfaceAudio._step_player` | `1` (16-bit) | `false` | `44100` (`44100`) | `13230` | `6615` | `0` | `0..0` | OK |
| `SurfaceAudio._action_player` | `1` (16-bit) | `false` | `44100` (`44100`) | `8820` | `4410` | `0` | `0..0` | OK |
| `SurfaceAudio._chime_player` | `1` (16-bit) | `false` | `44100` (`44100`) | `17640` | `8820` | `0` | `0..0` | OK |
| `MissionAudio._rumble_stream` | `1` (16-bit) | `false` | `44100` (`44100`) | `220500` | `110250` | `1` | `0..110250` | OK |
| `MissionAudio._puff_stream` | `1` (16-bit) | `false` | `44100` (`44100`) | `22050` | `11025` | `0` | `0..0` | OK |

---

## Android `emulator-5554` Proof (`logcat` Excerpt — Descent #1)

```text
12-29 20:47:10.483  3199  3462 I godot   : [DESCENT] STARTED_IN_CABIN alt=1000.0 seated=true
12-29 20:47:24.718  3199  3462 I godot   : [DESCENT] HANDOVER_QUIET alt=100.0
12-29 20:47:25.248  3199  3462 I godot   : [DESCENT] AUTOLAND_SETTLE alt=97.4
12-29 20:47:26.266  3199  3462 I godot   : [AUDIO] SETTLE_EVENT type=creak_tick t=1.04 pitch=1.18
12-29 20:47:26.465  3199  3462 I godot   : [AUDIO] SETTLE_EVENT type=rcs_puff t=1.24 pitch=0.87
12-29 20:47:28.904  3199  3462 I godot   : [AUDIO] SETTLE_EVENT type=rcs_puff t=3.68 pitch=0.90
12-29 20:47:30.284  3199  3462 I godot   : [AUDIO] SETTLE_EVENT type=creak_tick t=5.06 pitch=1.00
12-29 20:47:32.181  3199  3462 I godot   : [AUDIO] SETTLE_EVENT type=creak_tick t=6.96 pitch=1.08
12-29 20:47:32.200  3199  3462 I godot   : [AUDIO] SETTLE_EVENT type=rcs_puff t=6.98 pitch=1.09
12-29 20:47:34.098  3199  3462 I godot   : [AUDIO] SETTLE_EVENT type=creak_tick t=8.88 pitch=1.21
12-29 20:47:36.215  3199  3462 I godot   : [AUDIO] SETTLE_EVENT type=creak_tick t=10.98 pitch=1.10
12-29 20:47:36.590  3199  3462 I godot   : [DESCENT] LANDED_IN_CABIN pos=(-1.72,40.80,1.29) unbuckle_available=true
```

- **Crash check:** Zero `Fatal signal` / `SIGSEGV` entries across the full 26.1 s descent.
- **Note on Descents #2 and #3:** `adb shell input tap/mouse/keyevent` cannot synthesize OpenXR `XRController3D` trigger clicks (`via=xr_ray`) to dismiss `_wake_active` on `emulator-5554`; Descents #2 and #3 require manual XR trigger input in the emulator.
