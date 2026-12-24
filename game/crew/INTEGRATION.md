# crew/ integration

## Use
```gdscript
var a: Astronaut = preload("res://crew/astronaut.tscn").instantiate()
a.accent_color = Color(0.20, 0.34, 0.62)
a.position = seat_anchor          # floor point below the seat centre
add_child(a)
a.set_pose("seated_orion")        # also safe before add_child
a.set_look_target(player_head_world_pos)
```
`initial_pose` (export, default "stand") can be set instead of calling `set_pose`.
The folder can live anywhere; script paths are relative.

## Interface
| Item | Behaviour |
|---|---|
| `signal pose_changed(pose_name)` | Emitted on an actual change. Same or unknown pose emits nothing (unknown also warns). |
| `set_pose(name)`, `get_pose()` | Snap, no cross-fade. Outside the tree the pose is stored and applied on entry. |
| `set_look_target(pos)`, `clear_look_target()` | World position. Yaw +/-60, pitch +/-25, eased. Call again if the target moves. |
| `set_accent(color)`, `accent_color` | Per instance. |
| `EyePoint`, `ChestPoint` | Root children, updated every frame (they follow pose, idle and head turn). Visor faces EyePoint's -Z. |

Extra exports: `initial_pose`, `seated_eye_height` (1.16), `foot_plate_height` (0.09), `idle_enabled`.
The three pose exports are read when a pose is applied, so set them before `add_child`.

## Poses and anchors (root space, metres, idle off, looking forward)
| Pose | EyePoint | ChestPoint | Width | Z extent (front .. back) |
|---|---|---|---|---|
| seated_orion | (0, 1.160, 0.060) | (0, 0.984, -0.050) | 0.66 | -0.58 .. 0.52 |
| seated_hls | (0, 1.160, -0.045) | (0, 0.937, -0.120) | 0.66 | -0.58 .. 0.44 |
| float | (0, 1.651, -0.211) | (0, 1.399, -0.236) | 0.85 | -0.28 .. 0.32 |
| stand | (0, 1.670, -0.173) | (0, 1.415, -0.215) | 0.79 | -0.23 .. 0.33 |

Standing height 1.85 m. Seated helmet top 1.34 m.

## Cost per figure
- 18,588 triangles seated, 18,312 otherwise (harness hidden). Six: at most 111,528.
- 3 materials. Suit and visor are shared by all figures; accent is one per instance.
- One mesh and one 15-bone skeleton, meshes shared between instances.
- Draw calls measured for six figures with four accent colours, no shadows:
  Compatibility 24 seated / 18 standing; Mobile 12 seated / 6 standing.
- GPU skinning runs while idle motion is on. Shadow casting is left at Godot's default (on);
  turn it off on `Skeleton/Body` and `Skeleton/Harness` if the cabin is over budget.

## Judgment calls
1. **Seat geometry versus suit height.** A 1.85 m figure on a 0.55 m pan would put the eyes
   well above 1.16 m. I kept 1.16 exactly, reclined the torso (18 deg Orion, 8 deg HLS) and
   shortened the soft waist by about 12-15 cm. The helmet stays level.
2. **Backpack and couch.** The PLSS reaches z = +0.52 (Orion) / +0.44 (HLS) behind the anchor.
   It will pass into any seat back closer than that. Check this first in the Orion package.
3. **Foot plate.** No height was given; soles sit at 0.09 m.
4. **HLS eye height.** Not given; same 1.16 m as Orion.
5. **Thighs** sink about 2 cm into a flat 0.55 m pan, as into a cushion.
6. **Float** keeps the origin at floor level under the figure, with toes just above it. Idle bob is
   +/-2.2 cm, so raise the instance a few cm or more in the cabin.
7. **Visor** uses `scripts/visor.gdshader`, which fakes a sky, horizon and two lamps so it reads
   as a mirror without a reflection probe. That light does not dim with the scene: lower the
   `reflection` uniform (default 0.55) for dark cabins. It looks brighter in Mobile than in
   Compatibility.
8. `class_name Astronaut` is registered globally; rename it if the game already uses that name.
9. **Authenticity.** Real Orion crews wear orange launch-and-entry suits, not EVA suits with
   backpacks. This follows the brief (white EVA suit everywhere).
