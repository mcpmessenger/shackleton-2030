extends SceneTree
## Bakes hatch_wall.tscn and hatch_floor.tscn.
## Run: godot --headless --path <project> -s res://hatch_transit/tools/build_hatch.gd

const BUDGET := 4000
const OUT := "res://hatch_transit/"

var _mats := {}


func _init() -> void:
	_make_materials()
	for wall in [true, false]:
		var root := _build(wall)
		var tris := _count(root)
		var path: String = OUT + ("hatch_wall.tscn" if wall else "hatch_floor.tscn")
		var scene := PackedScene.new()
		var err := scene.pack(root)
		if err == OK:
			err = ResourceSaver.save(scene, path)
		print("%s: %d triangles (budget %d) save=%s" % [path, tris, BUDGET, error_string(err)])
		root.free()
		if tris > BUDGET or err != OK:
			quit(1)
			return
	quit(0)


func _make_materials() -> void:
	_mats["frame"] = _metal(Color(0.36, 0.39, 0.43), 0.7, 0.5)
	_mats["door"] = _metal(Color(0.52, 0.54, 0.56), 0.6, 0.45)
	_mats["trim"] = _metal(Color(0.16, 0.17, 0.19), 0.5, 0.65)
	_mats["grip"] = _metal(Color(0.85, 0.55, 0.08), 0.2, 0.55)
	for key in ["strip", "lamp"]:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(1.0, 0.52, 0.06)
		m.emission_enabled = true
		m.emission = m.albedo_color
		_mats[key] = m


func _metal(color: Color, metallic: float, rough: float) -> StandardMaterial3D:
	var noise := FastNoiseLite.new()
	noise.frequency = 0.03
	noise.seed = 7
	var tex := NoiseTexture2D.new()
	tex.noise = noise
	tex.width = 256
	tex.height = 256
	tex.seamless = true
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.75, 0.75, 0.75))
	ramp.set_color(1, Color.WHITE)
	tex.color_ramp = ramp
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = rough
	m.roughness_texture = tex
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(1.5, 1.5, 1.5)
	return m


# ---------------------------------------------------------------- geometry

## Parts: {material: [[center, size, chamfer], ...]}
func _add(parts: Dictionary, mat: String, lo: Vector3, hi: Vector3, chamfer := 0.008) -> void:
	if not parts.has(mat):
		parts[mat] = []
	parts[mat].append([(lo + hi) * 0.5, hi - lo, chamfer])


func _mesh(parts: Dictionary) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for mat in parts:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for p in parts[mat]:
			_box(st, p[0], p[1], p[2])
		st.commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, _mats[mat])
	return mesh


## Flat-shaded box; chamfer > 0 gives 44 triangles, 0 gives 12.
func _box(st: SurfaceTool, c: Vector3, size: Vector3, ch: float) -> void:
	var h := size * 0.5
	ch = minf(ch, minf(h.x, minf(h.y, h.z)) * 0.6)
	# Vertex of corner s that lies on the face normal to `axis`.
	var v := func(s: Vector3, axis: int) -> Vector3:
		var p := s * (h - Vector3(ch, ch, ch))
		p[axis] = s[axis] * h[axis]
		return c + p
	for axis in 3:
		var a := (axis + 1) % 3
		var b := (axis + 2) % 3
		for side in [-1.0, 1.0]:
			var q := []
			for uv in [[-1, -1], [1, -1], [1, 1], [-1, 1]]:
				var s := Vector3.ZERO
				s[axis] = side
				s[a] = uv[0]
				s[b] = uv[1]
				q.append(v.call(s, axis))
			var n := Vector3.ZERO
			n[axis] = side
			_quad(st, q, n)
	if ch <= 0.0:
		return
	for along in 3:  # twelve edge bevels
		var a := (along + 1) % 3
		var b := (along + 2) % 3
		for sa in [-1.0, 1.0]:
			for sb in [-1.0, 1.0]:
				var s0 := Vector3.ZERO
				s0[a] = sa
				s0[b] = sb
				s0[along] = -1.0
				var s1 := s0
				s1[along] = 1.0
				var n := Vector3.ZERO
				n[a] = sa
				n[b] = sb
				_quad(st, [v.call(s0, a), v.call(s1, a), v.call(s1, b), v.call(s0, b)], n.normalized())
	for sx in [-1.0, 1.0]:  # eight corner triangles
		for sy in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				var s := Vector3(sx, sy, sz)
				_tri(st, v.call(s, 0), v.call(s, 1), v.call(s, 2), s.normalized())


func _quad(st: SurfaceTool, q: Array, n: Vector3) -> void:
	_tri(st, q[0], q[1], q[2], n)
	_tri(st, q[0], q[2], q[3], n)


func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3) -> void:
	# Godot front faces wind clockwise as seen from outside.
	if (b - a).cross(c - a).dot(n) > 0.0:
		var t := b
		b = c
		c = t
	for p in [a, b, c]:
		st.set_normal(n)
		st.add_vertex(p)


# ---------------------------------------------------------------- assembly

func _build(wall: bool) -> Node3D:
	var root := Node3D.new()
	root.name = "HatchWall" if wall else "HatchFloor"
	root.set_script(load(OUT + "hatch_assembly.gd"))
	root.variant = 0 if wall else 1
	var frame := {}
	var door := {}
	var strip := {}
	var lamp := {}
	var solids := []  # [lo, hi] collision boxes for the frame
	if wall:
		_wall_parts(frame, door, strip, lamp, solids)
	else:
		_floor_parts(frame, door, strip, lamp, solids)

	_child(root, root, _instance("Frame", _mesh(frame)))
	_child(root, root, _instance("LightStrip", _mesh(strip)))
	_child(root, root, _instance("Lamp", _mesh(lamp)))

	var door_node := Node3D.new()
	door_node.name = "Door"
	_child(root, root, door_node)
	_child(root, door_node, _instance("Panel", _mesh(door)))
	var door_body := StaticBody3D.new()
	door_body.name = "Body"
	_child(root, door_node, door_body)
	if wall:
		_shape(root, door_body, "Shape", Vector3(-0.485, 0, -0.035), Vector3(0.485, 1.61, 0.035))
	else:
		_shape(root, door_body, "Shape", Vector3(-0.435, -0.074, -0.432), Vector3(0.435, -0.002, 0.432))

	var body := StaticBody3D.new()
	body.name = "FrameBody"
	_child(root, root, body)
	for i in solids.size():
		_shape(root, body, "Shape%d" % i, solids[i][0], solids[i][1])

	var spot := SpotLight3D.new()
	spot.name = "Spill"
	spot.light_color = Color(0.85, 0.92, 1.0)
	spot.spot_range = 3.5
	spot.spot_angle = 48.0
	spot.shadow_enabled = true
	spot.visible = false
	_child(root, root, spot)

	if wall:
		_label(root, "LabelFront", Transform3D(Basis(), Vector3(0, 1.69, 0.128)))
		_label(root, "LabelBack", Transform3D(Basis(Vector3.UP, PI), Vector3(0, 1.69, -0.128)))
		spot.position = Vector3(0, 1.55, -0.2)
	else:
		_label(root, "LabelFront", Transform3D(
				Basis(Vector3.RIGHT, -PI / 2), Vector3(0, 0.012, 0.56)))
		_label(root, "LabelBack", Transform3D(
				Basis(Vector3.LEFT, Vector3.FORWARD, Vector3.DOWN), Vector3(0, -0.212, -0.56)))
		spot.position = Vector3(-0.3, -0.3, 0)
	return root


func _wall_parts(frame: Dictionary, door: Dictionary, strip: Dictionary,
		lamp: Dictionary, solids: Array) -> void:
	# Left jamb (full depth).
	var boxes := [
		[Vector3(-0.68, 0, -0.12), Vector3(-0.479, 1.78, 0.12)],
		[Vector3(1.52, 0, -0.12), Vector3(1.58, 1.78, 0.12)],  # pocket end cap
	]
	# Face plates either side of the door slot: lintel and pocket.
	for z in [[0.09, 0.12], [-0.12, -0.09]]:
		boxes.append([Vector3(-0.479, 1.604, z[0]), Vector3(1.52, 1.78, z[1])])
		boxes.append([Vector3(0.479, 0, z[0]), Vector3(1.52, 1.604, z[1])])
	for b in boxes:
		_add(frame, "frame", b[0], b[1])
		solids.append(b)
	_add(frame, "trim", Vector3(-0.479, -0.02, -0.15), Vector3(0.479, 0.006, 0.15), 0.004)
	for s in [-1.0, 1.0]:
		var face: float = 0.12 * s
		# Pocket ribs and the outer lip.
		for x in [0.72, 1.0, 1.28]:
			_add(frame, "trim", _lo(x, 0.12, face, x + 0.07, 1.48, face + 0.012 * s),
					_hi(x, 0.12, face, x + 0.07, 1.48, face + 0.012 * s))
		# Grab handle: two stand-offs and a bar, left of the opening.
		for y in [0.86, 1.22]:
			_add(frame, "trim", _lo(-0.61, y, face, -0.57, y + 0.04, face + 0.06 * s),
					_hi(-0.61, y, face, -0.57, y + 0.04, face + 0.06 * s))
		_add(frame, "grip", _lo(-0.608, 0.82, face + 0.05 * s, -0.572, 1.3, face + 0.086 * s),
				_hi(-0.608, 0.82, face + 0.05 * s, -0.572, 1.3, face + 0.086 * s), 0.012)
		# Lamp housing and lamp.
		_add(frame, "trim", _lo(0.53, 1.65, face, 0.63, 1.73, face + 0.014 * s),
				_hi(0.53, 1.65, face, 0.63, 1.73, face + 0.014 * s))
		_add(lamp, "lamp", _lo(0.55, 1.665, face + 0.01 * s, 0.61, 1.715, face + 0.028 * s),
				_hi(0.55, 1.665, face + 0.01 * s, 0.61, 1.715, face + 0.028 * s), 0.012)
		# Light strip: left, right, top.
		var z0: float = 0.095 * s
		var z1: float = 0.115 * s
		_add(strip, "strip", _lo(-0.479, 0.02, z0, -0.475, 1.6, z1), _hi(-0.479, 0.02, z0, -0.475, 1.6, z1), 0.0)
		_add(strip, "strip", _lo(0.475, 0.02, z0, 0.479, 1.6, z1), _hi(0.475, 0.02, z0, 0.479, 1.6, z1), 0.0)
		_add(strip, "strip", _lo(-0.475, 1.6, z0, 0.475, 1.604, z1), _hi(-0.475, 1.6, z0, 0.475, 1.604, z1), 0.0)
	# Door: slab, ribs, kick plate, latch boss.
	_add(door, "door", Vector3(-0.485, 0.008, -0.035), Vector3(0.485, 1.61, 0.035), 0.012)
	for s in [-1.0, 1.0]:
		var f: float = 0.035 * s
		for y in [0.3, 1.18]:
			_add(door, "trim", _lo(-0.4, y, f, 0.4, y + 0.09, f + 0.018 * s),
					_hi(-0.4, y, f, 0.4, y + 0.09, f + 0.018 * s))
		_add(door, "frame", _lo(-0.43, 0.05, f, 0.43, 0.2, f + 0.01 * s),
				_hi(-0.43, 0.05, f, 0.43, 0.2, f + 0.01 * s))
		_add(door, "frame", _lo(-0.14, 0.66, f, 0.14, 0.94, f + 0.02 * s),
				_hi(-0.14, 0.66, f, 0.14, 0.94, f + 0.02 * s), 0.018)
		_add(door, "grip", _lo(-0.11, 0.785, f + 0.018 * s, 0.11, 0.815, f + 0.04 * s),
				_hi(-0.11, 0.785, f + 0.018 * s, 0.11, 0.815, f + 0.04 * s))


func _floor_parts(frame: Dictionary, door: Dictionary, strip: Dictionary,
		lamp: Dictionary, solids: Array) -> void:
	var boxes := [
		[Vector3(-0.6, -0.2, -0.65), Vector3(-0.429, 0, 0.65)],    # -X rim
		[Vector3(-0.429, -0.2, 0.429), Vector3(1.42, 0, 0.65)],    # +Z rim
		[Vector3(-0.429, -0.2, -0.65), Vector3(1.42, 0, -0.429)],  # -Z rim
		[Vector3(1.42, -0.2, -0.65), Vector3(1.5, 0, 0.65)],       # end cap
		[Vector3(0.429, -0.016, -0.429), Vector3(1.42, 0, 0.429)],     # pocket top
		[Vector3(0.429, -0.2, -0.429), Vector3(1.42, -0.184, 0.429)],  # pocket bottom
	]
	for b in boxes:
		_add(frame, "frame", b[0], b[1], 0.006)
		solids.append(b)
	for face in [[0.0, 1.0], [-0.2, -1.0]]:
		var y: float = face[0]
		var s: float = face[1]
		# Threshold plate on the -X edge.
		_add(frame, "trim", _lo(-0.51, y, -0.4, -0.433, y + 0.008 * s, 0.4),
				_hi(-0.51, y, -0.4, -0.433, y + 0.008 * s, 0.4), 0.003)
		# Grab handle beside the opening.
		for z in [-0.2, 0.16]:
			_add(frame, "trim", _lo(-0.575, y, z, -0.535, y + 0.08 * s, z + 0.04),
					_hi(-0.575, y, z, -0.535, y + 0.08 * s, z + 0.04))
		_add(frame, "grip", _lo(-0.573, y + 0.07 * s, -0.25, -0.537, y + 0.106 * s, 0.25),
				_hi(-0.573, y + 0.07 * s, -0.25, -0.537, y + 0.106 * s, 0.25), 0.012)
		# Slide rails over the pocket.
		for z in [-0.34, 0.29]:
			_add(frame, "trim", _lo(0.5, y, z, 1.38, y + 0.006 * s, z + 0.05),
					_hi(0.5, y, z, 1.38, y + 0.006 * s, z + 0.05), 0.002)
		var lz: float = 0.56 * s
		_add(lamp, "lamp", _lo(0.5, y, lz - 0.03, 0.56, y + 0.016 * s, lz + 0.03),
				_hi(0.5, y, lz - 0.03, 0.56, y + 0.016 * s, lz + 0.03), 0.006)
	# Light strip: a ring near each face of the shaft.
	for y in [[-0.014, -0.001], [-0.199, -0.182]]:
		for r in [[-0.429, -0.425, -0.425, 0.425], [0.425, 0.429, -0.425, 0.425],
				[-0.425, 0.425, -0.429, -0.425], [-0.425, 0.425, 0.425, 0.429]]:
			_add(strip, "strip", Vector3(r[0], y[0], r[2]), Vector3(r[1], y[1], r[3]), 0.0)
	# Mid-shaft ring, visible while passing through.
	for r in [[-0.429, -0.425, -0.425, 0.425],
			[-0.425, 0.425, -0.429, -0.425], [-0.425, 0.425, 0.425, 0.429]]:
		_add(strip, "strip", Vector3(r[0], -0.156, r[2]), Vector3(r[1], -0.14, r[3]), 0.0)
	_add(door, "door", Vector3(-0.435, -0.074, -0.432), Vector3(0.435, -0.022, 0.432), 0.01)
	for face in [[-0.022, 1.0], [-0.074, -1.0]]:
		var y: float = face[0]
		var s: float = face[1]
		for z in [-0.3, 0.22]:
			_add(door, "trim", _lo(-0.36, y, z, 0.36, y + 0.012 * s, z + 0.08),
					_hi(-0.36, y, z, 0.36, y + 0.012 * s, z + 0.08), 0.004)
		_add(door, "frame", _lo(-0.13, y, -0.13, 0.13, y + 0.016 * s, 0.13),
				_hi(-0.13, y, -0.13, 0.13, y + 0.016 * s, 0.13), 0.012)
		_add(door, "grip", _lo(-0.1, y + 0.01 * s, -0.018, 0.1, y + 0.02 * s, 0.018),
				_hi(-0.1, y + 0.01 * s, -0.018, 0.1, y + 0.02 * s, 0.018), 0.004)


## Corner helpers so mirrored faces can be written without sorting by hand.
func _lo(x0: float, y0: float, z0: float, x1: float, y1: float, z1: float) -> Vector3:
	return Vector3(minf(x0, x1), minf(y0, y1), minf(z0, z1))


func _hi(x0: float, y0: float, z0: float, x1: float, y1: float, z1: float) -> Vector3:
	return Vector3(maxf(x0, x1), maxf(y0, y1), maxf(z0, z1))


func _instance(node_name: String, mesh: Mesh) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	return mi


func _child(root: Node, parent: Node, node: Node) -> void:
	parent.add_child(node)
	node.owner = root


func _shape(root: Node, body: Node, node_name: String, lo: Vector3, hi: Vector3) -> void:
	var box := BoxShape3D.new()
	box.size = hi - lo
	var cs := CollisionShape3D.new()
	cs.name = node_name
	cs.shape = box
	cs.position = (lo + hi) * 0.5
	_child(root, body, cs)


func _label(root: Node, node_name: String, xform: Transform3D) -> void:
	var label := Label3D.new()
	label.name = node_name
	label.transform = xform
	label.pixel_size = 0.001
	label.font_size = 64
	label.outline_size = 8
	label.modulate = Color(0.9, 0.95, 1.0)
	label.double_sided = false
	label.text = "DESTINATION"
	_child(root, root, label)


func _count(node: Node) -> int:
	var n := 0
	if node is MeshInstance3D:
		for i in node.mesh.get_surface_count():
			n += node.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX].size() / 3
	for c in node.get_children():
		n += _count(c)
	return n
