# starship_rover_chairs

Two VR chair models for Godot 4.8. GDScript only, no plugins, no external assets,
no logos or text.

## Files

| File | What it is |
|---|---|
| `starship_chair.tscn` | Starship crew chair, baked geometry and materials, no dependencies |
| `rover_chair.tscn` | Rover chair (instance twice), baked, no dependencies |
| `chairs_demo.tscn` | Both chairs on a floor grid with seated 1.8 m reference figures |
| `chairs_demo.gd` | Demo only: draws the grid and builds the figures from each `SitAnchor` |
| `tools/build_chairs.gd` | Optional: regenerates the two chair scenes. Not needed at runtime |
| `README.md` | This file |

Copy the whole folder anywhere in your project. Internal references are relative.
There is deliberately no `project.godot`, so Godot will not treat the folder as a
separate project. Open `chairs_demo.tscn` and run it with "Run Current Scene".

## Interface

Units are meters. Origin is the floor-mount centre at y = 0. The occupant faces -Z.

```
StarshipChair (Node3D)          RoverChair (Node3D)
  Mesh (MeshInstance3D)           Mesh (MeshInstance3D)
  ArmrestLeft (MeshInstance3D)    Body (StaticBody3D)
  ArmrestRight (MeshInstance3D)     CollisionShape3D (BoxShape3D)
  Body (StaticBody3D)             SitAnchor (Marker3D)
    CollisionShape3D (BoxShape3D)
  SitAnchor (Marker3D)
```

### SitAnchor

| Chair | Position | Meaning |
|---|---|---|
| Starship | (0, 0.48, 0.07) | point on the cushion under the hips |
| Rover | (0, 0.55, 0.05) | point on the sling under the hips |

It is the **contact surface**, not the hip joint. If your figure's origin is at
the pelvis joint, raise it about 0.09 m (the demo does this). The figure faces -Z.

### Collision

One box per chair, on the default layer and mask, covering the full model:

| Chair | Box size (w, h, d) | Box centre |
|---|---|---|
| Starship | 0.618 x 1.250 x 0.665 | (0, 0.625, -0.002) |
| Rover | 0.628 x 1.375 x 0.610 | (0, 0.6875, 0.005) |

The box contains the SitAnchor. For click-to-seat, a ray hits `Body`; its parent
is the chair. A seated figure that has its own physics body should have collision
with `Body` disabled, or it will be pushed out.

### Folding armrests (Starship)

`ArmrestLeft` and `ArmrestRight` have their origin on the hinge. Set
`rotation_degrees.x = 0` for deployed (shipped state) or `85` for folded up.

## Triangle counts

| Chair | Triangles | Budget | Surfaces (draw calls before shadows) |
|---|---|---|---|
| Starship | **2,864** | 3,500 | 11 (body 5, each armrest 3) |
| Rover | **1,924** | 2,500 | 5 |
| Demo total (one of each) | **4,788** | | 16 |
| In game (1 Starship + 2 rover) | **6,712** | | 21 |

Counts exclude the demo floor and figures.

## Integration

Delete the old seat node and instance the new scene at the same transform. The
chairs carry their own collision and sit anchor. The old node's origin must be at
floor level and it must face -Z; otherwise adjust height or yaw.

## Choices made where the brief was ambiguous or in conflict

- **Rover height.** "Back height about 1.0 m" is applied to the back frame, whose
  top is at 1.00 m. A headrest at that height would sit at shoulder-blade level,
  so the rigid plate is on two posts above the frame and the **overall height is
  1.375 m**. To change it, edit the headrest block in `tools/build_chairs.gd`.
- **Five-point harness.** The fifth point is a short crotch strap, in addition to
  the two shoulder straps, two lap straps and buckle.
- **Harness state.** Shown latched and lying flat on the cushions.
- **Reference figure.** A single 1.8 m capsule cannot sit, so the figure is built
  from capsules and spheres at seated 1.8 m proportions. Its feet and knees
  extend past the chair footprint.
- **Footrest.** Fixed bar, 0.125 m high, on two struts from the floor flange.
- **Weave.** A 64 x 64 texture generated in code and embedded in the rover scene.
  All other materials are flat `StandardMaterial3D`.

## Regenerating (optional)

From the project root, adjusting the path to where the folder is:

```
godot --path . -s res://starship_rover_chairs/tools/build_chairs.gd
```

This overwrites both chair scenes. Do not use `--headless`; the files were baked
with a rendering driver active.

## Verification

Checked with Godot 4.8.stable on Linux, Compatibility renderer (software GPU):
scenes load, counts and bounds were read back from the saved scenes, and each
collision box encloses its mesh. **Not** checked in a headset, on the PICO
emulator, or with the Mobile or Forward+ renderer.
