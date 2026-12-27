# Shackleton 2030 — 0.13.0 Visor & Reflection Report

**Build:** `0.13.0` (`versionCode 39`, `game/export_presets.cfg`)
**Target:** `com.shackleton2030.game` on PICO Emulator (`emulator-5554`)

---

## 1. RobotUnit (`game/scripts/robot_unit.gd`)
- **Mesh & Budget:** Procedural Optimus-class humanoid built in GDScript: white shell panels over black frame/joints, smooth head with a single glossy black visor faceplate.
  - Measured at runtime: `[ROBOT] MODEL tris=3228 height=1.73` (budget `<= 12,000` tris, `~1.73 m` height).
- **Render Layers & First-Person View:**
  - Body, torso, arms, and legs use render layer `1` (`LAYER_BODY`), visible to both main and mirror cameras.
  - Neck, head, and visor use render layer `2` (`LAYER_HEAD`), culled from main FP cameras (`ZeroGRig.camera.cull_mask = 1 | 4`, `Main.menu_cam.cull_mask = 1 | 4 | 8`), and rendered by mirror cameras.
  - First-person body offset `-0.16 m` behind the camera cleanly shows torso, legs, and feet when looking down with zero visor/head clipping.
- **Hands & Arms:**
  - Wired into `ZeroGRig` (`game/scripts/zero_g_rig.gd`) and `SurfaceScene` (`game/scripts/surface_scene.gd`).
  - Legacy disembodied float gloves/rings (`_left_visual`, `ring` in `zero_g_rig.gd`) hidden; 2-bone analytical IK poses `RobotUnit` arms during active controller/grab input and canister carry, with subtle servo idle sway/head settle when idle.
- **Unit HUD Exclusion:** `UnitHudPanel` moved to render layer `8` (`_set_layer_recursive(panel, 8)`) so the HUD tablet does not appear inside mirror reflections.

---

## 2. Mirror Panels (`game/scripts/mirror_panel.gd`, `game/scripts/surface_scene.gd`)
- **Architecture & Budget:**
  - Three `MirrorPanel` instances with `SubViewport` + `Camera3D` + slim bezel frame:
    - Measured at runtime: `[MIRROR] BUILT count=3 total_tris=162` (budget `<= 1,500` tris).
    - Resolution: `320x320` for `cabin` and `airlock` (`cam_far = 20.0`, `cull_mask = 1 | 2` culling exterior layer `4`), `384x384` for `surface` (`cam_far = 4600.0`, `cull_mask = 1 | 2 | 4`). All `<= 640x640`.
  - **Near-plane wall clipping:** `_cam.near = maxf(0.08, d + 0.04)` clips the bulkhead/wall behind the mirror plane.
  - **Idle vs Active:** Inactive panels set `SubViewport.UPDATE_DISABLED` and display a dark glossy metal plate (`metallic = 0.94, roughness = 0.07, clearcoat = 1.0`). Only one active zone updates at a time (`UPDATE_ONCE` throttled at `~22 Hz` / `0.045 s`).
- **Three Non-Overlapping Zones:**
  1. `cabin` (Deck 1): Aft bulkhead `(0.0, 39.38, -1.11)` facing `+Z`, zone `x=-1.55..1.55, y=37.5..40.5, z=-1.15..0.55`.
  2. `airlock` (Deck 2): Starboard wall `(1.22, 36.38, 3.60)` facing `-X`, zone `x=-1.26..1.26, y=34.5..37.5, z=2.72..4.50`.
  3. `surface`: Stanchion beside elevator `(6.2, y+1.38, 3.8)` angled `184 deg` facing `-Z` clear of HLS hull, zone `x=4.2..8.2, y=-2.0..4.0, z=0.8..4.2`.

---

## 3. Emulator Verification (`emulator-5554`, real OS input)
- **Logs observed (`adb logcat -s godot`):**
  - `[ROBOT] MODEL tris=3228 height=1.73`
  - `[MIRROR] BUILT count=3 total_tris=162`
  - `[MIRROR] ACTIVE panel=cabin res=320x320` -> `[MIRROR] IDLE panel=cabin`
  - `[MIRROR] ACTIVE panel=airlock res=320x320` -> `[MIRROR] IDLE panel=airlock`
  - `[MIRROR] ACTIVE panel=surface res=384x384`
  - Zero GDScript `SCRIPT ERROR` or Godot runtime `ERROR` lines in the verified 0.13.0 run.
- **Measured Performance (`[W2] beat=surface`):**
  - Idle (mirror zones inactive): `43.6–58.8 fps` (`draws=14..148`, `prims=22,562..30,668`; brief per-second dips during `BeatPanel` HUD refresh cycles).
  - `cabin` mirror active: `30.8–36.6 fps` steady-state (`t=11.1..14.2`).
  - `surface` mirror active: `37.6–45.4 fps` (`38.6–50.0 fps` in zone at `t=449.5..453.6`).
  - `airlock` mirror active: `17.8–24.6 fps` (`draws=252..346`, `prims=96,212..97,734`) due to `_hls_main` geometry sharing layer `1` in the `airlock` camera frustum.
- **Visual Checks (PICO Emulator screenshots):**
  - `cabin_mirror_clean.png`: `RobotUnit` white-shell torso, articulated black joints, smooth head with glossy black visor, and Deck 1 cabin behind it.
  - `fp_lookdown_clean.png` & `cabin_zero_g_lookdown.png`: FP torso/legs/feet and `RobotUnit` arm visible with zero visor clipping and zero legacy float gloves.
  - `airlock_mirror_clean.png`: Airlock mirror reflecting airlock wall/console interior.
  - `surface_mirror_centered2.png` / `surface_mirror_direct.png`: Surface mirror reflecting lunar horizon and black sky.

---

## 4. Files Changed
- `game/scripts/robot_unit.gd` (new)
- `game/scripts/mirror_panel.gd` (new)
- `game/scripts/zero_g_rig.gd` (wired `RobotUnit`, culled `LAYER_HEAD`, hid legacy float glove/ring)
- `game/scripts/surface_scene.gd` (wired `RobotUnit`, built 3 `MirrorPanel`s + zones, exterior layer `4`, HUD layer `8`)
- `game/scripts/main.gd` (`menu_cam.far = 5000.0`, `menu_cam.cull_mask = 1 | 4 | 8`)
- `game/export_presets.cfg` (`0.13.0` / `versionCode 39`)
- `VISOR-REPORT.md` (new)
