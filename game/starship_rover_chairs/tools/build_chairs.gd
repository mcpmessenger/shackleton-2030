extends SceneTree
## Regenerates starship_chair.tscn and rover_chair.tscn from code.
## Run from the project root:
##   godot --path . -s res://starship_rover_chairs/tools/build_chairs.gd
## The shipped scenes are already baked; you only need this to change geometry.

var _surf := {}        # material name -> {v, n, uv}
var _mats := {}
var _order: Array[String] = []


func _initialize() -> void:
	var out: String = get_script().resource_path.get_base_dir().get_base_dir()
	_make_materials()
	_build_starship(out.path_join("starship_chair.tscn"))
	_build_rover(out.path_join("rover_chair.tscn"))
	quit()


# ------------------------------------------------------------------ materials

func _mat(id: String, color: Color, rough: float, metal := 0.0) -> void:
	var m := StandardMaterial3D.new()
	m.resource_name = id
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	_mats[id] = m
	_order.append(id)


func _make_materials() -> void:
	_mat("shell_white", Color(0.76, 0.77, 0.79), 0.55)
	_mat("graphite", Color(0.14, 0.15, 0.17), 0.5, 0.35)
	_mat("cushion_gray", Color(0.60, 0.61, 0.63), 0.95)
	_mat("accent_orange", Color(0.70, 0.31, 0.07), 0.8)
	_mat("alloy", Color(0.55, 0.57, 0.60), 0.35, 0.7)
	_mat("weave_dark", Color(1, 1, 1), 0.95)
	# 64x64 basket weave, generated here so no image files are needed.
	var img := Image.create(64, 64, false, Image.FORMAT_RGB8)
	for y in 64:
		for x in 64:
			var horiz := (int(x / 8) + int(y / 8)) % 2 == 0
			var t: int = (y % 8) if horiz else (x % 8)
			var v: float = 0.13 + 0.09 * sin(PI * (t + 0.5) / 8.0)
			if not horiz:
				v *= 0.82
			img.set_pixel(x, y, Color(v, v * 1.02, v * 1.06))
	img.generate_mipmaps()
	_mats["weave_dark"].albedo_texture = ImageTexture.create_from_image(img)


# ------------------------------------------------------------------ geometry core
# A "part" is a closed solid given as a flat array of triangle corners.

func _emit(mat: String, tris: PackedVector3Array, crease_deg := 40.0) -> void:
	# Make winding outward (positive signed volume).
	var vol := 0.0
	for i in range(0, tris.size(), 3):
		vol += tris[i].dot(tris[i + 1].cross(tris[i + 2]))
	if vol < 0.0:
		for i in range(0, tris.size(), 3):
			var t := tris[i + 1]
			tris[i + 1] = tris[i + 2]
			tris[i + 2] = t
	var fn := PackedVector3Array()
	var at := {}
	for i in range(0, tris.size(), 3):
		var n := (tris[i + 1] - tris[i]).cross(tris[i + 2] - tris[i])
		if n.length() < 1e-10:
			continue
		fn.append(n)
	var clean := PackedVector3Array()
	for i in range(0, tris.size(), 3):
		if (tris[i + 1] - tris[i]).cross(tris[i + 2] - tris[i]).length() >= 1e-10:
			clean.append_array([tris[i], tris[i + 1], tris[i + 2]])
	for i in clean.size():
		var key := Vector3i((clean[i] * 10000.0).round())
		if not at.has(key):
			at[key] = []
		at[key].append(i / 3)
	if not _surf.has(mat):
		_surf[mat] = {"v": PackedVector3Array(), "n": PackedVector3Array(), "uv": PackedVector2Array()}
	var s: Dictionary = _surf[mat]
	var limit := cos(deg_to_rad(crease_deg))
	for f in fn.size():
		var own := fn[f].normalized()
		for c in [0, 2, 1]:  # Godot front faces are clockwise
			var p := clean[f * 3 + c]
			var sum := Vector3.ZERO
			for g in at[Vector3i((p * 10000.0).round())]:
				if fn[g].normalized().dot(own) >= limit:
					sum += fn[g]
			s.v.append(p)
			s.n.append(sum.normalized())
			s.uv.append(Vector2(p.x, p.y + p.z) * 9.0)


## Loft a list of rings (equal, even point count). Ring points j and (n-1-j)
## must face each other so the end caps can be stripped.
func _loft(mat: String, rings: Array, crease := 40.0) -> void:
	var t := PackedVector3Array()
	var n: int = rings[0].size()
	for i in rings.size() - 1:
		for j in n:
			var a: Vector3 = rings[i][j]
			var b: Vector3 = rings[i][(j + 1) % n]
			var c: Vector3 = rings[i + 1][(j + 1) % n]
			var d: Vector3 = rings[i + 1][j]
			t.append_array([a, b, c, a, c, d])
	for end in [0, rings.size() - 1]:
		var r: Array = rings[end]
		for j in n / 2 - 1:
			var q := [r[j], r[j + 1], r[n - 2 - j], r[n - 1 - j]]
			if end == 0:
				t.append_array([q[1], q[0], q[3], q[1], q[3], q[2]])
			else:
				t.append_array([q[0], q[1], q[2], q[0], q[2], q[3]])
	_emit(mat, t, crease)


func _basis_for(dir: Vector3, hint := Vector3.RIGHT) -> Array:
	var side := hint - dir * hint.dot(dir)
	if side.length() < 0.1:
		side = Vector3.UP - dir * Vector3.UP.dot(dir)
	side = side.normalized()
	return [side, dir.cross(side).normalized()]


## Tube along a polyline with mitred joints.
func _tube(mat: String, pts: Array, radius: float, sides := 6) -> void:
	var rings: Array = []
	var side := Vector3.RIGHT
	for i in pts.size():
		var d_in: Vector3 = (pts[i] - pts[max(i - 1, 0)]).normalized()
		var d_out: Vector3 = (pts[min(i + 1, pts.size() - 1)] - pts[i]).normalized()
		var dir := (d_in + d_out).normalized()
		var b := _basis_for(dir, side)
		side = b[0]
		var ring: Array = []
		for k in sides:
			var a := TAU * (k + 0.5) / sides
			ring.append(pts[i] + (b[0] * cos(a) + b[1] * sin(a)) * radius)
		rings.append(ring)
	_loft(mat, rings, 50.0)


## Flat strap along a polyline; `width` runs along X.
func _strap(mat: String, pts: Array, width := 0.042, thick := 0.008) -> void:
	var rings: Array = []
	for i in pts.size():
		var dir: Vector3 = (pts[min(i + 1, pts.size() - 1)] - pts[max(i - 1, 0)]).normalized()
		var b := _basis_for(dir)
		var w: Vector3 = b[0] * width * 0.5
		var h: Vector3 = b[1] * thick * 0.5
		rings.append([pts[i] - w - h, pts[i] + w - h, pts[i] + w + h, pts[i] - w + h])
	_loft(mat, rings, 35.0)


## Box with chamfered edges (44 triangles), or a plain box if bevel is 0.
func _box(mat: String, center: Vector3, size: Vector3, bevel := 0.006, basis := Basis()) -> void:
	var h := size * 0.5
	var pts: Array = []
	for sx in [-1, 1]:
		for sy in [-1, 1]:
			for sz in [-1, 1]:
				var s := Vector3(sx, sy, sz)
				if bevel <= 0.0:
					pts.append(s * h)
				else:
					for axis in 3:
						var p := s * (h - Vector3.ONE * bevel)
						p[axis] = s[axis] * h[axis]
						pts.append(p)
	# Faces = convex hull: collect points on each supporting plane.
	var normals: Array = []
	for x in [-1, 0, 1]:
		for y in [-1, 0, 1]:
			for z in [-1, 0, 1]:
				var k: int = absi(x) + absi(y) + absi(z)
				if k == 1 or (k > 1 and bevel > 0.0):
					normals.append(Vector3(x, y, z).normalized())
	var t := PackedVector3Array()
	for n: Vector3 in normals:
		var far := -INF
		for p: Vector3 in pts:
			far = maxf(far, n.dot(p))
		var face: Array = []
		var mid := Vector3.ZERO
		for p: Vector3 in pts:
			if n.dot(p) > far - 1e-5:
				face.append(p)
				mid += p
		mid /= face.size()
		var u: Vector3 = (face[0] - mid).normalized()
		var v := n.cross(u)
		face.sort_custom(func(a, b): return atan2((a - mid).dot(v), (a - mid).dot(u)) < atan2((b - mid).dot(v), (b - mid).dot(u)))
		for i in range(1, face.size() - 1):
			for p: Vector3 in [face[0], face[i], face[i + 1]]:
				t.append(basis * p + center)
	_emit(mat, t, 30.0)


## Solid of revolution about the Y axis; profile is [radius, y] pairs, bottom to top.
func _lathe(mat: String, profile: Array, sides: int) -> void:
	var rings: Array = []
	for pr in profile:
		var ring: Array = []
		for k in sides:
			var a := TAU * k / sides
			ring.append(Vector3(cos(a) * pr[0], pr[1], sin(a) * pr[0]))
		rings.append(ring)
	_loft(mat, rings, 40.0)


func _torus(mat: String, y: float, major: float, minor: float, seg: int, sec: int) -> void:
	var t := PackedVector3Array()
	var p := func(i: int, j: int) -> Vector3:
		var a := TAU * (i % seg) / seg
		var b := TAU * (j % sec) / sec
		var r := major + cos(b) * minor
		return Vector3(cos(a) * r, y + sin(b) * minor, sin(a) * r)
	for i in seg:
		for j in sec:
			t.append_array([p.call(i, j), p.call(i + 1, j), p.call(i + 1, j + 1),
					p.call(i, j), p.call(i + 1, j + 1), p.call(i, j + 1)])
	_emit(mat, t, 50.0)


## Thin curved slab: `f.call(u, v)` gives the front surface point, u in [-1,1],
## v in [0,1]; it is extruded by `back` to give the slab its thickness.
func _slab(mat: String, f: Callable, nu: int, nv: int, back: Vector3, crease := 40.0) -> void:
	var rings: Array = []
	for i in nv + 1:
		var front: Array = []
		var rear: Array = []
		for j in nu + 1:
			var p: Vector3 = f.call(-1.0 + 2.0 * j / nu, float(i) / nv)
			front.append(p)
			rear.append(p + back)
		rear.reverse()
		rings.append(front + rear)
	_loft(mat, rings, crease)


static func _interp(table: Array, key: float, col: int) -> float:
	if key <= table[0][0]:
		return table[0][col]
	for i in table.size() - 1:
		if key <= table[i + 1][0]:
			return lerpf(table[i][col], table[i + 1][col], inverse_lerp(table[i][0], table[i + 1][0], key))
	return table[-1][col]


# ------------------------------------------------------------------ Starship chair

# Backrest stations: y, inner-face z at centre, half width, side wrap (toward -Z)
const BACK := [
	[0.43, 0.215, 0.260, 0.070], [0.55, 0.228, 0.248, 0.095], [0.70, 0.245, 0.250, 0.085],
	[0.86, 0.265, 0.280, 0.085], [0.95, 0.277, 0.280, 0.085], [1.02, 0.283, 0.205, 0.045],
	[1.07, 0.286, 0.150, 0.035], [1.13, 0.288, 0.170, 0.070], [1.21, 0.290, 0.162, 0.062],
	[1.25, 0.292, 0.120, 0.030],
]


func _back_z(x: float, y: float) -> float:
	var u := clampf(absf(x) / _interp(BACK, y, 2), 0.0, 1.0)
	return _interp(BACK, y, 1) - _interp(BACK, y, 3) * u * u * u


## Height of the seat cushion top (0.48 flat centre, raised outer edges).
func _seat_y(x: float, z: float) -> float:
	var u := clampf(absf(x) / 0.19, 0.0, 1.0)
	var front := clampf((-0.17 - z) / 0.055, 0.0, 1.0)
	return 0.48 + 0.018 * pow(u, 4.0) - 0.018 * front * front


func _build_starship(path: String) -> void:
	_surf = {}

	# Pedestal: floor flange, column, rotation ring, swivel head.
	_lathe("graphite", [[0.220, 0.0], [0.220, 0.016], [0.200, 0.028]], 24)
	_lathe("graphite", [[0.100, 0.026], [0.100, 0.060], [0.068, 0.085], [0.062, 0.335], [0.095, 0.355], [0.095, 0.385]], 14)
	_torus("alloy", 0.058, 0.108, 0.009, 24, 6)
	for k in 6:
		var a := TAU * (k + 0.5) / 6.0
		_box("alloy", Vector3(cos(a) * 0.175, 0.031, sin(a) * 0.175), Vector3(0.022, 0.010, 0.022), 0.0)
	_box("graphite", Vector3(0, 0.388, 0.02), Vector3(0.30, 0.026, 0.30), 0.008)

	# Seat pan shell: cross-sections lofted front to back.
	var pan_rings: Array = []
	# z, half width, floor of pan, rim height
	for st in [[-0.245, 0.235, 0.405, 0.448], [-0.215, 0.262, 0.394, 0.495], [-0.10, 0.272, 0.392, 0.535],
			[0.10, 0.270, 0.392, 0.555], [0.235, 0.255, 0.400, 0.545]]:
		var inner: Array = []
		var outer: Array = []
		var w: float = st[1]
		var lo: float = st[2]
		var top: float = st[3]
		var floor_y := lo + 0.040
		for u in [-1.0, -0.86, -0.70, 0.0, 0.70, 0.86, 1.0]:
			var a := absf(u)
			var rise := 1.0 if a > 0.99 else (0.55 if a > 0.8 else 0.0)
			inner.append(Vector3(u * (w - 0.022), lerpf(floor_y, top, rise), st[0]))
			outer.append(Vector3(u * w, lo + (top - 0.012 - lo) * (1.0 if a > 0.99 else (0.22 if a > 0.8 else 0.0)), st[0]))
		outer.reverse()
		pan_rings.append(inner + outer)
	_loft("shell_white", pan_rings)

	# Back shell.
	var back_rings: Array = []
	for st in BACK:
		var inner: Array = []
		var outer: Array = []
		for u in [-1.0, -0.82, -0.55, -0.27, 0.0, 0.27, 0.55, 0.82, 1.0]:
			var z: float = st[1] - st[3] * pow(absf(u), 3.0)
			inner.append(Vector3(u * st[2], st[0], z))
			outer.append(Vector3(u * (st[2] + 0.012), st[0], z + lerpf(0.038, 0.022, pow(absf(u), 2.0))))
		outer.reverse()
		back_rings.append(inner + outer)
	_loft("shell_white", back_rings)
	_box("graphite", Vector3(0, 0.44, 0.24), Vector3(0.34, 0.085, 0.05), 0.012)

	# Spine panel on the outside of the back shell (breaks up the large white face).
	_slab("graphite", func(u, v):
		var y := lerpf(0.54, 0.95, v)
		var x: float = u * lerpf(0.055, 0.085, v)
		return Vector3(x, y, _interp(BACK, y, 1) + 0.043), 2, 4, Vector3(0, 0, -0.012), 30.0)

	# Cushions: seat pad, lumbar, upper back, headrest.
	_slab("cushion_gray", func(u, v):
		var x: float = u * 0.19
		var z := lerpf(-0.232, 0.205, v)
		return Vector3(x, _seat_y(x, z), z), 6, 5, Vector3(0, -0.045, 0))
	for pad in [[0.485, 0.705, 0.175, 0.175, 3], [0.725, 0.975, 0.180, 0.200, 4], [1.085, 1.215, 0.118, 0.118, 2]]:
		_slab("cushion_gray", func(u, v):
			var y := lerpf(pad[0], pad[1], v)
			var x: float = u * lerpf(pad[2], pad[3], v)
			var edge := 0.010 if (absf(u) > 0.99 or v < 0.01 or v > 0.99) else 0.0
			return Vector3(x, y, _back_z(x, y) - 0.024 + edge), 6, pad[4], Vector3(0, 0, 0.028))

	# Side accent strips on the shell rims.
	for sx in [-1.0, 1.0]:
		var line: Array = []
		for y in [0.74, 0.86, 0.95]:
			line.append(Vector3(sx * (_interp(BACK, y, 2) + 0.004), y, _back_z(_interp(BACK, y, 2), y) - 0.001))
		_strap("accent_orange", line, 0.012, 0.006)

	# Footrest bar on two struts from the flange.
	for sx in [-1.0, 1.0]:
		_tube("graphite", [Vector3(sx * 0.07, 0.045, -0.07), Vector3(sx * 0.15, 0.05, -0.20), Vector3(sx * 0.17, 0.125, -0.315)], 0.016, 6)
	_tube("alloy", [Vector3(-0.21, 0.125, -0.317), Vector3(0.21, 0.125, -0.317)], 0.019, 8)

	# Five-point harness.
	var buckle := Vector3(0, _seat_y(0, -0.055) + 0.017, -0.055)
	for sx in [-1.0, 1.0]:
		var sh: Array = []
		for y in [1.005, 0.95, 0.86, 0.75, 0.66, 0.56, 0.505]:
			var x: float = sx * lerpf(0.050, 0.095, clampf((y - 0.5) / 0.45, 0.0, 1.0))
			sh.append(Vector3(x, y, _back_z(x, y) - 0.029))
		for q in [[0.047, 0.145], [0.040, 0.060], [0.028, -0.030]]:
			sh.append(Vector3(sx * q[0], _seat_y(sx * q[0], q[1]) + 0.006, q[1]))
		_strap("accent_orange", sh)
		_box("graphite", Vector3(sx * 0.095, 1.012, _back_z(0.095, 1.012) - 0.006), Vector3(0.062, 0.022, 0.018), 0.004)
		# Shoulder adjuster.
		_box("graphite", Vector3(sx * 0.076, 0.80, _back_z(0.076, 0.80) - 0.033), Vector3(0.052, 0.030, 0.010), 0.003)
		var lap: Array = [Vector3(sx * 0.236, 0.490, 0.085)]
		for q in [[0.185, 0.060], [0.125, 0.015], [0.040, -0.045]]:
			lap.append(Vector3(sx * q[0], _seat_y(sx * q[0], q[1]) + 0.009, q[1]))
		_strap("accent_orange", lap)
		_box("graphite", Vector3(sx * 0.235, 0.478, 0.090), Vector3(0.020, 0.040, 0.050), 0.004)
	var crotch: Array = []
	for z in [-0.175, -0.125, -0.070]:
		crotch.append(Vector3(0, _seat_y(0, z) + 0.005, z))
	_strap("accent_orange", crotch)
	_box("graphite", Vector3(0, _seat_y(0, -0.18) + 0.004, -0.18), Vector3(0.058, 0.010, 0.022), 0.003)
	_box("alloy", buckle, Vector3(0.085, 0.028, 0.080), 0.010)
	_box("accent_orange", buckle + Vector3(0, 0.016, 0), Vector3(0.036, 0.008, 0.036), 0.003)

	var body := _surf

	# Folding armrests: separate meshes, origin on the hinge axis (local X).
	var arms: Array = []
	for sx in [-1.0, 1.0]:
		var pivot := Vector3(sx * 0.284, 0.665, 0.145)
		_surf = {}
		_box("graphite", Vector3(0, -0.006, -0.145), Vector3(0.040, 0.026, 0.300), 0.008)
		_box("cushion_gray", Vector3(0, 0.016, -0.155), Vector3(0.050, 0.022, 0.250), 0.008)
		_tube("alloy", [Vector3(-0.022, 0, 0), Vector3(0.022, 0, 0)], 0.022, 8)
		arms.append({"name": "ArmrestLeft" if sx < 0 else "ArmrestRight", "pos": pivot, "surf": _surf})
		# Fixed hinge boss on the shell.
		_surf = body
		_box("graphite", Vector3(sx * 0.255, 0.660, 0.175), Vector3(0.030, 0.085, 0.075), 0.008)

	_surf = body
	_save(path, "StarshipChair", arms, Vector3(0, 0.48, 0.07))


# ------------------------------------------------------------------ Rover chair

func _upright_z(y: float) -> float:
	return remap(y, 0.52, 1.0, 0.192, 0.288)


## Front face of the sling backrest (sags toward +Z in the middle).
func _sling_back_z(x: float, y: float) -> float:
	var u := clampf(absf(x) / 0.228, 0.0, 1.0)
	return _upright_z(y) - 0.012 + 0.022 * (1.0 - u * u)


## Top face of the sling seat (sags down in the middle; 0.55 at the hips).
func _sling_seat_y(x: float, z: float) -> float:
	var u := clampf(absf(x) / 0.232, 0.0, 1.0)
	return remap(z, -0.235, 0.17, 0.575, 0.556) - 0.020 * (1.0 - u * u)


func _build_rover(path: String) -> void:
	_surf = {}
	var rx := 0.250

	for sx in [-1.0, 1.0]:
		var x: float = sx * rx
		# Mounting rail with end stops and bolt pads.
		_box("graphite", Vector3(x, 0.020, 0.005), Vector3(0.050, 0.040, 0.610), 0.008)
		for z in [-0.265, 0.275]:
			_box("alloy", Vector3(x, 0.047, z), Vector3(0.034, 0.014, 0.034), 0.003)
		# Legs, seat side tube, back upright, brace.
		_tube("graphite", [Vector3(x, 0.035, -0.205), Vector3(x, 0.562, -0.240)], 0.020, 8)
		_tube("graphite", [Vector3(x, 0.035, 0.190), Vector3(x, 0.530, 0.194), Vector3(x, 1.0 - 0.018, _upright_z(0.982))], 0.020, 8)
		_tube("graphite", [Vector3(x, 0.565, -0.262), Vector3(x, 0.545, 0.192)], 0.020, 8)
		_tube("graphite", [Vector3(x, 0.060, -0.205), Vector3(x, 0.500, 0.180)], 0.012, 6)
		# Fixed armrest: tube off the upright, down to the seat tube.
		var ax: float = sx * 0.292
		_tube("graphite", [Vector3(x, 0.745, _upright_z(0.745)), Vector3(ax, 0.750, 0.175),
				Vector3(ax, 0.750, -0.125), Vector3(ax, 0.705, -0.170), Vector3(x, 0.558, -0.170)], 0.016, 8)
		_box("shell_white", Vector3(ax, 0.770, 0.010), Vector3(0.044, 0.018, 0.220), 0.006)
		# Welded gusset under the front seat corner.
		_box("graphite", Vector3(x, 0.530, -0.212), Vector3(0.012, 0.055, 0.055), 0.0)

	# Cross members.
	for p in [[0.045, -0.206], [0.545, -0.244], [0.530, 0.192], [0.200, 0.191]]:
		_tube("graphite", [Vector3(-rx, p[0], p[1]), Vector3(rx, p[0], p[1])], 0.016, 8)
	_tube("graphite", [Vector3(-rx - 0.01, 0.982, _upright_z(0.982)), Vector3(rx + 0.01, 0.982, _upright_z(0.982))], 0.020, 8)
	_tube("graphite", [Vector3(-rx, 0.610, _upright_z(0.61) + 0.012), Vector3(rx, 0.610, _upright_z(0.61) + 0.012)], 0.013, 6)

	# Sling seat and backrest.
	_slab("weave_dark", func(u, v):
		var x: float = u * 0.232
		var z := lerpf(-0.235, 0.170, v)
		return Vector3(x, _sling_seat_y(x, z), z), 8, 4, Vector3(0, -0.010, 0))
	_slab("weave_dark", func(u, v):
		var x: float = u * 0.228
		var y := lerpf(0.625, 0.962, v)
		return Vector3(x, y, _sling_back_z(x, y)), 8, 4, Vector3(0, 0, 0.010))
	# Lacing tabs tying the sling to the frame.
	for sx in [-1.0, 1.0]:
		for y in [0.68, 0.80, 0.91]:
			_box("graphite", Vector3(sx * 0.234, y, _upright_z(y) - 0.004), Vector3(0.030, 0.024, 0.012), 0.0)
		for z in [-0.14, 0.06]:
			_box("graphite", Vector3(sx * 0.234, remap(z, -0.235, 0.17, 0.570, 0.551), z), Vector3(0.030, 0.010, 0.030), 0.0)

	# Rigid headrest plate on two posts above the back frame.
	for sx in [-1.0, 1.0]:
		_tube("graphite", [Vector3(sx * 0.085, 0.982, _upright_z(0.982)), Vector3(sx * 0.085, 1.130, 0.270),
				Vector3(sx * 0.085, 1.290, 0.250)], 0.012, 6)
	_box("shell_white", Vector3(0, 1.295, 0.224), Vector3(0.260, 0.160, 0.028), 0.010)
	_box("graphite", Vector3(0, 1.295, 0.207), Vector3(0.200, 0.105, 0.010), 0.004)
	_box("accent_orange", Vector3(0, 1.360, 0.208), Vector3(0.120, 0.010, 0.006), 0.0)

	# Four-point harness.
	var bz := -0.035
	var buckle := Vector3(0, _sling_seat_y(0, bz) + 0.018, bz)
	for sx in [-1.0, 1.0]:
		var sh: Array = [Vector3(sx * 0.105, 1.004, _upright_z(0.99) + 0.004), Vector3(sx * 0.103, 0.982, _upright_z(0.982) - 0.025)]
		for y in [0.92, 0.82, 0.72, 0.635]:
			var x: float = sx * lerpf(0.060, 0.098, (y - 0.6) / 0.34)
			sh.append(Vector3(x, y, _sling_back_z(x, y) - 0.007))
		for q in [[0.052, 0.140], [0.044, 0.060], [0.028, -0.015]]:
			sh.append(Vector3(sx * q[0], _sling_seat_y(sx * q[0], q[1]) + 0.006, q[1]))
		_strap("accent_orange", sh)
		_box("alloy", Vector3(sx * 0.078, 0.80, _sling_back_z(0.078, 0.80) - 0.013), Vector3(0.052, 0.028, 0.008), 0.0)
		var lap: Array = [Vector3(sx * 0.245, 0.578, 0.075)]
		for q in [[0.195, 0.052], [0.120, 0.010], [0.040, -0.028]]:
			lap.append(Vector3(sx * q[0], _sling_seat_y(sx * q[0], q[1]) + 0.010, q[1]))
		_strap("accent_orange", lap)
		_box("graphite", Vector3(sx * 0.247, 0.570, 0.078), Vector3(0.050, 0.030, 0.048), 0.005)
	_box("alloy", buckle, Vector3(0.082, 0.026, 0.074), 0.009)
	_box("accent_orange", buckle + Vector3(0, 0.015, 0), Vector3(0.034, 0.008, 0.034), 0.0)

	_save(path, "RoverChair", [], Vector3(0, 0.55, 0.05))


# ------------------------------------------------------------------ scene output

func _mesh(surf: Dictionary) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for id in _order:
		if not surf.has(id):
			continue
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = surf[id].v
		a[Mesh.ARRAY_NORMAL] = surf[id].n
		if id == "weave_dark":
			a[Mesh.ARRAY_TEX_UV] = surf[id].uv
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		var i := mesh.get_surface_count() - 1
		mesh.surface_set_material(i, _mats[id])
		mesh.surface_set_name(i, id)
	return mesh


func _add(root: Node, parent: Node, child: Node, title: String) -> void:
	child.name = title
	parent.add_child(child)
	child.owner = root


func _save(path: String, title: String, arms: Array, sit: Vector3) -> void:
	var root := Node3D.new()
	root.name = title
	var mi := MeshInstance3D.new()
	mi.mesh = _mesh(_surf)
	_add(root, root, mi, "Mesh")
	var bounds: AABB = mi.mesh.get_aabb()
	var tris := _count(mi.mesh)
	for arm in arms:
		var am := MeshInstance3D.new()
		am.mesh = _mesh(arm.surf)
		am.position = arm.pos
		_add(root, root, am, arm.name)
		bounds = bounds.merge(AABB(am.position + am.mesh.get_aabb().position, am.mesh.get_aabb().size))
		tris += _count(am.mesh)

	# Collision box: centred on the floor-mount origin, covering the whole chair.
	var hx := maxf(absf(bounds.position.x), absf(bounds.end.x))
	var z0 := bounds.position.z
	var z1 := bounds.end.z
	var body := StaticBody3D.new()
	_add(root, root, body, "Body")
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(snappedf(hx * 2.0, 0.001), snappedf(bounds.end.y, 0.001), snappedf(z1 - z0, 0.001))
	shape.shape = box
	shape.position = Vector3(0, box.size.y * 0.5, snappedf((z0 + z1) * 0.5, 0.001))
	_add(root, body, shape, "CollisionShape3D")

	var marker := Marker3D.new()
	marker.position = sit
	_add(root, root, marker, "SitAnchor")

	var packed := PackedScene.new()
	packed.pack(root)
	var err := ResourceSaver.save(packed, path)
	print("%s: %d triangles, bounds min %s max %s, save=%s" % [title, tris, bounds.position, bounds.end, error_string(err)])
	root.free()


func _count(mesh: ArrayMesh) -> int:
	var n := 0
	for i in mesh.get_surface_count():
		n += mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX].size() / 3
	return n
