# optimus_player

Humanoid robot player character for Godot 4.8. All geometry is built in code.
No models, textures, animation files or autoloads.

| | |
|---|---|
| Triangles | **11,972** (budget 12,000) |
| Height | 1.73 m, eye height 1.62 m standing, 1.248 m seated |
| Materials | 4 `StandardMaterial3D` (off-white shell, matte black, gloss faceplate, pale-blue band) |
| Draw calls | 30 surfaces per pass, before shadow passes and stereo |
| Origin / axes | floor between the feet, forward = -Z, +X = robot's right |

## Files
- `optimus_player.gd`: `class_name OptimusPlayer extends Node3D`
- `test_optimus.tscn`, `test_optimus.gd`: headless test (48 checks)
- `test_output.txt`: output of the last test run
- `PACKAGE.md`: this file

## Quick start
```gdscript
var bot := OptimusPlayer.new()
player_root.add_child(bot)
bot.set_first_person(true)
```

Every frame:
```gdscript
bot.set_move_speed(forward_speed_mps)
bot.set_look_pitch(camera.rotation.x)          # + is up
```

Run the test (folder may sit anywhere inside the project):
```
godot --headless --path <project> res://optimus_player/test_optimus.tscn
```
Exit code is 0 when all checks pass, 1 otherwise.

## Interface

| Method | Behaviour |
|---|---|
| `set_first_person(enabled: bool)` | Hides head, faceplate and neck from the player camera only. |
| `set_move_speed(mps: float)` | Signed forward speed, clamped to -2.0..3.0. Negative walks backward. 0 eases to idle. |
| `set_look_pitch(radians: float)` | Neck and head tilt, clamped to -0.75..+0.55 rad. |
| `set_seated(seated: bool)` | 1.1 s blended sit or stand. Walking is ignored while seated. |
| `get_eye_height() -> float` | 1.62 standing, 1.248 seated, blends during the transition. |

Additional helpers:

| Member | Behaviour |
|---|---|
| `get_eye_position(look_pitch := 0.0) -> Vector3` | Suggested camera position, local space. |
| `is_first_person()`, `is_seated()`, `is_pose_settled()` | State queries. |
| `get_triangle_count() -> int` | Counted from the live meshes. |
| `advance(delta)` | Manual stepping, only if you disable processing. |
| `first_person_camera: Camera3D` | Optional. Defaults to the viewport's current camera. |
| `head_layer: int = 20` | Visual layer used to hide the head. Set before first person. |

## Integration notes

### The robot does not move itself
It animates in place. Your controller moves and turns the parent node, and passes
the matching speed. Planted feet stay put when the speed you pass equals the real
speed. There is no strafe or turn-in-place cycle.

### First person and mirrors
In first person the head and neck move to visual layer 20, and that layer is
removed from the player camera's `cull_mask` (restored on `false`). Other cameras
still see the head, so a mirror needs no extra setup. Two cautions:
- If your mirror camera copies the player camera's `cull_mask`, turn layer 20 back
  on for it: `mirror_cam.set_cull_mask_value(20, true)`.
- Don't use layer 20 for anything else, or change `head_layer`.

The head still casts a shadow.

### Camera placement (please read)
The camera must sit **in front of** the body axis, or the chest hides the legs.

- **Flat screen:** set `camera.position = bot.get_eye_position(pitch)` each frame.
  It swings the camera forward and down on the neck as you look down.
  `get_eye_height()` stays 1.62 / 1.248 regardless of pitch.
- **VR:** the headset drives the camera. Place the robot so its origin is about
  0.11 m behind the headset (toward +Z), and yaw it with the head or play space.
  The robot does not follow real-world crouching or hand controllers; arms are
  procedural only.
- Use `camera.near = 0.05`.

### Chair placement
Feet stay at the origin and the hips move **back**, so put the chair behind the
robot's position (local coordinates):

| Part | Where |
|---|---|
| Seat top | y = 0.46 |
| Seat centre | z = +0.43 (keep the front edge at z >= +0.10, clear of the shins) |
| Backrest front face | z >= +0.54 |

To seat the robot in an existing chair, place the robot 0.43 m from the seat
centre toward the direction the chair faces, then call `set_seated(true)`.
The seated camera z is included in `get_eye_position()`.

### Other
- Meshes have no collision shapes; add your own capsule.
- Left and right are separate meshes, with no skinning. Parts are rigid and
  overlap at joints.
- Tested on Godot 4.8 stable, Linux: headless logic tests, plus renders with the
  Compatibility renderer (software GPU). Not tested on a headset, or with the
  Mobile or Forward+ renderers.
