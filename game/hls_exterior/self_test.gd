extends SceneTree
## Headless self-test:
##   godot --headless --path <project> -s res://hls_exterior/self_test.gd

const EPS := 0.001

var _fails := 0


func _init() -> void:
	var hls: Node3D = load("res://hls_exterior/hls_exterior.tscn").instantiate()
	root.add_child(hls)
	print("=== HLS exterior self-test (Godot %s) ===" % Engine.get_version_info().string)

	print("\n-- triangles --")
	var total := 0
	var box := AABB()
	var first := true
	for mi: MeshInstance3D in hls.find_children("*", "MeshInstance3D", true, false):
		var tris := _tris(mi.mesh)
		total += tris
		print("  %-14s %6d" % [mi.name, tris])
		var b: AABB = _xf(hls, mi) * mi.mesh.get_aabb()
		box = b if first else box.merge(b)
		first = false
	print("  TOTAL          %6d  (budget 30000)" % total)
	_check(total <= 30000, "triangle budget")
	print("  bounds: y %.3f .. %.3f, x +-%.2f, z +-%.2f" % [box.position.y, box.end.y, box.end.x, box.end.z])

	print("\n-- anchors --")
	for n in ["NoseDock", "ElevatorRailTop", "CargoRing"]:
		var m := hls.get_node_or_null(NodePath(n)) as Marker3D
		_check(m != null, n + " exists")
		if m:
			print("  %-16s %s" % [n, _v(m.position)])

	print("\n-- lights --")
	var lamps := hls.find_children("*", "Light3D", true, false)
	for l: Light3D in lamps:
		print("  %-12s %-12s %s" % [l.name, l.get_class(), _v(l.position)])
	_check(lamps.size() == 3, "three lights")

	print("\n-- window anchors --")
	var anchor_names: Array[String] = []
	for k in 10:
		anchor_names.append("Window%d" % k)
	for k in 10:
		anchor_names.append("WindowLower%d" % k)
	_check(anchor_names.size() == 20, "20 window anchors")
	var upper_y_sum := 0.0
	var lower_y_sum := 0.0
	for aname in anchor_names:
		var w := hls.get_node_or_null("WindowAnchors/%s" % aname) as Marker3D
		_check(w != null, "%s exists" % aname)
		if w:
			var look := -w.transform.basis.z
			var is_lo := aname.begins_with("WindowLower")
			var exp_y := 41.9656 if is_lo else 42.9344
			if is_lo:
				lower_y_sum += w.position.y
			else:
				upper_y_sum += w.position.y
			print("  %-13s %s  looks %s" % [aname, _v(w.position), _v(look)])
			_check(w.position.z < 0.0, "%s on -Z face" % aname)
			_check(absf(w.position.y - exp_y) < EPS, "%s y=%.4f" % [aname, exp_y])
			_check(look.dot(Vector3(w.position.x, 0, w.position.z).normalized()) > 0.999, "%s faces out" % aname)
	var pair_centre := ((upper_y_sum / 10.0) + (lower_y_sum / 10.0)) * 0.5
	print("  pair centre y = %.4f (expected 42.4500)" % pair_centre)
	_check(absf(pair_centre - 42.45) < EPS, "pair centre == 42.45")
	var rail_m := hls.get_node_or_null("ElevatorRailTop") as Marker3D
	_check(rail_m != null and rail_m.position.z > 0.0, "ElevatorRailTop stays at +Z")

	print("\n-- rest positions (get_foot_rest_position) --")
	for i in 4:
		var p: Vector3 = hls.get_foot_rest_position(i)
		var az := rad_to_deg(atan2(p.x, p.z))
		var low := _lowest_y(hls, i)
		print("  leg %d  %s  azimuth %7.2f deg  lowest pad vertex y=%.4f" % [i, _v(p), fposmod(az, 360.0), low])
		_check(absf(p.y) < EPS and absf(low) < EPS, "leg %d rests on y=0" % i)
	print("  all 4 rest positions at y=0: %s" % ("YES" if _fails == 0 else "see FAIL lines"))

	for i in [0, 3]:
		print("\n-- leg %d extension --" % i)
		var rest: Vector3 = hls.get_foot_rest_position(i)
		var leg_root: Node3D = hls.find_child("Leg%d_Root" % i, true, false)
		var foot: Node3D = leg_root.get_node("Leg%d_Foot" % i)
		var piston: Node3D = leg_root.get_node("Leg%d_Piston" % i)
		var piston_rest := piston.position
		var ball: Vector3 = _xf(hls, leg_root) * (foot.position + Vector3.UP * 0.45)
		var axis := (ball - _xf(hls, leg_root).origin).normalized()
		print("  strut axis (hip->ball) %s" % _v(axis))
		for e in [0.0, 1.25, 2.5]:
			hls.set_leg_extension(i, e)
			var p: Vector3 = hls.get_foot_position(i)
			var d := p - rest
			var up := _xf(hls, foot).basis.y.normalized()
			var tilt := rad_to_deg(up.angle_to(Vector3.UP))
			var off_axis := d.cross(axis).length()
			var low := _lowest_y(hls, i)
			var high_low := _contact_spread(hls, i)
			print("  ext %.2f  foot %s  moved %.4f m, off-axis %.5f m, dy %.4f, pad tilt %.4f deg, contact-face spread %.5f m, lowest y %.4f"
					% [e, _v(p), d.length(), off_axis, d.y, tilt, high_low, low])
			_check(absf(d.length() - e) < EPS and off_axis < EPS, "moved %.2f along axis" % e)
			_check(tilt < 0.01 and high_low < EPS, "pad level")
			_check(e == 0.0 or d.y < 0.0, "foot moved down")
			_check(absf((piston.position - piston_rest).length() - e) < EPS, "piston followed")
		hls.set_leg_extension(i, 0.0)

	print("\n-- clamping --")
	hls.set_leg_extension(1, -3.0)
	var lo: float = (hls.get_foot_position(1) - hls.get_foot_rest_position(1)).length()
	hls.set_leg_extension(1, 99.0)
	var hi: float = (hls.get_foot_position(1) - hls.get_foot_rest_position(1)).length()
	print("  set -3.0 -> %.3f m   set 99.0 -> %.3f m" % [lo, hi])
	_check(lo < EPS and absf(hi - 2.5) < EPS, "clamp 0..2.5")

	print("\n-- set_all_extensions --")
	var values := [0.0, 0.75, 1.5, 2.5]
	hls.set_all_extensions(values)
	for i in 4:
		var moved: float = (hls.get_foot_position(i) - hls.get_foot_rest_position(i)).length()
		print("  leg %d  asked %.2f  moved %.3f  foot %s" % [i, values[i], moved, _v(hls.get_foot_position(i))])
		_check(absf(moved - values[i]) < EPS, "leg %d set_all" % i)
	hls.set_all_extensions([0, 0, 0, 0])
	for i in 4:
		_check(hls.get_foot_position(i).distance_to(hls.get_foot_rest_position(i)) < EPS, "leg %d reset" % i)

	print("\n=== %s ===" % ("ALL CHECKS PASSED" if _fails == 0 else "%d CHECK(S) FAILED" % _fails))
	hls.free()
	quit(1 if _fails else 0)


func _check(ok: bool, what: String) -> void:
	if not ok:
		_fails += 1
		print("  FAIL: " + what)


func _v(v: Vector3) -> String:
	return "(%8.4f, %8.4f, %8.4f)" % [v.x, v.y, v.z]


func _tris(mesh: Mesh) -> int:
	var n := 0
	for s in mesh.get_surface_count():
		var a := mesh.surface_get_arrays(s)
		var idx = a[Mesh.ARRAY_INDEX]
		n += (idx.size() if idx != null and idx.size() > 0 else a[Mesh.ARRAY_VERTEX].size()) / 3
	return n


func _xf(top: Node3D, node: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var n: Node = node
	while n != top:
		t = (n as Node3D).transform * t
		n = n.get_parent()
	return t


# Real pad vertices in package space, so the test checks geometry, not just the API.
func _pad_vertices(hls: Node3D, i: int) -> PackedVector3Array:
	var foot := hls.find_child("Leg%d_Foot" % i, true, false) as MeshInstance3D
	var t := _xf(hls, foot)
	var out := PackedVector3Array()
	for s in foot.mesh.get_surface_count():
		for v: Vector3 in foot.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
			out.append(t * v)
	return out


func _lowest_y(hls: Node3D, i: int) -> float:
	var low := INF
	for v in _pad_vertices(hls, i):
		low = minf(low, v.y)
	return low


# Height spread of the vertices on the bottom face (0 = perfectly horizontal).
func _contact_spread(hls: Node3D, i: int) -> float:
	var low := _lowest_y(hls, i)
	var high := low
	for v in _pad_vertices(hls, i):
		if v.y < low + 0.05:
			high = maxf(high, v.y)
	return high - low
