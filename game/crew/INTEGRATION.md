# crew/ integration (v5: walk + reflective visor)

## Check these after dropping it in
1. **Feed the real ground speed.** Move the root along its own -Z and pass the same speed to
   `set_locomotion`. If the two differ, the feet slide.
2. **Visual layers 11-20 are now reserved for astronauts.** Each instance sits on one of them.
   Your cameras and lights must include these layers (the Godot default does).
3. **Your own ReflectionProbes** will also affect the visor unless you clear layers 11-20 from
   their `reflection_mask`. Do that for any probe that covers a crew member.
4. **Frame time on device.** Each visor probe re-renders the scene around it. This is unmeasured.
5. Seat fit is unchanged from v4 (no geometry or seated pose changed).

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
| `set_locomotion(speed_mps)` | **New.** Walks him at this ground speed, 0 to 2.5 (negative counts as 0; above 2.5 is clamped). Call on change or every frame. |
| `EyePoint`, `ChestPoint` | Root children, updated every frame (they follow pose, idle and head turn). Visor faces EyePoint's -Z. |

Extra exports: `initial_pose`, `seated_eye_height` (1.16), `foot_plate_height` (0.09), `idle_enabled`.
The three pose exports are read when a pose is applied, so set them before `add_child`.

## Walking
```gdscript
crew.position += -crew.global_transform.basis.z * speed * delta   # your movement
crew.set_locomotion(speed)                                        # his legs
```
- Above 0.05 m/s he walks. From any other pose he first switches to `stand` (emits `pose_changed`).
- Idle to walk blends over 0.28 s. At 0 he settles back to idle in 0.35 s.
- Turning the root leans the torso into the turn (up to 8 degrees) and keeps planted feet in place.
- `set_pose` wins at once, and holds until the next `set_locomotion` with a speed above 0.05.
  If you call `set_locomotion` every frame, send 0 (or stop calling) while he is posed.
- `get_pose()` reports `stand` while walking. `EyePoint` bobs with the gait.
- The ground is assumed flat at the root's height. There is no terrain foot IK.

## Visor reflection
A `VisorProbe` (ReflectionProbe) child follows his head. It reflects sky, terrain, structures and
other crew within `visor_range`; it skips his own suit.

| Export | Default | Meaning |
|---|---|---|
| `visor_reflections` | true | Off: the visor falls back to your sky or your own probes. |
| `visor_update_hz` | 10 | Refresh requests per second. 0 redraws every frame: expensive, and black on Compatibility. |
| `visor_range` | 200 | Probe far distance, metres. Set before `add_child`. |

Refreshes are spread over frames and queued between astronauts. With six, a visor was current
within 1.5 s of the whole crew turning round (at 60 fps). Under a black lunar sky the visor is
dark except for what is lit in front of him.

## Poses and anchors (root space, metres, idle off, looking forward)
| Pose | EyePoint | ChestPoint | Width | Z extent (front .. back) |
|---|---|---|---|---|
| seated_orion | (0, 1.160, 0.060) | (0, 0.984, -0.050) | 0.65 | -0.58 .. 0.52 |
| seated_hls | (0, 1.160, -0.045) | (0, 0.937, -0.120) | 0.65 | -0.58 .. 0.44 |
| float | (0, 1.651, -0.211) | (0, 1.399, -0.236) | 0.86 | -0.28 .. 0.32 |
| stand | (0, 1.670, -0.173) | (0, 1.415, -0.215) | 0.79 | -0.24 .. 0.33 |

Standing height 1.85 m. Seated helmet top 1.34 m.

## Cost per figure
- 23,350 triangles seated, 23,074 otherwise (harness hidden). Six: at most 140,100.
- 5 materials: suit, visor, fabric and rubber are shared by all figures; accent is one per instance.
- One mesh and one 15-bone skeleton, meshes shared between instances.
- Draw calls measured for six figures with four accent colours, no shadows:
  Compatibility 36 seated / 30 standing (v2: 24 / 18); Mobile 12 seated / 6 standing (unchanged).
  These counts do **not** include the visor probe's own render passes, which the counter omits.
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
7. **Visor** is a plain gold metal in `scripts/visor.gdshader` (`tint`, `smoothness`). The old
   painted sky and lamps, and their `reflection` uniform, are gone.
8. `class_name Astronaut` is registered globally; rename it if the game already uses that name.
9. **Tether skinning.** It is the one part bound to two bones (hips and left thigh), so the hooks
   stay on the thigh in every pose. Re-check it if you add poses with very different hip angles.
10. **Display glass** is a matte near-black. A glossy one would have needed a sixth material.
11. **Authenticity.** Real Orion crews wear orange launch-and-entry suits, not EVA suits with
   backpacks. This follows the brief (white EVA suit everywhere).
