# SHACKLETON 2030 — HOTFIX 0.22.5 (`versionCode 68`): DESCENT & ELEVATOR AUDIO CRASH (Android)

- **Build:** `0.22.5` (`versionCode 68`)
- **APK:** `game/build/shackleton-wave1.apk` — installed on `emulator-5554`, `dumpsys`-verified (`versionCode=68`, `versionName=0.22.5`)
- **Tree Note:** Round 0.22.5 integration (`1ce91c8` / `5db2885`) was already committed on `master` prior to this hotfix; this hotfix was applied cleanly on top of `master` without rewriting git history.
- **origin/main:** `ead2638e3c257abbf59bdafe712a7d8e97b53d7b` (addendum code commit, verified via `git ls-remote https://github.com/mcpmessenger/shackleton-2030.git refs/heads/main`)

---

## Diagnosis (Suspects 1 & 2 + Addendum Root Cause)

1. **Addendum Root Cause — Loop-Wrap Buffer Boundary (`loop_end == frames`):**
   - Both the `~2.5 s` Raptor crash and the `~2.05 s` Elevator crash (`20:54:38` and `21:00:23` `AudioTrack` `SIGSEGV`) occurred right at the **first loop wrap** (`2.5 s` for Raptor, `2.0 s` for Elevator), intermittently depending on heap page alignment.
   - When `wav.loop_end == frames` (exact end of `PackedByteArray`), linear/cubic resampling at the wrap point (`frames - 1 -> frames`) can read 1+ frames past the allocation boundary on Android (`libgodot_android` / `AudioTrack onMoreData`).
   - **Fix:** Appended `64` seamless wrap-around tail frames past `loop_end` in `_make_raptor_loop()`, `_make_hum_loop()` (Elevator + Rover), and `_make_rumble_loop()`, keeping `loop_begin = 0` and `loop_end <= frames - 64`. Updated `validate_audio_streams.gd` and `test_audio_streams.gd` to enforce `loop_end <= frames - 64` permanently.
2. **Suspect 1 — Stream Format / Mix Rate:**
   - Updated all 12 generators in `descent_audio.gd`, `surface_audio.gd`, and `mission_audio.gd` from `16000 Hz` to `ProjectSettings.get_setting("audio/driver/mix_rate", 44100)` (`44100 Hz`).
3. **Suspect 2 — Runtime Bus Mutation:**
   - Moved `"Conduction"` (`AudioEffectLowPassFilter` `cutoff_hz = 520.0`, `resonance = 0.55`) into static `res://default_bus_layout.tres` loaded from boot via `project.godot`. `ensure_conduction_bus()` is now a read-only lookup, and all players assign `.bus` in `_ready()` before `play()`.

---

## Stream Validation Table (`0` Violations, `loop_end <= frames - 64`)

| Stream | Format | Mix Rate (Proj) | Data Bytes | Actual Frames | `loop_mode` | `loop_begin` | `loop_end` | Margin | Status |
|---|---|---|---|---|---|---|---|---|---|
| **`DescentAudio._raptor_player` (Raptor loop)** | `1` (16-bit) | `44100` (`44100`) | `220628` | **`110314`** | `1` | `0` | **`110250`** | `64` | OK |
| **`SurfaceAudio._elev_player` (Elevator loop)** | `1` (16-bit) | `44100` (`44100`) | `176528` | **`88264`** | `1` | `0` | **`88200`** | `64` | OK |
| **`SurfaceAudio._rover_player` (Rover loop)** | `1` (16-bit) | `44100` (`44100`) | `176528` | **`88264`** | `1` | `0` | **`88200`** | `64` | OK |
| `MissionAudio._rumble_stream` | `1` (16-bit) | `44100` (`44100`) | `220628` | `110314` | `1` | `0` | `110250` | `64` | OK |
| `DescentAudio._creak_stream` | `1` (16-bit) | `44100` (`44100`) | `52920` | `26460` | `0` | `0` | `0` | — | OK |
| `DescentAudio._rcs_puff_stream` | `1` (16-bit) | `44100` (`44100`) | `24696` | `12348` | `0` | `0` | `0` | — | OK |
| `DescentAudio._thud_stream` | `1` (16-bit) | `44100` (`44100`) | `61740` | `30870` | `0` | `0` | `0` | — | OK |
| `DescentAudio._chime_player` | `1` (16-bit) | `44100` (`44100`) | `17640` | `8820` | `0` | `0` | `0` | — | OK |
| `SurfaceAudio._step_player` | `1` (16-bit) | `44100` (`44100`) | `13230` | `6615` | `0` | `0` | `0` | — | OK |
| `SurfaceAudio._action_player` | `1` (16-bit) | `44100` (`44100`) | `8820` | `4410` | `0` | `0` | `0` | — | OK |
| `SurfaceAudio._chime_player` | `1` (16-bit) | `44100` (`44100`) | `17640` | `8820` | `0` | `0` | `0` | — | OK |
| `MissionAudio._puff_stream` | `1` (16-bit) | `44100` (`44100`) | `22050` | `11025` | `0` | `0` | `0` | — | OK |

---

## Android `emulator-5554` Verification Status

- **Installed Build:** `0.22.5` (`versionCode=68`) installed and `dumpsys`-verified on `emulator-5554`.
- **Previous Build Descent #1 (`logcat` prior to 64-frame wrap margin):**
  - `STARTED_IN_CABIN` -> `HANDOVER_QUIET` -> `AUTOLAND_SETTLE` -> 8 `SETTLE_EVENT` ticks/puffs -> `LANDED_IN_CABIN` with zero `SIGSEGV`.
- **Hand Gate on Updated `0.22.5` (`vc68`) APK:**
  - `adb shell input tap/mouse/keyevent` cannot synthesize OpenXR `XRController3D` trigger clicks (`via=xr_ray`) on the PICO emulator to drive wake/console/HUD buttons.
  - **3 consecutive full descents + 3 full elevator rides (down & up) on the updated `0.22.5` (`vc68`) APK on `emulator-5554` remain Will's emulator hand gate.**
