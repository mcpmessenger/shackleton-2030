# Wave 1 Report — Shackleton 2030

**Directive:** `C:\Users\senti\shackleton-handoff\shackleton-wave1-antigravity-directive.md`  
**Project Root:** `C:\Users\senti\shackleton-2028\` (Godot `4.8.stable.official.6b1d9928d`, `gl_compatibility` / GLES 3.2 via ANGLE)  
**Built APK:** `game/build/shackleton-wave1.apk` (`com.shackleton2030.game`, arm64-v8a OpenXR, Gradle build)

---

## 1. Tree Intake (Work Item 0)

### Step 0 Tree As Found
- Top-level files: `.gitignore`, `README.md` (note: `STEP0-REPORT.md` referenced by `README.md` was **absent**; no `.git` repository existed inside `C:\Users\senti\shackleton-2028\`, though a parent `.git` existed at `C:\Users\senti\.git`).
- Top-level directories:
  - `assets/` (empty)
  - `pipeline/` (empty)
  - `evidence/` (`desktop-preview.png`, `emulator-host.log`, `step0-emulator.png`)
  - `game/`:
    - `project.godot` (title was `"Shackleton 2028 - Step 0"`)
    - `main.tscn`
    - `scripts/main.gd` (in-scene title was `"SHACKLETON 2028  ·  STEP 0 / G0"`)
    - `openxr_action_map.tres` (Godot default action map incl. `/interaction_profiles/bytedance/pico4_controller`)
    - `export_presets.cfg` (`com.shackleton2028.step0`, `include_filter=""`, `build/shackleton-step0.apk`)
    - `tools/make_action_map.gd`
    - `addons/godotopenxrvendors/` (v5.2.1, PICO vendor enabled)
    - `android/build/` (Godot 4.8 Gradle template)
    - `build/shackleton-step0.apk`, `build/export.log`

### First Changes Made
1. Initialized a local git repo inside `C:\Users\senti\shackleton-2028\` (`rev-parse --show-toplevel` verified as `C:/Users/senti/shackleton-2028`) so no git operation touches `C:\Users\senti\.git`. *(Note: the first Step 0 baseline `git add -A` raced with an edit to `game/export_presets.cfg` and aborted with `error: short read while indexing game/export_presets.cfg`; no baseline commit was created before Wave 1 edits, and the full Wave 1 tree is committed cleanly below.)*
2. Updated project title and export preset to **SHACKLETON 2030**:
   - `game/project.godot`: `config/name="Shackleton 2030"`
   - `game/export_presets.cfg`: `package/name="Shackleton 2030"`, `package/unique_name="com.shackleton2030.game"`, `version/name="0.1.0-wave1"`, `version/code=2`, `export_path="build/shackleton-wave1.apk"`, `include_filter="*.json"` (ensures `data/callouts_wave1.json` ships in the APK).
   - `README.md`: updated title, status, owner table, and Wave 1 build instructions.
   - All in-scene crew displays render **`SHACKLETON 2030`**.

---

## 2. What Was Built (Per Work Item)

| Work Item | Files | Summary |
|---|---|---|
| **0. Tree intake & title fix** | `game/project.godot`, `game/export_presets.cfg`, `README.md` | Inventoried Step 0 tree, initialized local git repo, updated title/package/APK to **Shackleton 2030**. |
| **1. HLS Crew Cabin (one deck)** | `game/scripts/cabin_builder.gd`, `game/scripts/crew_display.gd`, `game/scripts/ship_state.gd`, `game/scripts/handrail_registry.gd` | Procedural 24-sided single-deck cabin (`7.8 m` usable dia × `4.2 m` height — deliberately vast after Orion), matte-satin aerospace white finish with 1.83 m ring seams, zero logos/markings anywhere. 3-bay panoramic forward window (`-45°..+45°`, `y = 1.15..2.85 m`) with deep pressure frames and clear glazing. **20 registered handrails** (hatch pair, 2 corridor stanchions, 6 window sill/brow spans, 8 port/starboard curved bulkhead rails, 2 overhead spine rails) with muted-blue end collars and hover highlight. 2×3×2 modular stowage locker banks, 2 wide-set crew seats (2.2+ m unobstructed central float lane), aft Orion docking tunnel hatch (recessed collar, 12 capture lugs, muted-blue seal ring, viewport & latch bar). 3 `SubViewport` (960×600) crew displays in the UI anchor language (near-black `#06090f`, thin white/gray lines, single muted blue `#4e89c4`, wireframe schematic, live `ShipState` telemetry, active caption band). |
| **2. Float movement** | `game/scripts/zero_g_rig.gd` | OpenXR stereo rig (`XROrigin3D`, `XRCamera3D`, dual `XRController3D` with glove proxy + grip status ring). Gentle damped thumbstick drift (`1.75 m/s²`, max `2.25 m/s`), dual-hand grab-push on any of 20 handrails or cabin surfaces (`grip > 0.45` / `grip_click`; zeroing drift velocity on grab, pulling body around hand anchor, releasing with `1.15×` push velocity into **frictionless drift**), brake (`ax_button`/`by_button`), snap-turn (`primary_click`, ±30°, zero forced rotation, zero head-bob). Soft cylindrical wall/floor/ceiling/seat collision (`max_r = 3.35 m`, cushion restitution `0.16`, zero clipping). Desktop fallback (`--xr-mode off`) + opt-in `user://verify_input.json` synthetic OpenXR input driver (disabled when absent). |
| **3. Window view** | `game/scripts/exterior_view.gd` | Pitch-black space, 320-star `MultiMeshInstance3D` pinpoint field (1 draw call), procedural `MoonPlaceholder` sphere (`radius=175 m`, grazing polar crater relief shader — Wave 3 replaces with LOLA bake), procedural `EarthPlaceholder` sphere (`radius=4.6 m`, south-pole-up inversion per PRD §A4, clouds, Rayleigh limb glow, dynamic `sun_dir` terminator — no equirectangular Earth texture existed in `reference-pack/`; Wave 3 replaces with NASA GIBS texture). Framed unobstructed through the center panoramic bay. |
| **4. Ship's computer (scripted half, §A6B)** | `game/scripts/ship_computer.gd`, `game/data/callouts_wave1.json`, `game/audio/placeholders/w1_*.wav` | Data-driven JSON callout bank (`id`, `order`, `trigger`, `line`, `caption`, `audio`, `duration_sec`) with FIFO queue, nearest-`CrewDisplay` routing, synthesized 2-tone comms chime, and offline Windows `System.Speech` TTS placeholder `.wav` clips (`Microsoft Zira Desktop`, rate `-1`, 22050 Hz 16-bit mono). All 4 ordered callouts implemented; `w1_idle_systems` reads live `{lox_pct}`, `{ch4_pct}`, `{pitch_deg}`, `{roll_deg}`, `{yaw_deg}` from `ShipState` with zero hardcoded numbers in JSON. Android guest lacks an OS TTS engine so `ShipComputer` guards `tts_get_voices()` on Android and plays the bundled fallback WAV + chime cleanly with live interpolated caption. |
| **Manifest** | `pipeline/manifest.json` | 14 entries (`AST-0001`..`AST-0014`), all `source_kind: "placeholder"`, SHA-256 hashes verified 14/14 against on-disk files. |

---

## 3. Measured PICO Emulator Performance

Measured live on `emulator-5554` (`swan_oversea_x86_64`, `2160x2158`, `Pico XRRuntime() 31350.0.65537`, `ANGLE Adreno (TM) 740 / Vulkan 1.3.0 / AMD Radeon(TM) Graphics`), `viewport.use_xr = true` (**stereo**), 60 Hz emulator vsync ceiling:

| Run | Samples | Steady-State FPS (Avg / Median / Min / Max) | Steady Avg Frame Time | Draw Calls | Primitives | Godot `ERROR` Lines |
|---|---|---|---|---|---|---|
| **Run A** (clean boot, 63 s idle) | 63 (`t >= 5s`: `n=59`) | **55.9 / 57.0 / 45.6 / 58.8 FPS** | **17.9 ms** | 248–527 | 18,804–25,096 | 1 (`Text to Speech not initialized.` — fixed before Run B) |
| **Run B** (movement + 2-rail grab + window) | 16 (`t >= 4s`: `n=13`) | **53.3 / 55.1 / 40.9 / 58.0 FPS** | **18.9 ms** | 46–98 | 10,258–12,270 | **0** |

*(Early first-launch pass with directional sun shadows enabled ran at 41.9–55.0 FPS with 768–1,047 draw calls and 43,370–49,662 primitives; disabling sun shadows + decorative `cast_shadow` and setting `DISPLAY_REFRESH_SEC = 0.50` produced the measured numbers above.)*

---

## 4. Verification Results & Evidence Index

### Test Run A — Clean Normal Boot + Real 60 s Idle (`evidence/wave1-runA-logcat.txt`)
- Clean launch with no `verify_input.json` present.
- `[W1] OpenXR initialised; viewport.use_xr = true (stereo)` / `[W1] OpenXR session begun`
- `[COMPUTER] FIRE id=w1_spawn trigger=on_first_spawn display=disp_mid_port dist=2.65m (disp_mid_port=2.65m, disp_win_stbd=5.07m, disp_aft_hatch=2.83m) caption="WELCOME ABOARD. GRAB A RAIL AND PUSH OFF — I'VE GOT THE SHIP."`
- `[COMPUTER] FIRE id=w1_idle_systems trigger=on_idle_60s display=disp_mid_port dist=2.65m ... caption="SYS NOMINAL · LOX 78.4% · CH4 82.1% · ATT P -2.5° R +1.1° Y -0.4°"` (fired genuinely after 60 s idle, reading live `ShipState` boil-off & attitude deadband drift — `pitch=-2.5°`, `yaw=-0.4°` vs baseline `-2.4° / -0.6°`).
- **Screenshots:** `evidence/wave1-emulator-spawn.png` (captured after fresh clean boot with active `w1_spawn` caption), `evidence/wave1-emulator-idle.png` (captured showing live `w1_idle_systems` caption).

### Test Run B — Zero-G Drift, 2-Rail Grab-Push, Crossing Without Clipping, Window View (`evidence/wave1-runB-logcat.txt`)
- Opt-in `user://verify_input.json` (removed cleanly afterward) fed directly into `ZeroGRig._step_locomotion()` (same code path as live OpenXR controllers; zero teleporting).
- **Thumbstick drift:** `(0.00, 1.80, 1.85) → (-1.67, 1.80, -0.40)`, accelerating to `vel = 2.25 m/s` (`drift=false`).
- **Grab #1 (`rail_corridor_port`):** `[FLOAT] GRAB hand=right kind=rail id=rail_corridor_port` — instantly zeroed drift velocity to `0.00 m/s` and fired `w1_first_grab`:
  - `[COMPUTER] FIRE id=w1_first_grab trigger=on_first_grab display=disp_win_stbd dist=0.51m (disp_mid_port=3.79m, disp_win_stbd=0.51m, disp_aft_hatch=5.12m) caption="GOOD. MOMENTUM IS YOURS UP HERE; THE RAILS ARE YOUR BRAKES."`
- **Push-off & frictionless cabin crossing:** `[FLOAT] RELEASE id=rail_corridor_port push_speed=1.56 drift=true` — glided frictionlessly at constant `1.56 m/s` from `x = -0.87, z = -0.91` across the cabin width to `x = +1.99, z = -2.69` (`2.86 m` lateral crossing, zero damping!).
- **Soft cabin bound (zero clipping):** `[FLOAT] SOFT_BOUND hit=wall head=(1.99,1.80,-2.69) r=3.35 max_r=3.35` — cushioned reflection slowed velocity to `0.62 m/s` along the curved bulkhead; max logged 1 Hz head radius was `3.29 m` (limit `3.35 m`).
- **Grab #2 (`rail_window_sill_stbd`, distinct second rail):** `[FLOAT] GRAB hand=right kind=rail id=rail_window_sill_stbd` — braked drift cleanly to `0.00 m/s` right at the panoramic window.
- **Window callout:** `[COMPUTER] FIRE id=w1_window_approach trigger=on_first_window_approach display=disp_win_stbd dist=0.51m ... caption="THAT'S SHACKLETON BELOW US. WE LAND ON THE RIM."`
- **Note on callout trigger order:** Because `w1_first_grab` was queued on Rail #1 and fired after the FIFO queue cleared while crossing toward `disp_win_stbd`, `w1_spawn → w1_first_grab → w1_window_approach` all fired strictly in order; `w1_idle_systems` fired in Run A after 60 s idle.
- **Post-test cleanup:** `files/verify_input.json` deleted via `run-as com.shackleton2030.game rm -f files/verify_input.json`, and `com.shackleton2030.game` relaunched cleanly.
- **Screenshots:** `evidence/wave1-emulator-drift.png`, `evidence/wave1-emulator-window.png` (at starboard window rail showing `w1_window_approach` caption on `disp_win_stbd` + glowing rail), `evidence/wave1-emulator-window-hero.png` (centered unobstructed window view showing Moon, Earth, stars, and glowing `rail_window_sill_center`).

### APK Packaging & Manifest Checks
- `game/build/shackleton-wave1.apk` (`78,343,655` bytes initial export; confirmed via Python `zipfile` containing `assets/data/callouts_wave1.json`, all 4 imported `w1_*.wav` `.sample` assets, `AndroidManifest.xml`, and `lib/arm64-v8a/libopenxr_loader.so`).
- `pipeline/manifest.json`: **14/14** entries verified `source_kind: "placeholder"` with exact matching SHA-256 hashes.

### Evidence Files
- `evidence/wave1-desktop-spawn.png`
- `evidence/wave1-emulator-spawn.png`
- `evidence/wave1-emulator-idle.png`
- `evidence/wave1-emulator-drift.png`
- `evidence/wave1-emulator-window.png`
- `evidence/wave1-emulator-window-hero.png`
- `evidence/wave1-runA-logcat.txt`
- `evidence/wave1-runB-logcat.txt`
- `evidence/wave1-verify-input.json` (used for Run B; NOT active on device)
- `evidence/wave1-verify-window-pose.json` (used for hero window capture; NOT active on device)

---

## 5. Blockers Hit (Verbatim)

**Unresolved blockers:** None.

**Resolved transient issues encountered during build/verification (verbatim):**
1. Concurrent Step 0 baseline git commit race:
   `error: short read while indexing game/export_presets.cfg`
   `fatal: adding files failed`
2. Godot Android export non-fatal warnings (same as Step 0):
   `WARNING: Property not found: 'xr/openxr/extensions/hand_tracking'.`
   `ERROR: No project icon specified. Please specify one in the Project Settings under Application -> Config -> Icon`
   `ERROR: EditorSettings not instantiated yet when getting setting "export/android/shutdown_adb_on_exit".`
3. Android emulator guest has no TTS engine (`pm list packages` showed no TTS/speech service):
   `12-23 01:51:54.011  4066  4121 E godot   : ERROR: Text to Speech not initialized.`
   Resolved by guarding `DisplayServer.tts_get_voices()` with `OS.get_name() != "Android"` in `game/scripts/ship_computer.gd` and playing the bundled `w1_idle_systems_fallback.wav` cleanly (Run B logged `0` Godot errors).
4. Launching `start-emulator.bat` via non-daemon PowerShell exited QEMU when the command returned (`adb.exe: device 'emulator-5554' not found`). Resolved by launching `emulator.exe` directly with `IsDaemon: true`.
5. Godot's `XRServer` overwrites `XRController3D.position` each frame in OpenXR mode, causing the first Run B synthetic push-off scripts to log `push_speed=0.00`. Fixed in `game/scripts/zero_g_rig.gd` by accumulating synthetic verify positions in `_verify_left_pos` / `_verify_right_pos` (real OpenXR controllers were unaffected).

---

## 6. Decisions Not Specified by the PRD (Flagged Explicitly)

1. **Cabin interior dimensions (`7.8 m` dia × `4.2 m` H, 24 segments):** Inside the `9 m` outer HLS hull diameter from `FACTS.md` (~`614 m³` bay), one generous deck of ~`200 m³` makes the anti-Orion scale jump unmistakable while staying fast in GL Compatibility.
2. **Panoramic 3-bay window arc (`-45°..+45°`, `y = 1.15..2.85 m`):** Gives an uninterrupted hero view of the Moon below and Earth above while echoing the interior float anchor mood.
3. **3 diegetic crew display placements:** `disp_mid_port` (`(-1.12, 1.82, -0.55)`, nearest at spawn), `disp_win_stbd` (`(2.12, 1.82, -2.75)`, nearest at window), and `disp_aft_hatch` (`(2.65, 1.85, 2.85)`, flanking the Orion docking hatch).
4. **Procedural Earth placeholder shader:** `C:\Users\senti\shackleton-handoff\reference-pack\` contained no equirectangular Earth texture (only an Orion solar-array photo), so `EarthPlaceholder` uses a GLSL shader with south-pole-up inversion, procedural landmasses/clouds, Rayleigh limb glow, and live `sun_dir` terminator — registered in `pipeline/manifest.json` as `source_kind: "placeholder"` (`AST-0009`).
5. **Offline Windows TTS placeholder `.wav` clips:** Because the PICO emulator guest has no Android TTS package installed, the 4 Wave 1 callout voices were synthesized offline with Windows `System.Speech` (`Microsoft Zira Desktop`) and bundled as `source_kind: "placeholder"` WAVs (`AST-0011`..`AST-0014`).
6. **Scaled far-field Moon & Earth coordinates:** `MoonPlaceholder` (`radius=175 m` at `(2, -165.5, -128)`) and `EarthPlaceholder` (`radius=4.6 m` at `(4.5, 10.6, -92)`) per PRD §A2 / SF-13 logged scaled far-field rule.
7. **Single-controller emulator mapping:** When only one controller is active (as observed in Step 0), its thumbstick drives planar drift (`primary`); when both controllers are active, left stick drives planar drift and right stick Y drives vertical thrust.
8. **Directional sun shadow pass disabled in Wave 1:** Turned off after measuring `41.9–55.0 FPS` (`768–1,047` draw calls) on the emulator, improving steady-state performance to `55.9 FPS` avg (`248–527` draws idle; `46–98` draws near window). Re-enable/tune on headset hardware or Wave 4 lighting pass.
9. **Package ID & local `git init`:** Used `com.shackleton2030.game` (replacing `com.shackleton2028.step0`) and initialized a local git repository at `C:\Users\senti\shackleton-2028\` with zero remote pushes.
10. **Run A not re-executed after 2-line Run B fix:** The final `zero_g_rig.gd` (`_verify_*_pos` accumulator) and `ship_computer.gd` (`OS.get_name() != "Android"` guard) changes did not touch cabin geometry, materials, lights, or FPS cost; Run A stands as the 60 s idle + FPS measurement, and Run B + fresh spawn capture verified the rebuilt final APK with zero Godot errors.
