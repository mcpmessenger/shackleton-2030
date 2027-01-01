# MNH-1 Hopper Drone (`hopper_drone/`)

**MNH-1 · MICRO-NOVA CLASS · AFTER IM'S GRACE.** A flyable lunar hopper for *Shackleton 2030*.
Godot 4.8, GDScript only, no addons, no external assets, no audio.

## 1. The real vehicle

Modelled after **Intuitive Machines' Micro-Nova Hopper "Grace"**, a NASA Space Technology Mission
Directorate Tipping Point vehicle flown on the IM-2 *Athena* lander (Feb–Mar 2025). It is an
autonomous propulsive drone, named for Grace Hopper, meant to survey terrain including permanently
shadowed craters. Athena tipped on landing and Grace never deployed. A hopper that did move on the
Moon: JAXA's LEV-1 (SLIM, Jan 2024), which JAXA's conference abstract reports hopped 7 times.

- https://www.intuitivemachines.com/micro-nova
- https://www.nasa.gov/news-release/liftoff-nasa-tech-science-en-route-to-moon-with-intuitive-machines/
- https://iafastro.directory/iac/archive/browse/IAC-24/A3/IP/84476/

The brief gives planned hops of "up to ~2.5 km, up to 5 per mission". Those figures were not
verified, and Spaceflight Now (25 Feb 2025) gives a range of up to 25 km. Don't quote either in-game
without checking.

**Fidelity note:** the two reference images named in the brief were not supplied to the builder.
The model follows the written description only; it is not a checked likeness of the flight hardware.

## 2. Interface contract

`class_name HopperDrone extends Node3D`, scene `res://hopper_drone/hopper_drone.tscn`.

| Method | Notes |
|---|---|
| `deploy(at: Vector3)` | Legs down, engine off, tank full, crash cleared. |
| `stow()` | Hidden, inactive, state reset. |
| `set_ice_sampler(c: Callable)` | `c(world_pos) -> float 0..1`; unset = 0. |
| `set_terrain_sampler(c: Callable)` | `c(world_pos) -> float` ground y; unset = flat y=0. |
| `set_refill_points(points: Array[Vector3])` | Refill when landed within 6 m (horizontal). |
| `set_input(move: Vector2, vertical: float, yaw_rate: float)` | Call every physics frame. |
| `ignite()` / `cut_engine()` | |
| `get_propellant() -> float` | 0..100 |
| `is_airborne() -> bool` / `is_crashed() -> bool` | |
| `get_camera_anchor() -> Node3D` | About 1.2 m above/behind CG, pitched down 24°. |

Signals: `prospect_ping(world_pos: Vector3, ice: float)`, `landed(hardness: float)`, `took_off()`,
`propellant_low()`, `flameout()`.

Extras the game may ignore: `is_engine_on()`, `get_velocity()`, `get_altitude()`, and exported tuning
(tilt rate, rise/sink speed, horizontal speed limit, yaw speed).

### Choices made where the brief was silent (check these)

- **Start state:** the scene is stowed (invisible) until `deploy()`.
- **Origin:** the node origin is the CG, 0.44 m above the footpads. `deploy(at)` ignores `at.y` and
  puts the pads on the terrain. Heading (rotation.y) is kept.
- **`move`:** drone-local, `x` = right, `y` = **back** (forward is `(0,-1)`, as `Input.get_vector` returns).
- **`yaw_rate`:** normalised -1..1; positive turns left; 60°/s; airborne only.
- **`vertical`:** commands climb rate (+4 / -3.2 m/s); 0 holds height. Horizontal speed is never damped,
  so releasing the stick coasts. Climb momentum also carries: releasing at 4 m/s rises several more metres.
- **Takeoff:** needs `ignite()` and then `vertical > 0.05`. The engine stays on after a gentle landing.
- **Burn:** 2.0 units/s at hover throttle, linear in throttle (about 50 s of hover, 5.4/s at full).
- **RCS:** works while airborne with propellant, engine on or off; uses no propellant.
- **Horizontal speed limit:** 12 m/s.
- **Hardness:** 0 up to 2.5 m/s, rising to 1 at 5 m/s; above 5 m/s is a crash. A flameout landing is at least 0.25.
- **Low warning:** fires once per tank; re-arms after a refill above 26.
- **Collision:** terrain height only. No collision with rocks, walls or structures.
- **Legs:** footpad span is about 0.91 m; top deck about 0.72 m above the pads, antennas higher.

## 3. Integration steps

1. Copy the folder to `res://hopper_drone/` (paths assume this location). Open the editor once so it imports.
2. Add the drone to the world and wire it up:

```gdscript
var hopper: HopperDrone = preload("res://hopper_drone/hopper_drone.tscn").instantiate()
add_child(hopper)
hopper.set_terrain_sampler(func(p: Vector3) -> float: return terrain.height_at(p))  # your API
hopper.set_ice_sampler(func(p: Vector3) -> float: return ice_map.sample(p))         # your API
hopper.set_refill_points(refill_positions)  # Array[Vector3]
```

3. **Deploy action:** `hopper.deploy(player.global_position - player.global_basis.z * 2.0)`; `hopper.stow()` to recover.
4. **Input**, every physics frame while piloting:
   `hopper.set_input(Input.get_vector("left", "right", "forward", "back"), Input.get_axis("sink", "rise"), Input.get_axis("yaw_right", "yaw_left"))`
5. **Camera swap:** copy `hopper.get_camera_anchor().global_transform` to the game camera each frame, or
   reparent the camera to the anchor. **In VR**, move the XR origin rather than the camera, keep only
   position and yaw, and comfort-test it: a close chase view can cause motion sickness.
6. **HUD propellant bar:** `bar.value = hopper.get_propellant()`; flash on `propellant_low`, alert on `flameout`.
7. **Ping readout:** `hopper.prospect_ping.connect(func(pos, ice): label.text = "ICE %d%%" % roundi(ice * 100))`
8. **Audio:** drive from `took_off`, `landed`, `flameout`, `prospect_ping`, and `is_engine_on()`.

## Test scene

Open `test/test_flight.tscn` and press F6. SPACE ignite/cut, R/F rise/sink, WASD move, Q/E yaw,
Backspace reset. The centre pad refills; the blue discs are ice.

## 4. Self-test report

Built and run with Godot 4.8.stable (Linux). Model made in Blender 5.3 (`bpy`).

**Files:** `drone.glb`, `hopper_drone.gd`, `hopper_drone.tscn`, `test/test_flight.tscn`,
`test/test_pilot.gd`, `test/selftest.gd`, `README.md`.

**Model:** 3,747 triangles (limit 15,000), no textures. Nodes `Body`, `LegFL`, `LegFR`, `LegRL`, `LegRR`.
"MNH-1" is modelled lettering on a plate.

**Automated run** (28 of 28 passed), from a project holding only this folder:

```
godot --headless --path <project> --import
godot --headless --fixed-fps 60 --path <project> -s res://hopper_drone/test/selftest.gd
```

```
PASS  deploy: landed, intact, full
PASS  ping every 1.5 s while landed (2 in 3.1 s)
PASS  takeoff, took_off fired once
PASS  tilt limit 28.0 deg
PASS  forward input flies toward -Z (-3.3 m/s)
PASS  released stick coasts (-3.6 m/s)
PASS  yaw
PASS  stow hides and resets
PASS  soft ceiling, peak 59.8 m
PASS  soft landing
PASS  legs compress 0.06 m
PASS  hard landing, hardness 0.33
PASS  crash
PASS  crashed craft tips 25.0 deg
PASS  controls locked after crash
PASS  stow + deploy clears crash
PASS  hover burn 2.00 /s
PASS  propellant_low once
PASS  flameout on empty tank
PASS  flameout ends in hard landing ([1.0])
PASS  cannot ignite at 0
PASS  no refill at 7 m
PASS  refill 20 /s within 6 m (+10.0 in 0.5 s)
PASS  terrain sampler: deploy sits on ground
PASS  never below terrain on a rising slope (min 0.000)
PASS  test scene: SPACE + R takes off
PASS  test scene: W flies forward
PASS  test scene: readout
RESULT: OK (0 failed)
```

**Not tested:** a person flying it by hand (feel and tuning), the editor's F6 button itself (the scene
was run from the command line with simulated key presses), the Forward+ and Mobile renderers
(screenshots used Compatibility), VR, the PICO emulator, and integration with the game.
