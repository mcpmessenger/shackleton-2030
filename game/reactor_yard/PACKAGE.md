# ReactorYard: lunar fission reactor yard (Shackleton 2030)

Godot 4.8, GDScript. All geometry is generated in code. No models, image textures, fonts or physics bodies.

## Files
- `reactor_yard.tscn`: instance this. Its script path is relative, so the folder can go anywhere in the project.
- `reactor_yard.gd`: `class_name ReactorYard`, extends `Node3D`.

## Interface
```gdscript
func set_power_output_kw(value: float) -> void
func set_night_mode(on: bool) -> void
func is_online() -> bool
```
- `set_power_output_kw`: updates the junction box readout (`40.0 KW`) and status light. Above 0 is green; 0, negative, NaN or infinite is amber and reads `0.0 KW`. The readout caps at `999.9 KW`.
- `set_night_mode`: turns the two work lights (`SpotLight3D`) and two low base glows (`OmniLight3D`) on or off, with their lenses. All four are shadowless.
- `is_online`: true when the last power value was above 0.
- Defaults: 0 kW (offline, amber), night mode off. Methods are safe to call before the node enters the tree.

## Footprint and orientation
- Metres, origin at yard centre, ground at y = 0. **No ground mesh is included.**
- Bounds: x -9.97 to 9.97, y 0 to 6.70, z -9.97 to 10.00 (about 20 x 20 m).
- Front is +Z: the placard faces outward and the readout faces +Z, from inside the fence.
- The fence is closed (no gate). Nothing has collision.

## Node tree and triangle counts
Children are built at runtime, so the saved `.tscn` holds only the root.

| Node | Type | Triangles |
|---|---|---|
| `ReactorYard` | Node3D | |
| `  MainReactor` | Node3D | |
| `    BasePlatform` | MeshInstance3D | 90 |
| `    BaseLights` | Node3D | |
| `      Lenses` | MeshInstance3D | 4 |
| `      GlowFront`, `GlowBack` | OmniLight3D | 0 |
| `    CoreHousing` | MeshInstance3D | 176 |
| `    ConverterStack` | MeshInstance3D | 454 |
| `    RadiatorTowerWest` | MeshInstance3D | 200 |
| `    RadiatorTowerEast` | MeshInstance3D | 200 |
| `  SecondaryRadiator` | MeshInstance3D | 148 |
| `  CableRuns` (3 cables and stands) | MeshInstance3D | 738 |
| `  JunctionBox` | Node3D | |
| `    Cabinet` | MeshInstance3D | 42 |
| `    Readout` | MeshInstance3D | up to 56 (varies with the number) |
| `    StatusLight` | MeshInstance3D | 22 |
| `  Fence` | MeshInstance3D | 376 |
| `  Placard` | Node3D | |
| `    PlacardMesh` (board and lettering) | MeshInstance3D | 176 |
| `  WorkLightWest` | Node3D | |
| `    Pole` | MeshInstance3D | 52 |
| `    Lamp` | MeshInstance3D | 2 |
| `    Spot` | SpotLight3D | 0 |
| `  WorkLightEast` | Node3D | |
| `    Pole` | MeshInstance3D | 52 |
| `    Lamp` | MeshInstance3D | 2 |
| `    Spot` | SpotLight3D | 0 |
| **Total, worst-case readout** | | **2,790 of 3,000** |

Counts were read from the generated mesh arrays. The worst case was found by trying every readout value from 0.0 to 999.9.

## Art notes
- Night lighting follows the NASA night render: cool white, with a glow round the base. Gold foil on the core and small unit comes from the same render. It is an addition to the brief's palette; set `GOLD` to `WHITE` to remove it.
- Radiators and small unit follow NASA's concept image (hinge tabs on the seams, open frames, box-and-flap unit), arranged to the brief's two-tower layout.
- The converter stack follows the Kilopower concept (canisters round a column, long heat pipes), without its umbrella radiator.
- The concept image shows **white/light grey** panels and a **white** cable. This package follows the brief: near-black panels, orange cables. To match the image, change `RADIATOR` (and `SEAM` for contrast) and `CABLE` at the top of the script.
