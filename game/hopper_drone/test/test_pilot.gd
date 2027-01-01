extends Node3D
## Keyboard pilot and fake moon for the HopperDrone test scene.

# x, z, radius, ice
const ICE_FIELD := [[14.0, -10.0, 5.0, 0.85], [-18.0, -22.0, 7.0, 0.60], [4.0, -38.0, 4.0, 0.95],
	[30.0, 8.0, 6.0, 0.35], [-26.0, 16.0, 8.0, 0.20]]
const PAD := Vector3(0.0, 0.0, 0.0)

@onready var drone: HopperDrone = $Drone
@onready var camera: Camera3D = $Camera
@onready var readout: Label = $HUD/Readout

var _last_ice := -1.0
var _event := ""


func _ready() -> void:
	for d in ICE_FIELD:
		_disc(Vector3(d[0], 0.005, d[1]), d[2], Color(0.27, 0.27, 0.27).lerp(Color(0.25, 0.6, 0.85), d[3]))
	_disc(Vector3(PAD.x, 0.008, PAD.z), 1.4, Color(0.62, 0.45, 0.12))
	_disc(Vector3(PAD.x, 0.011, PAD.z), 1.2, Color(0.2, 0.2, 0.2))
	_scatter_pebbles()
	drone.set_ice_sampler(sample_ice)
	var points: Array[Vector3] = [PAD]
	drone.set_refill_points(points)
	drone.prospect_ping.connect(func(_p: Vector3, ice: float) -> void: _last_ice = ice)
	drone.landed.connect(func(h: float) -> void:
		_event = "CRASHED - Backspace to reset" if drone.is_crashed() else ("hard landing %.2f" % h if h > 0.0 else "soft landing"))
	drone.took_off.connect(func() -> void: _event = "took off")
	drone.propellant_low.connect(func() -> void: _event = "PROPELLANT LOW")
	drone.flameout.connect(func() -> void: _event = "FLAMEOUT")
	drone.deploy(PAD)


func sample_ice(at: Vector3) -> float:
	var ice := 0.02
	for d in ICE_FIELD:
		if Vector2(at.x - d[0], at.z - d[1]).length() <= d[2]:
			ice = maxf(ice, d[3])
	return ice


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return
	if key.physical_keycode == KEY_SPACE:
		if drone.is_engine_on():
			drone.cut_engine()
		else:
			drone.ignite()
	elif key.physical_keycode == KEY_BACKSPACE:
		drone.stow()
		drone.deploy(PAD)
		_event = "reset"


func _axis(negative: Key, positive: Key) -> float:
	return float(Input.is_physical_key_pressed(positive)) - float(Input.is_physical_key_pressed(negative))


func _physics_process(_delta: float) -> void:
	drone.set_input(Vector2(_axis(KEY_A, KEY_D), _axis(KEY_W, KEY_S)), _axis(KEY_F, KEY_R), _axis(KEY_E, KEY_Q))


func _process(_delta: float) -> void:
	camera.global_transform = drone.get_camera_anchor().get_global_transform_interpolated()
	var v := drone.get_velocity()
	readout.text = "\n".join([
		"MNH-1   MICRO-NOVA CLASS · AFTER IM'S GRACE",
		"PROPELLANT %5.1f %%" % drone.get_propellant(),
		"ALTITUDE   %5.1f m" % maxf(drone.get_altitude(), 0.0),
		"V-SPEED    %5.1f m/s    H-SPEED %4.1f m/s" % [v.y, Vector2(v.x, v.z).length()],
		"ICE (last ping)  %s" % ("--" if _last_ice < 0.0 else "%d %%" % roundi(_last_ice * 100.0)),
		"ENGINE %s    %s" % ["ON" if drone.is_engine_on() else "off", _event],
		"",
		"SPACE ignite/cut · R/F rise/sink · WASD move · Q/E yaw · Backspace reset",
	])


func _disc(at: Vector3, radius: float, color: Color) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = 0.004
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.9
	mesh.material = mat
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = at
	add_child(node)


func _scatter_pebbles() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2030
	var rock := SphereMesh.new()
	rock.radius = 0.12
	rock.height = 0.18
	rock.radial_segments = 6
	rock.rings = 3
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.2, 0.195, 0.19)
	mat.roughness = 1.0
	rock.material = mat
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = rock
	multi.instance_count = 1500
	for i in multi.instance_count:
		var r := 2.0 + 90.0 * pow(rng.randf(), 1.4)
		var a := rng.randf() * TAU
		var s := rng.randf_range(0.2, 1.0)
		multi.set_instance_transform(i, Transform3D(Basis(Vector3.UP, a).scaled(Vector3.ONE * s), Vector3(cos(a) * r, 0.0, sin(a) * r)))
	var node := MultiMeshInstance3D.new()
	node.multimesh = multi
	add_child(node)
