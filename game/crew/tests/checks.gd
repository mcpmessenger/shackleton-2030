# Run from a scratch Godot project with this package at res://crew and baseline.json at res://
#   godot --headless --path . --import && godot --headless --path . -s checks.gd
extends SceneTree
var n := 0
var fails := 0
var v2: Dictionary
var dir := "res://crew"
func ok(c: bool, what: String) -> void:
	n += 1
	if not c:
		fails += 1
		print("FAIL ", what)

func _init() -> void:
	_run.call_deferred()

func skinned(a: Node, mi_name: String, surf: int) -> PackedVector3Array:
	var sk: Skeleton3D = a.get_node("Skeleton")
	var mi: MeshInstance3D = sk.get_node(mi_name)
	var ar := mi.mesh.surface_get_arrays(surf)
	var v: PackedVector3Array = ar[Mesh.ARRAY_VERTEX]
	var b: PackedInt32Array = ar[Mesh.ARRAY_BONES]
	var w: PackedFloat32Array = ar[Mesh.ARRAY_WEIGHTS]
	var m: Array[Transform3D] = []
	for i in sk.get_bone_count():
		m.append(sk.transform * sk.get_bone_global_pose(i) * mi.skin.get_bind_pose(i))
	var out := PackedVector3Array()
	out.resize(v.size())
	for i in v.size():
		var p := Vector3.ZERO
		for k in 4:
			if w[i * 4 + k] > 0.0:
				p += (m[b[i * 4 + k]] * v[i]) * w[i * 4 + k]
		out[i] = p
	return out

func aabb_of(a: Node) -> AABB:
	var box := AABB()
	var first := true
	for mi in a.get_node("Skeleton").get_children():
		if not mi.visible: continue
		for s in mi.mesh.get_surface_count():
			for p in skinned(a, mi.name, s):
				if first:
					box = AABB(p, Vector3.ZERO); first = false
				box = box.expand(p)
	return box

func tris(a: Node) -> int:
	var t := 0
	for mi in a.get_node("Skeleton").get_children():
		if not mi.visible: continue
		for s in mi.mesh.get_surface_count():
			t += mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX].size() / 3
	return t

func foot_min(a: Node, side: String) -> float:
	var sk: Skeleton3D = a.get_node("Skeleton")
	var bone := sk.find_bone("boot_" + side)
	var mi: MeshInstance3D = sk.get_node("Body")
	var low := 9.0
	for s in mi.mesh.get_surface_count():
		var b: PackedInt32Array = mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_BONES]
		var p := skinned(a, "Body", s)
		for i in p.size():
			if b[i * 4] == bone: low = minf(low, p[i].y)
	return low

func part(a: Node, parts: Dictionary, name: String) -> PackedVector3Array:
	var out := PackedVector3Array()
	for r in parts[name]:
		out.append_array(skinned(a, "Body", r[0]).slice(r[1], r[2]))
	return out

func make(pose: String, idle := false) -> Node:
	var a = load(dir + "/astronaut.tscn").instantiate()
	a.idle_enabled = idle
	root.add_child(a)
	a.set_pose(pose)
	return a

func _run() -> void:
	var v3: bool = not OS.get_cmdline_user_args().has("baseline")
	if not v3: dir = "res://v2"
	else: v2 = JSON.parse_string(FileAccess.get_file_as_string("res://baseline.json"))
	var rec := {}
	var SM = load(dir + "/scripts/suit_mesh.gd")
	var shared: Dictionary = SM.get_shared()
	for pose in ["seated_orion", "seated_hls", "float", "stand"]:
		var a = make(pose)
		await process_frame
		await process_frame
		var seated: bool = pose.begins_with("seated")
		var box := aabb_of(a)
		var eye: Vector3 = a.get_node("EyePoint").position
		var chest: Vector3 = a.get_node("ChestPoint").position
		var t := tris(a)
		rec[pose] = {"tris": t, "eye": [eye.x, eye.y, eye.z], "chest": [chest.x, chest.y, chest.z],
			"min": [box.position.x, box.position.y, box.position.z], "max": [box.end.x, box.end.y, box.end.z]}
		print(pose, " tris=", t, " min=", box.position, " max=", box.end)
		ok(t <= 25000, pose + " triangle cap")
		ok(a.get_node("Skeleton/Harness").visible == seated, pose + " harness visibility")
		ok(a.get_pose() == pose, pose + " get_pose")
		if seated:
			ok(absf(eye.y - 1.16) < 0.0005, pose + " eye height")
			ok(box.size.x < 0.68, pose + " seated width %f" % box.size.x)
			ok(absf(minf(foot_min(a, "l"), foot_min(a, "r")) - 0.09) < 0.004, pose + " foot plate %f" % foot_min(a, "l"))
		if pose == "stand":
			ok(absf(foot_min(a, "l")) < 0.002, "left sole on floor %f" % foot_min(a, "l"))
			ok(absf(foot_min(a, "r")) < 0.002, "right sole on floor")
		if pose == "float":
			ok(box.position.y >= -0.0005, "float above origin %f" % box.position.y)
		if v3:
			var base: Dictionary = v2[pose]
			for k in 3:
				ok(absf([eye.x, eye.y, eye.z][k] - base.eye[k]) < 1e-5, pose + " EyePoint same as v2 axis %d" % k)
				ok(absf([chest.x, chest.y, chest.z][k] - base.chest[k]) < 1e-5, pose + " ChestPoint same as v2 axis %d" % k)
			ok(box.end.z <= base.max[2] + 0.0005, pose + " figure no deeper than v2 (%f vs %f)" % [box.end.z, base.max[2]])
			var pack := part(a, shared.parts, "backpack")
			var far := -9.0
			var top := -9.0
			var wide := 0.0
			for p in pack:
				far = maxf(far, p.z); top = maxf(top, p.y); wide = maxf(wide, absf(p.x))
			var chest_t: Transform3D = a.get_node("Skeleton").get_bone_global_pose(1)
			var local_far := -9.0
			for p in pack: local_far = maxf(local_far, (chest_t.affine_inverse() * p).z)
			ok(local_far <= 0.3281, pose + " backpack behind v2 rear plane %f" % local_far)
			if seated:
				var lim: float = base.max[2] + 0.00001  # v2 measured; the spec rounds it to 0.52 / 0.44
				print("  backpack z=%.4f (fence %.2f)  chest-space z=%.4f  top=%.3f half-width=%.3f" % [far, lim, local_far, top, wide])
				ok(far <= lim, pose + " backpack depth fence %f" % far)
				ok(top <= box.end.y - 0.001, pose + " antenna below helmet top")
				var teth := part(a, shared.parts, "tether")
				var lo := 9.0; var back := -9.0; var out := 0.0; var inner := 9.0
				for p in teth:
					lo = minf(lo, p.y); back = maxf(back, p.z); out = maxf(out, -p.x); inner = minf(inner, -p.x)
				print("  tether lowest y=%.3f rearmost z=%.3f outermost=%.3f" % [lo, back, out])
				ok(lo >= 0.55 + 0.005, pose + " tether above seat pan %f" % lo)
				ok(back <= 0.19, pose + " tether clear of seat back %f" % back)
				ok(out <= 0.27, pose + " tether inside side silhouette %f" % out)
				var sk: Skeleton3D = a.get_node("Skeleton")
				var at := func(bn: String) -> Vector3: return sk.get_bone_global_pose(sk.find_bone(bn)).origin
				var gaps := {}
				for seg in [["uparm_l", "forearm_l", 0.082], ["forearm_l", "hand_l", 0.074], ["thigh_l", "shin_l", 0.0]]:
					var p0: Vector3 = at.call(seg[0]); var p1: Vector3 = at.call(seg[1])
					var g := 9.0
					for p in teth:
						var u := clampf((p - p0).dot(p1 - p0) / (p1 - p0).length_squared(), 0.0, 1.0)
						var d := p.distance_to(p0 + (p1 - p0) * u)
						g = minf(g, d - (seg[2] if seg[2] > 0.0 else 0.0))
					gaps[seg[0]] = g
				print("  tether gaps: upper arm %.3f forearm %.3f ; thigh axis distance %.3f" % [gaps.uparm_l, gaps.forearm_l, gaps.thigh_l])
				ok(gaps.uparm_l > 0.0 and gaps.forearm_l > 0.0, pose + " tether clear of left arm")
		a.free()
	# posing before add_child / detached / hidden
	var a = load(dir + "/astronaut.tscn").instantiate()
	var got: Array = []
	a.pose_changed.connect(func(p): got.append(p))
	a.set_pose("seated_hls")
	root.add_child(a)
	ok(a.get_pose() == "seated_hls" and absf(a.get_node("EyePoint").position.y - 1.16) < 0.01, "set_pose before add_child")
	ok(got == ["seated_hls"], "signal once")
	a.set_pose("seated_hls"); a.set_pose("nonsense")
	ok(got.size() == 1, "no signal for same/unknown")
	root.remove_child(a)
	a.set_pose("stand"); root.add_child(a)
	await process_frame
	ok(a.get_pose() == "stand" and absf(a.get_node("EyePoint").position.y - 1.67) < 0.02, "set_pose while detached")
	a.visible = false; a.set_pose("float"); a.visible = true
	ok(a.get_pose() == "float", "set_pose while hidden")
	var b = make("stand")
	b.set_accent(Color.BLUE)
	var am: MeshInstance3D = a.get_node("Skeleton/Body")
	var bm: MeshInstance3D = b.get_node("Skeleton/Body")
	ok(am.get_surface_override_material(2).albedo_color != Color.BLUE and b.accent_color == Color.BLUE, "accent per instance")
	ok(am.mesh == bm.mesh, "mesh shared")
	var mats := {}
	for mi in [bm, b.get_node("Skeleton/Harness")]:
		for s in mi.mesh.get_surface_count(): mats[mi.get_surface_override_material(s)] = true
	ok(mats.size() <= 5, "materials %d" % mats.size())
	print("materials=", mats.size(), " body surfaces=", bm.mesh.get_surface_count())
	ok(b.find_children("*", "SubViewport", true, false).is_empty(), "no SubViewports")
	a.free(); b.free()
	# head look
	var h = make("stand")
	var sk: Skeleton3D = h.get_node("Skeleton")
	var yaw_pitch := func() -> Vector2:
		var f: Vector3 = -h.get_node("EyePoint").global_transform.basis.z
		var l: Vector3 = h.global_transform.basis.inverse() * f
		return Vector2(rad_to_deg(atan2(-l.x, -l.z)), rad_to_deg(asin(l.y)))
	var look := func(local: Vector3, frames := 240) -> Vector2:
		h.set_look_target(h.global_transform * local)
		for i in frames: h._process(1.0 / 60.0)
		return yaw_pitch.call()
	var r: Vector2 = look.call(Vector3(0, 1.67, -3))
	ok(r.length() < 1.0, "look forward")
	r = look.call(Vector3(-2, 1.67, -2)); ok(absf(r.x - 45) < 2, "look left")
	r = look.call(Vector3(3, 1.67, 0.1)); ok(absf(r.x + 60) < 1, "right clamp")
	r = look.call(Vector3(0, 8, -1)); ok(absf(r.y - 25) < 1, "up clamp")
	r = look.call(Vector3(0, -5, -1)); ok(absf(r.y + 25) < 1, "down clamp")
	h.position = Vector3(3, 1, -2); h.rotation.y = 1.3
	r = look.call(Vector3(-2, 1.67, -2)); ok(absf(r.x - 45) < 2, "look when moved and rotated")
	look.call(Vector3(-2, 1.67, 0.5))
	var side := signf(yaw_pitch.call().x)
	var flips := 0
	for i in 20:
		r = look.call(Vector3(0.05 if i % 2 == 0 else -0.05, 1.67, 3), 5)
		if signf(r.x) != side: flips += 1
	ok(flips == 0, "behind: no flip-flop")
	h.clear_look_target(); h._process(1.0 / 60.0)
	ok(absf(yaw_pitch.call().x) > 20, "easing")
	for i in 240: h._process(1.0 / 60.0)
	ok(yaw_pitch.call().length() < 1.0, "clear")
	h.free()
	for pose in ["stand", "seated_orion", "float"]:
		var i = make(pose, true)
		var lo := 9.0; var hi := -9.0
		for f in 600:
			i._process(1.0 / 60.0)
			var y: float = i.get_node("ChestPoint").position.y
			lo = minf(lo, y); hi = maxf(hi, y)
		ok(hi - lo > 0.002 and hi - lo < 0.08, pose + " idle small")
		if pose == "stand": ok(absf(foot_min(i, "l")) < 0.002, "stand sole flat during idle")
		i.free()
	if not v3:
		FileAccess.open("res://baseline.json", FileAccess.WRITE).store_string(JSON.stringify(rec))
	print("CHECKS ", n, " FAILED ", fails)
	quit()
