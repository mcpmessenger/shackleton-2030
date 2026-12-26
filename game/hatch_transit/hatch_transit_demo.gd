extends Node3D
## Grey-box rooms, input setup and a small HUD for judging the passage.

const WALL := 0.16

var _mat: StandardMaterial3D
var _prompt: Label
var _log: Label
var _lines: PackedStringArray = []


func _enter_tree() -> void:
	var keys := {"move_forward": KEY_W, "move_back": KEY_S, "move_left": KEY_A,
			"move_right": KEY_D, "interact": KEY_E}
	for action in keys:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
			var ev := InputEventKey.new()
			ev.physical_keycode = keys[action]
			InputMap.action_add_event(action, ev)


func _ready() -> void:
	_mat = StandardMaterial3D.new()
	_mat.albedo_color = Color(0.3, 0.31, 0.33)
	_mat.roughness = 0.9
	_build_rooms()
	_build_hud()
	for t in [$WallHatch/Transit, $FloorHatch/Transit]:
		t.cue.connect(func(n: String) -> void: _note("cue: " + n))
		t.transit_started.connect(func(a: String, b: String) -> void:
			_note("started %s > %s" % [a, b]))
		t.transit_completed.connect(func(b: String) -> void: _note("completed: " + b))


func _build_rooms() -> void:
	# Upper deck: room A (+Z) and room B (-Z), floor top at y = 0.
	# The floor is pieced around the floor hatch (x -0.8..1.3, z -3.45..-2.15).
	_slab(Vector3(-2.2, -0.2, -2.15), Vector3(2.7, 0, -0.12))
	_slab(Vector3(-2.2, -0.2, 0.12), Vector3(2.7, 0, 4.0))
	_slab(Vector3(-2.2, -0.2, -0.12), Vector3(-0.68, 0, 0.12))
	_slab(Vector3(1.58, -0.2, -0.12), Vector3(2.7, 0, 0.12))
	_slab(Vector3(-0.68, -0.2, -0.12), Vector3(1.58, -0.02, 0.12))
	_slab(Vector3(-2.2, -0.2, -4.6), Vector3(2.7, 0, -3.45))
	_slab(Vector3(-2.2, -0.2, -3.45), Vector3(-0.8, 0, -2.15))
	_slab(Vector3(1.3, -0.2, -3.45), Vector3(2.7, 0, -2.15))
	# Bulkhead around the wall hatch.
	_slab(Vector3(-2.2, 0, -WALL / 2), Vector3(-0.68, 2.4, WALL / 2))
	_slab(Vector3(1.58, 0, -WALL / 2), Vector3(2.7, 2.4, WALL / 2))
	_slab(Vector3(-0.68, 1.78, -WALL / 2), Vector3(1.58, 2.4, WALL / 2))
	# Upper shell.
	_slab(Vector3(-2.36, 0, -4.6), Vector3(-2.2, 2.4, 4.0))
	_slab(Vector3(2.7, 0, -4.6), Vector3(2.86, 2.4, 4.0))
	_slab(Vector3(-2.2, 0, 4.0), Vector3(2.7, 2.4, 4.16))
	_slab(Vector3(-2.2, 0, -4.76), Vector3(2.7, 2.4, -4.6))
	_slab(Vector3(-2.36, 2.4, -4.76), Vector3(2.86, 2.56, 4.16))
	# Lower room (airlock), floor top at y = -2.6.
	_slab(Vector3(-2.2, -2.76, -4.6), Vector3(2.7, -2.6, -1.0))
	_slab(Vector3(-2.36, -2.6, -4.6), Vector3(-2.2, -0.2, -1.0))
	_slab(Vector3(2.7, -2.6, -4.6), Vector3(2.86, -0.2, -1.0))
	_slab(Vector3(-2.2, -2.6, -1.0), Vector3(2.7, -0.2, -0.84))
	_slab(Vector3(-2.2, -2.6, -4.76), Vector3(2.7, -0.2, -4.6))
	for p in [Vector3(-1.2, 2.1, 2.2), Vector3(-1.2, 2.1, -1.6), Vector3(-1.2, -0.6, -3.0)]:
		var l := OmniLight3D.new()
		l.position = p
		l.omni_range = 5.0
		l.light_energy = 0.7
		add_child(l)


func _slab(lo: Vector3, hi: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = (lo + hi) * 0.5
	var mesh := BoxMesh.new()
	mesh.size = hi - lo
	mesh.material = _mat
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	body.add_child(mi)
	var box := BoxShape3D.new()
	box.size = mesh.size
	var cs := CollisionShape3D.new()
	cs.shape = box
	body.add_child(cs)
	add_child(body)


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var help := Label.new()
	help.text = "Click to look. WASD move (cancels a glide). E interact. Esc frees the mouse."
	help.position = Vector2(16, 12)
	layer.add_child(help)
	_log = Label.new()
	_log.position = Vector2(16, 44)
	layer.add_child(_log)
	_prompt = Label.new()
	_prompt.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_prompt.position.y -= 80
	layer.add_child(_prompt)


func _note(line: String) -> void:
	_lines.append("%6.2f  %s" % [Time.get_ticks_msec() / 1000.0, line])
	if _lines.size() > 8:
		_lines.remove_at(0)
	_log.text = "\n".join(_lines)


func _process(_delta: float) -> void:
	var can := false
	for path in ["WallHatch/Transit", "FloorHatch/Transit"]:
		var t := get_node_or_null(path)
		can = can or (t != null and t.can_activate())
	_prompt.text = "[E]  Pass through hatch" if can else ""
