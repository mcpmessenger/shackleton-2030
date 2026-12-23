# Shackleton 2030

Godot VR game for the PICO Space Program hackathon.

## Status: Wave 1 (Vertical Slice)

Wave 1 builds the vertical slice inside the HLS crew cabin:
- One-deck HLS cabin (`7.8 m` diameter, `4.2 m` height) with panoramic observation window, handrails, stowage lockers, two crew seats, Orion docking tunnel hatch, and 3 live crew displays
- Zero-g float movement (thumbstick drift, dual-hand handrail/surface grab-push, frictionless drift, brake, snap-turn, soft cabin collision)
- Window view of the Moon below and Earth in the distance (Wave 1 placeholder shaders)
- Data-driven scripted ship's computer (`res://data/callouts_wave1.json`) with offline TTS placeholder audio and live crew-display captions

Results and evidence are in [`WAVE1-REPORT.md`](WAVE1-REPORT.md).

## Layout

| Path | Owner | Purpose |
|---|---|---|
| `game/` | Antigravity (game builder) | The Godot 4.8 project |
| `assets/` | Codex (asset factory) | Manifest-driven generated assets |
| `pipeline/` | Muse (orchestrator) | `manifest.json`, gates, work orders |
| `evidence/` | Gates | Screenshots and logs used as gate evidence |

## Building the APK

Requirements: Godot 4.8-stable with Android export templates, JDK 17, Android SDK (build-tools 34+, platform 35+).
The Godot editor settings must point at the JDK and SDK (`export/android/java_sdk_path`, `export/android/android_sdk_path`).

```
cd game
godot --headless --path . --import
godot --headless --path . --export-debug "PICO OpenXR arm64" build/shackleton-wave1.apk
```

The export uses a Gradle build (`game/android/build`, from the 4.8 template) and the
GodotVR **OpenXR Vendors** plugin 5.2.1 (`game/addons/godotopenxrvendors`) with the PICO vendor
enabled. That plugin supplies the Khronos OpenXR loader and PICO manifest metadata (`pvr.app.type=vr`).
The prebuilt (non-Gradle) template produces an APK with **no** OpenXR loader, so don't use it.

`game/tools/make_action_map.gd` regenerates `openxr_action_map.tres` (Godot's default map,
which includes `trigger`, `grip`, `ax_button`, `by_button`, and the `primary` thumbstick/click on both hands for the PICO 4 controller profile).

Desktop preview (no headset): `godot --path game --xr-mode off`.
