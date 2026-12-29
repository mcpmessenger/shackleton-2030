# viper_rover — NASA VIPER for Shackleton 2030

Copy this folder to the project root (`res://viper_rover/`), then instance `viper_rover.tscn`.
Built and checked with Godot 4.8.stable. All geometry is generated in code; no models or textures.

- Origin: ground centre. Forward: -Z. Units: metres.
- Envelope (measured): 1.70 wide x 2.50 tall x 1.71 long, lowest point y = 0.
- Visual only: no physics bodies, collision, input or autonomous behaviour.

## Methods (class_name ViperRover, extends Node3D)

| Signature | Behaviour |
|---|---|
| `set_headlights(on: bool) -> void` | Toggles both SpotLight3D and the lens glow. Default: on. |
| `set_drill_active(on: bool) -> void` | true: lowers over 1 s (tip y 0.30 to 0.0) and spins at 12 rad/s. false: stops spinning, raises over 1 s. |
| `set_mast_pan(degrees: float) -> void` | Absolute yaw of the mast head; positive turns left (toward -X). Not clamped. Cameras and lights move with it. |
| `set_wheel_spin(speed: float) -> void` | **speed is ground speed in m/s**; positive rolls forward (-Z), 0 stops. Does not move the rover. |

Methods may be called before the node enters the tree.

## Node tree (generated at runtime; the .tscn holds only the root)

    ViperRover (Node3D)
      Rig (Node3D)
        Chassis, SolarPanels, TopEquipment, DrillHousing (MeshInstance3D)
        DrillString (Node3D)            moves and spins
          DrillMesh
        MastPost
        MastHead (Node3D)               pans: antennas, cameras and lights together
          MastHeadMesh, HeadlightLenses
          HeadlightL, HeadlightR (SpotLight3D)
        Knuckle_FL / FR / RL / RR (Node3D)
          KnuckleMesh
          Wheel_FL / FR / RL / RR (Node3D)   rolls
            WheelMesh

## Triangles (counted from the mesh arrays)

| Part | Triangles |
|---|---|
| Chassis (incl. silver insulation) | 300 |
| SolarPanels | 236 |
| TopEquipment (radiators, dome, checker target, tray) | 224 |
| DrillHousing | 48 |
| DrillMesh | 368 |
| MastPost | 112 |
| MastHeadMesh (antennas, cameras, lamp bodies) | 678 |
| HeadlightLenses | 24 |
| KnuckleMesh x4 | 72 each = 288 |
| WheelMesh x4 | 356 each = 1,424 |
| **Total** | **3,702 / 4,000** |

## Rendering notes

- 8 flat-shaded materials; 42 mesh surfaces (roughly 42 draw calls before shadow passes and lights).
- Headlights: range 16 m, half-angle 36 deg, energy 5, pitched 20 deg down and toed out 7 deg, **shadows off** for headset performance.

## Layout

Modelled on NASA's VIPER render and real proportions: vertical solar arrays on the left, right and rear,
silver insulation on the front, tall mast. This replaces the first version's 1.4 m flat-deck layout,
so check clearances, camera framing and any collision shapes made for that size.

Instrument shapes follow one official render, seen from the front. Surfaces it does not show are estimates.
The separate deck dish from the brief is gone: the high-gain antenna is the faceted housing on the mast.
On the real rover the antennas and cameras have separate gimbals; here `set_mast_pan` turns them together.
