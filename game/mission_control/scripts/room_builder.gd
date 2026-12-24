extends RefCounted
## Builds the static room. Geometry is merged into one mesh per material
## to keep draw calls low.

const ROLES_FRONT: Array[String] = ["BOOSTER", "PROPULSION", "GUIDANCE", "TRAJECTORY", "POWER"]
const ROLES_REAR: Array[String] = ["NETWORK", "SYSTEMS", "FLIGHT", "CAPCOM", "SURGEON"]
const DESK_X: Array[float] = [-4.6, -2.3, 0.0, 2.3, 4.6]

var clock_label: Label3D
var banner_label: Label3D

var _root: Node3D
var _tools: Dictionary = {}
var _materials: Dictionary = {}


func build(root: Node3D, textures: Array[Texture2D]) -> void:
	_root = root
	_make_materials(textures)
	_shell()
	_screen_wall()
	for i in 5:
		_console(Vector3(DESK_X[i], 0.0, -1.5), ROLES_FRONT[i], i)
		_console(Vector3(DESK_X[i], 0.3, 0.95), ROLES_REAR[i], i + 5)
	_commit()
	_lights()


func _flat(key: String, color: Color, unshaded := false) -> void:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.9
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_materials[key] = m


func _screen_material(key: String, tex: Texture2D) -> StandardMaterial3D:
	_flat(key, Color.WHITE, true)
	var m: StandardMaterial3D = _materials[key]
	m.albedo_texture = tex
	return m


func _make_materials(textures: Array[Texture2D]) -> void:
	_flat("floor", Color(0.07, 0.075, 0.09))
	_flat("wall", Color(0.10, 0.11, 0.13))
	_flat("ceiling", Color(0.05, 0.05, 0.06))
	_flat("desk", Color(0.20, 0.22, 0.25))
	_flat("trim", Color(0.11, 0.12, 0.14))
	_flat("black", Color(0.015, 0.015, 0.02))
	_flat("chair", Color(0.09, 0.09, 0.11))
	_flat("key", Color(0.30, 0.32, 0.35))
	_flat("red", Color(0.65, 0.03, 0.03))
	_materials["red"].emission_enabled = true
	_materials["red"].emission = Color(0.12, 0.0, 0.0)
	_flat("strip", Color(0.12, 0.42, 0.75), true)
	_flat("lamp", Color(1.0, 0.78, 0.45), true)
	_flat("led_g", Color(0.2, 0.9, 0.35), true)
	_flat("led_a", Color(1.0, 0.65, 0.1), true)
	_screen_material("main", textures[0])
	_screen_material("left", textures[1])
	_screen_material("right", textures[2])
	for i in 8:
		var m := _screen_material("mon%d" % i, textures[3 + i / 4])
		m.uv1_scale = Vector3(0.5, 0.5, 1.0)
		m.uv1_offset = Vector3((i % 2) * 0.5, ((i % 4) / 2) * 0.5, 0.0)


func _append(key: String, mesh: Mesh, xf: Transform3D) -> void:
	if not _tools.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_tools[key] = st
	_tools[key].append_from(mesh, 0, xf)


func _box(key: String, size: Vector3, pos: Vector3, base := Transform3D.IDENTITY) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_append(key, mesh, base * Transform3D(Basis.IDENTITY, pos))


func _cyl(key: String, radius: float, height: float, pos: Vector3) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 8
	mesh.rings = 0
	_append(key, mesh, Transform3D(Basis.IDENTITY, pos))


func _quad(key: String, size: Vector2, pos: Vector3) -> void:
	var mesh := QuadMesh.new()
	mesh.size = size
	_append(key, mesh, Transform3D(Basis.IDENTITY, pos))


func _commit() -> void:
	for key in _tools:
		var mi := MeshInstance3D.new()
		mi.name = "Geo_%s" % key
		mi.mesh = _tools[key].commit()
		mi.material_override = _materials[key]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.add_to_group("mc_geometry")
		_root.add_child(mi)
	_tools.clear()


func _label(node_name: String, text: String, pos: Vector3, pixel: float,
		color: Color, font_size := 64) -> Label3D:
	var l := Label3D.new()
	l.name = node_name
	l.text = text
	l.position = pos
	l.pixel_size = pixel
	l.font_size = font_size
	l.outline_size = 0
	l.modulate = color
	_root.add_child(l)
	return l


func _shell() -> void:
	_box("floor", Vector3(14.2, 0.1, 10.2), Vector3(0, -0.05, 0))
	_box("ceiling", Vector3(14.2, 0.1, 10.2), Vector3(0, 4.75, 0))
	_box("wall", Vector3(14.2, 4.7, 0.1), Vector3(0, 2.35, -5.05))
	_box("wall", Vector3(14.2, 4.7, 0.1), Vector3(0, 2.35, 5.05))
	for x in [-7.05, 7.05]:
		_box("wall", Vector3(0.1, 4.7, 10.0), Vector3(x, 2.35, 0))
	# tiers: z 0.2..2.6 at 0.3 m, z 2.6..5.0 at 0.6 m
	_box("floor", Vector3(14.0, 0.3, 2.4), Vector3(0, 0.15, 1.4))
	_box("floor", Vector3(14.0, 0.6, 2.4), Vector3(0, 0.3, 3.8))
	_box("strip", Vector3(14.0, 0.02, 0.02), Vector3(0, 0.28, 0.2))
	_box("strip", Vector3(14.0, 0.02, 0.02), Vector3(0, 0.58, 2.6))
	for x in [-6.98, 6.98]:
		_box("strip", Vector3(0.02, 0.04, 9.6), Vector3(x, 4.35, 0))
	# player's standing mark
	for dz in [-0.3, 0.3]:
		_box("strip", Vector3(0.62, 0.006, 0.02), Vector3(0, 0.603, 3.6 + dz))
	for dx in [-0.3, 0.3]:
		_box("strip", Vector3(0.02, 0.006, 0.58), Vector3(dx, 0.603, 3.6))


func _screen(key: String, size: Vector2, center: Vector2) -> void:
	_box("black", Vector3(size.x + 0.08, size.y + 0.08, 0.04), Vector3(center.x, center.y, -4.98))
	_quad(key, size, Vector3(center.x, center.y, -4.94))


func _screen_wall() -> void:
	_screen("main", Vector2(6.6, 3.7125), Vector2(0, 2.52))
	_screen("left", Vector2(2.5, 3.2), Vector2(-4.7, 2.45))
	_screen("right", Vector2(2.5, 3.2), Vector2(4.7, 2.45))
	_box("black", Vector3(6.68, 0.30, 0.04), Vector3(0, 0.45, -4.98))
	_box("strip", Vector3(6.68, 0.015, 0.02), Vector3(0, 0.29, -4.95))
	_box("black", Vector3(2.1, 0.29, 0.06), Vector3(0, 4.54, -4.97))
	banner_label = _label("EventBanner", "", Vector3(0, 0.45, -4.93),
		0.0022, Color(1.0, 0.75, 0.25), 96)
	clock_label = _label("MissionClock", "T+00:00:00", Vector3(0, 4.54, -4.92),
		0.0028, Color(1.0, 0.35, 0.25), 80)


func _console(at: Vector3, role: String, index: int) -> void:
	var y := at.y
	var x := at.x
	var z := at.z
	# desk
	_box("desk", Vector3(2.0, 0.05, 0.8), Vector3(x, y + 0.715, z))
	for side in [-0.97, 0.97]:
		_box("trim", Vector3(0.06, 0.69, 0.74), Vector3(x + side, y + 0.345, z))
	_box("trim", Vector3(1.88, 0.55, 0.04), Vector3(x, y + 0.41, z - 0.36))
	_box("strip", Vector3(1.8, 0.012, 0.012), Vector3(x, y + 0.68, z - 0.39))
	# three monitors, facing the operator (+Z); top edge is 1.06 m above the tier
	for i in 3:
		var mx := x + (i - 1) * 0.5
		_box("black", Vector3(0.48, 0.30, 0.04), Vector3(mx, y + 0.91, z - 0.17))
		_box("black", Vector3(0.08, 0.04, 0.08), Vector3(mx, y + 0.75, z - 0.19))
		_quad("mon%d" % ((index * 3 + i) % 8), Vector2(0.45, 0.27), Vector3(mx, y + 0.91, z - 0.146))
	# keyboard
	_box("black", Vector3(0.46, 0.022, 0.17), Vector3(x, y + 0.751, z + 0.16))
	for r in 3:
		_box("key", Vector3(0.42, 0.006, 0.035), Vector3(x, y + 0.764, z + 0.11 + r * 0.047))
	# lamp
	_cyl("black", 0.06, 0.02, Vector3(x - 0.84, y + 0.75, z - 0.08))
	_cyl("black", 0.009, 0.22, Vector3(x - 0.84, y + 0.87, z - 0.08))
	_box("black", Vector3(0.14, 0.035, 0.09), Vector3(x - 0.83, y + 0.99, z - 0.05))
	_box("lamp", Vector3(0.11, 0.006, 0.065), Vector3(x - 0.83, y + 0.97, z - 0.05))
	# indicator cluster
	_box("black", Vector3(0.18, 0.03, 0.10), Vector3(x + 0.62, y + 0.755, z + 0.16))
	for i in 4:
		var led := "led_a" if (i + index) % 4 == 0 else "led_g"
		_box(led, Vector3(0.022, 0.008, 0.022), Vector3(x + 0.56 + i * 0.04, y + 0.774, z + 0.16))
	if role == "FLIGHT":
		_phone(Vector3(x + 0.84, y + 0.74, z + 0.08))
	_chair(Vector3(x, y, z + 0.65), role, 0.0 if role == "FLIGHT" else sin(index * 2.3) * 0.16)


func _phone(p: Vector3) -> void:
	_box("red", Vector3(0.17, 0.06, 0.21), p + Vector3(0, 0.03, 0))
	for dz in [-0.075, 0.075]:
		_box("red", Vector3(0.06, 0.04, 0.05), p + Vector3(-0.035, 0.08, dz))
	_box("red", Vector3(0.05, 0.03, 0.22), p + Vector3(-0.035, 0.11, 0))
	_box("key", Vector3(0.07, 0.008, 0.09), p + Vector3(0.035, 0.064, 0))


func _chair(at: Vector3, role: String, yaw: float) -> void:
	var t := Transform3D(Basis(Vector3.UP, yaw), at)
	_box("chair", Vector3(0.50, 0.08, 0.46), Vector3(0, 0.46, 0), t)
	_box("chair", Vector3(0.48, 0.52, 0.07), Vector3(0, 0.74, 0.25), t)
	_box("black", Vector3(0.06, 0.36, 0.06), Vector3(0, 0.24, 0), t)
	_box("black", Vector3(0.56, 0.04, 0.06), Vector3(0, 0.05, 0), t)
	_box("black", Vector3(0.06, 0.04, 0.56), Vector3(0, 0.05, 0), t)
	for side in [-0.27, 0.27]:
		_box("black", Vector3(0.05, 0.03, 0.30), Vector3(side, 0.66, 0.04), t)
		_box("black", Vector3(0.03, 0.18, 0.03), Vector3(side, 0.56, 0.12), t)
	# role placard on the chair back, where the player can read it
	_box("black", Vector3(0.42, 0.10, 0.012), Vector3(0, 0.88, 0.291), t)
	var l := _label("Placard_%s" % role, role, Vector3.ZERO, 0.001, Color(0.85, 0.9, 1.0))
	l.transform = t * Transform3D(Basis.IDENTITY, Vector3(0, 0.88, 0.301))


func _omni(node_name: String, pos: Vector3, color: Color, energy: float, reach: float) -> void:
	var light := OmniLight3D.new()
	light.name = node_name
	light.position = pos
	light.light_color = color
	light.light_energy = energy
	light.omni_range = reach
	light.shadow_enabled = false
	_root.add_child(light)


func _lights() -> void:
	# Six lights: merged meshes must stay within the per-object light limit.
	var cool := Color(0.45, 0.65, 1.0)
	_omni("SpillMain", Vector3(0, 2.6, -3.6), cool, 1.3, 7.5)
	_omni("SpillLeft", Vector3(-4.6, 2.4, -3.9), cool, 0.6, 5.0)
	_omni("SpillRight", Vector3(4.6, 2.4, -3.9), cool, 0.6, 5.0)
	_omni("CeilingFill", Vector3(0, 4.2, 0.6), Color(0.55, 0.6, 0.75), 0.35, 8.0)
	_omni("RearFill", Vector3(0, 3.6, 3.8), Color(0.5, 0.55, 0.7), 0.25, 6.0)
	_omni("FlightLamp", Vector3(-0.8, 1.25, 0.95), Color(1.0, 0.72, 0.42), 0.35, 1.6)
