# ROUND 0.30.1 (vc90) — HOTFIX: SYNTH RADIO CRASH

- **Base:** `0.30.0 / vc89` (`409e535`)
- **Shipped:** `0.30.1 / vc90` (`0d02d26`, APK installed & verified on `emulator-5554`)

## Root Cause
`LunarlinkRadio._build_synth_loop()` (`game/scripts/lunarlink_radio.gd`) generated a 4.0 s `AudioStreamWAV` with `wav.loop_end = frames` and **0 trailing wrap frames** (plus `AudioServer.get_mix_rate()` instead of the project's `audio/driver/mix_rate`). At the 4.0 s loop wrap, Godot's audio resampler reads past `loop_end` out of `data` bounds, causing the same `AudioTrack` / `AudioStreamWAV` loop-wrap `SIGSEGV` fixed for descent/elevator loops in `0.22.5` (and violated `test_audio_streams.gd`'s `loop_end <= frames - 64` invariant).

## Fix
- **`game/scripts/lunarlink_radio.gd` (`_build_synth_loop`):**
  - Read `mix_rate` from `ProjectSettings.get_setting("audio/driver/mix_rate", 44100)` (`maxi(16000, ...)`).
  - Allocate `total_frames = loop_frames + 64` frames (`tail_frames := 64`), copy `data[0..63]` into `data[loop_frames..loop_frames+63]` for seamless interpolation across the loop boundary, and set `wav.loop_end = loop_frames` (`total_frames - 64`).

## Disclosed Test Edits
1. **`game/tests/test_audio_streams.gd`:** Added `LunarlinkRadio._synth_player.stream` to `test_all_generated_audio_streams_match_project_invariants()` so CI/GdUnit4 enforces `mix_rate == project mix_rate` and `loop_end <= frames - 64` on the SYNTH stream permanently.
2. **`game/tests/scenarios/s22_lunarlink_radio.py`:** Added `S22.4b` (60 s continuous SYNTH soak across 15 loop wraps), `S22.4c` (10 rapid channel switches ending on SYNTH), and updated `S22.5` to fly the powered descent audio proof with `SYNTH` playing (`channel == "SYNTH"`, `is_playing == True` at touchdown).

## Verification
- **GdUnit4 (`tests/test_audio_streams.gd`):** `1/1` passed, `0` errors, `0` failures.
- **S22 (`game/tests/scenarios/s22_lunarlink_radio.py`):** `11/11` passed (`S22.0`, `S22.1`, `S22.2`, `S22.3`, `S22.3b`, `S22.4`, `S22.4b` 60 s continuous SYNTH soak, `S22.4c` 10 rapid switches ending on SYNTH, `S22.6` invalid-URL fallback to `SIGNAL LOST — SYNTH`, `S22.5` powered descent with SYNTH playing to `LANDED`).
- **S6 (`s6_mining_loop.py`):** DEFERRED (per hotfix scope).
- **Android APK:** Exported `0.30.1 / versionCode=90` and installed on `emulator-5554` (`dumpsys package`: `versionCode=90`, `versionName=0.30.1`).

## Remote Verification
```text
0d02d26ee38577841c4af05e4ffe46f9db9aaa88	refs/heads/main
```
