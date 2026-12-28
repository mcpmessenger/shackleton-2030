# Wave 2.4 verification snapshot — Shackleton 2030

## Scope choice

The repository has no standalone Wave 2.4 work-order or PRD file. This pass treats the latest Wave 2.4 source changes and matching `evidence/wave24-*` files as `WO-W2-WAVE24`: a real Orion capsule flight scene, an overhead axial Orion-to-HLS tunnel, and the HLS ceiling hatch integration. This choice is recorded in each affected `gate_records` entry in `pipeline/manifest.json`.

## Result

**PARTIAL — integration is present; release gates remain open.** The existing emulator logs show the real Orion scene advancing through ascent, SRB separation, MECO, HLS window reveal, and docking capture. The overhead capsule/tunnel and the HLS ceiling hatch load in the handoff path. The Orion flight log reports missing `res://media/pad.ogv`; booster separation media is registered.

| Gate | Result | Evidence |
|---|---|---|
| Orion beat progression and HLS capture | PASS | `evidence/wave24-beat4-logcat.txt` logs capsule attitude, SRB separation, MECO, HLS reveal at 79.9 m and 17.9 m, and docking capture. |
| Overhead capsule and axial hatch integration | PARTIAL | `evidence/wave24-two-way-traverse-logcat.txt` logs capsule mating and both hatches opening. It does not log tunnel entry or cabin arrival, so a full two-way traverse is not demonstrated by this capture. |
| XR handoff | FIX IMPLEMENTED, NOT VERIFIED | The captured log has `Viewport marked with use_xr but current camera is not an XRCamera3D` and `rb->get_view_count() != p_camera_data->view_count` at Beat 5 to cabin handoff. `game/scripts/main.gd` now keeps the menu XR camera attached until the cabin `XRCamera3D` becomes current, then detaches the hidden menu rig. A fresh runtime check could not be run here. |
| Performance | FAIL | Orion ascent/tunnel samples are mostly 14–28 FPS in the supplied logs. The standalone cabin sample climbs to the high 40s/50s after startup, but does not demonstrate the new Orion tunnel at the 42.5 FPS baseline. |
| Fresh local build | NOT RUN | `godot` and `adb` are not available on PATH in this shell session. The recorded evidence is from prior emulator runs. |

## Source and manifest

Updated manifest hashes and gate records for the Wave 2.4 modified scripts. The XR handoff ordering fix is recorded as implemented but unverified; performance and full two-way traverse remain open.
