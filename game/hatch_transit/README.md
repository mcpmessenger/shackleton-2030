# Hatch Transit (Godot 4.8, GDScript only)

A real-time, in-world hatch passage. The player is never teleported, and no
camera is ever read or moved.

## Install

Copy the `hatch_transit/` folder to your project root, so it sits at
`res://hatch_transit/` (the scenes use that path). The `project.godot` next to
it in the zip is only for running the demo on its own.

Demo: open the zip's root folder in Godot 4.8 and press F5. Click to look,
WASD to move, E to interact, Esc to free the mouse. The demo is silent; the
on-screen log shows each cue and signal with a timestamp.

## Files

| File | Purpose |
|---|---|
| `hatch_wall.tscn`, `hatch_floor.tscn` | Baked hatch assemblies |
| `hatch_assembly.gd` | Door, light strip, lamp, labels, spill light |
| `hatch_transit.gd` | Transit controller |
| `hatch_transit_demo.tscn`, `hatch_transit_demo.gd` | Demo rooms and HUD |
| `demo_player.gd` | Capsule player proxy |
| `tools/build_hatch.gd` | Regenerates the two baked scenes |
| `tools/test_transit.gd` | Headless end-to-end checks |

    godot --headless --path . -s res://hatch_transit/tools/build_hatch.gd
    godot --headless --path . --fixed-fps 60 -s res://hatch_transit/tools/test_transit.gd

## Triangle counts (budget 4,000 per variant)

| Variant | Mesh triangles |
|---|---|
| Wall | **1,568** |
| Floor | **1,408** |

These exclude the two `Label3D` plates, whose geometry Godot generates at run
time (it depends on the text length).

## Assembly

- `set_light_state(state)`: `"standby"` (amber), `"opening"` (white), `"clear"`
  (green), `"cycle"` (pulsing amber). `"amber"`, `"white"`, `"green"` also work.
- `destination_text`: label on the forward-entry side (wall +Z, floor top).
- `destination_text_back`: label on the other side (wall -Z, floor underside).
- Also: `set_lamp_state("off"|"amber"|"green")`, `set_spill_side(±1)`,
  `open_door()`, `close_door()`, `get_open_amount()`, `is_door_moving()`,
  `is_in_doorway(pos)`; signals `door_opened`, `door_closed`.

Origins: wall = floor level, centre of the opening, passage along Z. Floor =
centre of the opening at the upper floor's surface; the door slides toward +X.

Space to leave in your level (local coordinates):

- Wall: x -0.68 to 1.58, y 0 to 1.78, z ±0.15 (the door pocket is on +X).
- Floor: x -0.6 to 1.5, z ±0.65, y -0.2 to 0 (handles and labels stand proud).

## Controller

### Exports

| Export | Default | Meaning |
|---|---|---|
| `from_id`, `to_id` | `""` | Location ids for the forward direction |
| `destination_text` | `""` | Written to the forward-side label (if not empty) |
| `path_points` | `[]` | Player-origin waypoints, **local to the controller**, entry side first |
| `glide_speed` | `0.8` | **Peak** speed, m/s |
| `hold_seconds` | `0.0` | Amber cycle beat before the glide |
| `bidirectional` | `true` | Allow the passage from the exit side too |
| `return_destination_text` | `""` | Written to the back label |
| `hatch_path` | `..` | The assembly node |
| `zone_center`, `zone_size` | `(0,0.8,0)`, `(1.9,1.9,2.4)` | Trigger box, local |
| `interact_action` | `"interact"` | InputMap action that activates |
| `cancel_actions` | `move_forward/back/left/right` | InputMap actions that cancel |

### Signals

- `transit_started(from_id, to_id)`: on activation, and again on a resume.
- `transit_completed(to_id)`: only after the door has sealed with the player on
  the destination side.
- `cue(name)`.

On a return trip the ids swap, so `transit_completed` reports `from_id`.

### Cue names

| Cue | When |
|---|---|
| `door_servo` | The door starts moving, opening **or** closing |
| `cycle` | The hold begins |
| `seal` | The door hits closed |
| `arrive` | Right after `transit_completed` |

### Methods

`activate()`, `can_activate()` (drive your prompt from this), `cancel()`, and
the `state` property.

## Player carry contract

One node in group `player`, a `Node3D` or subclass, with:

```gdscript
func begin_carry() -> void            # stop locomotion, gravity and collision
func carry_to(position: Vector3) -> void  # set the GLOBAL position of the player origin
func end_carry() -> void              # restore everything, velocity zero
```

- The origin is the player's **feet**, at floor level.
- `carry_to` is called once per physics tick between begin and end.
- Keep head and mouse look running during a carry.
- `end_carry` can happen at any point on the path, including in mid-air.
- Optional: `get_move_input() -> Vector2`. Length above 0.2 cancels, for
  thumbsticks or locomotion that does not use the InputMap.
- While carrying, the controller sets the player meta `hatch_carrier`, so two
  hatches cannot carry at once.

VR: apply `carry_to` to the XR origin, offset so the head stays where it is
relative to the body. Do not write to the camera.

## Integration

1. Instance `hatch_wall.tscn` or `hatch_floor.tscn` at the hatch point.
2. Add a `Node3D` child and attach `hatch_transit.gd`.
3. Set `from_id`, `to_id`, the two destination texts, `path_points`, and
   `hold_seconds` for an airlock. A floor hatch also needs `zone_center` and
   `zone_size` to cover both decks (copy the demo's values).
4. Connect `transit_completed` to your objective events, and `cue` to audio.
5. Make `interact` and the movement actions exist, or set the exports to yours,
   or call `activate()` from your controller button.

## Choices made where the brief was open

- **Both directions from one controller.** It reverses the path when you start
  from the far side. This added the back label and two exports.
- **Speed is capped, not averaged.** The eased glide never exceeds
  `glide_speed`, which makes it heavier and slower. In the demo a wall passage
  takes about 5.4 s and the floor/airlock passage about 12.8 s, from activation
  to seal. Set `glide_speed = 1.2` for a 0.8 m/s average.
- **Door:** 1.2 s travel with a 1.5 % rebound at the stop. The floor panel
  first drops 4 cm to unseat, then slides.
- **Door never closes on the player.** Stepping into the opening reopens it.
- **Cancel** leaves the door open while you stay in the zone. Interact resumes
  in the same direction. Movement held at the start of the glide cancels it.
- **Approach:** the glide starts from where you stand, goes to the first path
  point, then follows the path.
- **Zone test** is a box check on the player origin, so no physics layers need
  configuring.

## Limits to check in your game

- **Head clearance.** The wall opening is 1.6 m and the path is flat. The demo
  eye height is 1.5 m. A standing VR player with eyes above about 1.55 m will
  see the lintel pass through their head. Options: a lower seated or crouched
  rig, or a dip in `path_points` (this moves the player vertically).
- **Gravity after a floor cancel** is your player's job. The proxy falls (at
  3.5 m/s²) to whichever deck is below, which can be the destination; no
  `transit_completed` fires for a fall.
- **Comfort.** The floor passage is a slow vertical move in VR, with sharp
  corners in the demo path. Try it on the headset.
- **Performance.** Each open hatch has one shadow-casting spot light. Turn off
  `shadow_enabled` on `Spill` if it costs too much.
- **Not tested** on a headset or with the Mobile renderer. Checks and
  screenshots were run on Linux with the Compatibility renderer, no GPU.
