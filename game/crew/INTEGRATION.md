# crew/ integration (v3)

## Re-verify after dropping in v3
1. **Orion couch fit.** Backpack depth is unchanged (z 0.520 Orion, 0.442 HLS, identical to v2), but
   its surfaces changed: recessed panels, tank bands, a side vent and a whip antenna. The antenna
   tip stays forward of the rear face and below helmet top. Check it against headrests or canopy parts.
2. **Left side of each seat.** The tether and its hooks hang outside the left hip, out to x = -0.249,
   and come down to y = 0.558 (8 mm above a 0.55 pan). Check armrests and side bolsters.
3. **Chest clearance.** The chest controls stand up to 22 mm proud of the old box face. Check any
   panel or reach volume close to the chest.

The interface, node layout, anchors, poses and idle motion are unchanged.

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
| seated_orion | (0, 1.160, 0.060) | (0, 0.984, -0.050) | 0.65 | -0.58 .. 0.52 |
| seated_hls | (0, 1.160, -0.045) | (0, 0.937, -0.120) | 0.65 | -0.58 .. 0.44 |
| float | (0, 1.651, -0.211) | (0, 1.399, -0.236) | 0.86 | -0.28 .. 0.32 |
| stand | (0, 1.670, -0.173) | (0, 1.415, -0.215) | 0.79 | -0.24 .. 0.33 |

Standing height 1.85 m. Seated helmet top 1.34 m.

## Cost per figure
- 24,626 triangles seated, 24,350 otherwise (harness hidden). Six: at most 147,756.
- 5 materials: suit, visor, fabric and rubber are shared by all figures; accent is one per instance.
- One mesh and one 15-bone skeleton, meshes shared between instances.
- Draw calls measured for six figures with four accent colours, no shadows:
  Compatibility 36 seated / 30 standing (v2: 24 / 18); Mobile 12 seated / 6 standing (unchanged).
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
9. **Tether skinning.** It is the one part bound to two bones (hips and left thigh), so the hooks
   stay on the thigh in every pose. Re-check it if you add poses with very different hip angles.
10. **Display glass** is a matte near-black. A glossy one would have needed a sixth material.
11. **Authenticity.** Real Orion crews wear orange launch-and-entry suits, not EVA suits with
   backpacks. This follows the brief (white EVA suit everywhere).
