extends Node3D
## Astronaut on a grey ground disc, walking a loop past a red structure.
## Screenshots: godot --path <project> res://<package>/demo/demo.tscn -- shots

const RADIUS := 2.6
const SPEED := 1.2

var figure: Node3D
var camera: Camera3D
var _angle := 0.0
var _walking := true


func _ready() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.02, 0.02, 0.05)
	sky_mat.sky_horizon_color = Color(0.16, 0.18, 0.24)
	sky_mat.ground_horizon_color = Color(0.16, 0.18, 0.24)
	sky_mat.ground_bottom_color = Color(0.08, 0.08, 0.08)
	sky.sky_material = sky_mat
	env.environment.background_mode = Environment.BG_SKY
	env.environment.sky = sky
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.5, 0.52, 0.58)
	env.environment.ambient_light_energy = 0.5
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 140, 0)
	sun.shadow_enabled = true
	add_child(sun)
	var ground := CylinderMesh.new()
	ground.top_radius = 7.0
	ground.bottom_radius = 7.0
	ground.height = 0.1
	_prop(ground, Color(0.42, 0.42, 0.43), Vector3(0, -0.05, 0))
	# Red structure ahead (-Z of the start), green one behind.
	_box(Vector3(2.2, 2.8, 0.4), Color(1.0, 0.0, 0.0), Vector3(0, 1.4, -4.6))
	_box(Vector3(2.2, 2.8, 0.4), Color(0.0, 0.85, 0.1), Vector3(0, 1.4, 4.6))
	figure = preload("../astronaut.tscn").instantiate()
	add_child(figure)
	camera = Camera3D.new()
	add_child(camera)
	camera.look_at_from_position(Vector3(5.5, 2.6, 4.0), Vector3(0, 0.8, 0))
	if OS.get_cmdline_user_args().has("shots"):
		_walking = false
		_shots.call_deferred()


func _box(size: Vector3, colour: Color, at: Vector3) -> void:
	var m := BoxMesh.new()
	m.size = size
	_prop(m, colour, at)


func _prop(mesh: Mesh, colour: Color, at: Vector3) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = at
	var mat := StandardMaterial3D.new()
	mat.albedo_color = colour
	mat.roughness = 0.9
	mi.material_override = mat
	add_child(mi)


func _process(delta: float) -> void:
	if not _walking:
		return
	_angle += SPEED / RADIUS * delta
	figure.position = Vector3(cos(_angle) * RADIUS, 0, -sin(_angle) * RADIUS)
	figure.rotation.y = _angle     # -Z follows the tangent of the loop
	figure.set_locomotion(SPEED)


func _wait(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw


func _save(name: String) -> void:
	var dir := OS.get_environment("SHOT_DIR")
	get_viewport().get_texture().get_image().save_png((dir if dir else "user:/") + "/" + name + ".png")


func _shots() -> void:
	get_window().size = Vector2i(900, 900)
	# 1: walk in a straight line, stop the clock mid-stride, view from the side.
	figure.position = Vector3(0, 0, 1.5)
	var dt := 1.0 / 60.0
	figure.set_process(false)
	figure.set_locomotion(SPEED)
	for i in 111:
		figure.position.z -= SPEED * dt
		figure._process(dt)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 2.3
	camera.look_at_from_position(figure.position + Vector3(5, 0.95, 0), figure.position + Vector3(0, 0.95, 0))
	await _wait(12)
	_save("1_stride_side")
	# 2 and 3: visor close-up facing red, then turned round.
	figure.set_pose("stand")
	figure.set_process(true)
	figure.position = Vector3.ZERO
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	camera.fov = 30.0
	for shot in [["2_visor_red", 0.0], ["3_visor_turned", PI]]:
		figure.rotation.y = shot[1]
		var ahead := -figure.global_transform.basis.z
		var side := figure.global_transform.basis.x
		var head := Vector3(0, 1.67, 0)
		camera.look_at_from_position(head + ahead * 1.05 + side * 0.22, head)
		await _wait(60)
		_save(shot[0])
	get_tree().quit()
