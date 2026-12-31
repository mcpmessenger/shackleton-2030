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
	if v3:
		_motion()
	if not v3:
		FileAccess.open("res://baseline.json", FileAccess.WRITE).store_string(JSON.stringify(rec))
	print("CHECKS ", n, " FAILED ", fails)
	quit()


# ------------------------------------------------------------ motion + visor

const DT := 1.0 / 60.0

func bone_pos(a: Node, n: String) -> Vector3:
	var sk: Skeleton3D = a.get_node("Skeleton")
	return (sk.transform * sk.get_bone_global_pose(sk.find_bone(n))).origin

func rots(a: Node) -> Array:
	var sk: Skeleton3D = a.get_node("Skeleton")
	var out: Array = []
	for i in sk.get_bone_count():
		out.append(sk.get_bone_pose_rotation(i))
	return out

func biggest(p: Array, q: Array) -> float:
	var m := 0.0
	for i in p.size():
		m = maxf(m, rad_to_deg(p[i].angle_to(q[i])))
	return m

## Walk (and optionally turn) the root exactly as a game would, one frame.
func advance(a: Node3D, speed: float, yaw_rate := 0.0) -> void:
	a.rotation.y += yaw_rate * DT
	a.position += -a.global_transform.basis.z * speed * DT
	a.set_locomotion(speed)
	a._process(DT)

## World positions of the heel and toe corners of one boot's sole.
func sole(a: Node3D, side: String) -> Array:
	var sk: Skeleton3D = a.get_node("Skeleton")
	var t := a.global_transform * sk.transform * sk.get_bone_global_pose(sk.find_bone("boot_" + side))
	return [t * Vector3(0, -0.10, 0.10), t * Vector3(0, -0.10, -0.19)]

func gait_run(speed: float, seconds: float, yaw_rate := 0.0) -> Dictionary:
	var a: Node3D = make("stand")
	var hip := {"l": [], "r": []}
	var prev := {}
	var out := {"skate": 0.0, "low": 9.0, "back_knee": 0.0, "flight": 0, "lean": 0.0, "hip": hip, "bob": [9.0, -9.0]}
	for f in int(seconds / DT):
		advance(a, speed, yaw_rate)
		var sk: Skeleton3D = a.get_node("Skeleton")
		var grounded := 0
		for side in ["l", "r"]:
			var h := bone_pos(a, "thigh_" + side)
			var k := bone_pos(a, "shin_" + side)
			var n := bone_pos(a, "boot_" + side)
			hip[side].append(atan2(-(k.z - h.z), -(k.y - h.y)))
			var thigh := sk.get_bone_global_pose(sk.find_bone("thigh_" + side)).basis
			out.back_knee = maxf(out.back_knee, -(thigh.inverse() * (n - k).normalized()).z)
			var pts := sole(a, side)
			out.low = minf(out.low, minf(pts[0].y, pts[1].y))
			var down: bool = minf(pts[0].y, pts[1].y) < 0.0015
			if down: grounded += 1
			if prev.has(side) and f > 40:
				var best := 9.0
				for i in 2:
					if pts[i].y < 0.0015 and prev[side][i].y < 0.0015:
						best = minf(best, Vector2(pts[i].x - prev[side][i].x, pts[i].z - prev[side][i].z).length())
				if best < 9.0: out.skate = maxf(out.skate, best)
			prev[side] = pts
		if grounded == 0: out.flight += 1
		var y := bone_pos(a, "hips").y
		if f > 40: out.bob = [minf(out.bob[0], y), maxf(out.bob[1], y)]
		out.lean = (sk.get_bone_global_pose(1).basis.y).x
	a.free()
	return out

## Amplitude and phase of one frequency in a sampled signal.
func tone(sig: Array, freq: float, from: int) -> Vector2:
	var mean := 0.0
	for i in range(from, sig.size()): mean += sig[i]
	mean /= sig.size() - from
	var c := 0.0; var q := 0.0
	for i in range(from, sig.size()):
		c += (sig[i] - mean) * cos(TAU * freq * i * DT)
		q += (sig[i] - mean) * sin(TAU * freq * i * DT)
	return Vector2(c, q) * 2.0 / (sig.size() - from)

func _motion() -> void:
	var SC = load(dir + "/scripts/astronaut.gd")
	# cycle frequency and phase, 3 s at 1.2 m/s
	var g := gait_run(1.2, 3.0)
	var expect: float = 1.2 / SC.stride_length(1.2)
	var l: Array = g.hip.l
	var mean := 0.0
	for x in l: mean += x
	mean /= l.size()
	var ups: Array = []
	for i in range(20, l.size()):
		if l[i - 1] < mean and l[i] >= mean: ups.append(i)
	var measured: float = 1.0 / ((ups[-1] - ups[0]) / float(ups.size() - 1) * DT) if ups.size() > 1 else 0.0
	var long := gait_run(1.2, 12.0)
	var tl := tone(long.hip.l, expect, 60)
	var tr := tone(long.hip.r, expect, 60)
	var offset := absf(angle_difference(tl.angle(), tr.angle()))
	var swing: float = rad_to_deg(l.max() - l.min())
	print("gait 1.2 m/s: stride %.2f m, expected %.3f Hz, measured %.3f Hz, L/R offset %.3f rad, hip swing %.1f deg" % [SC.stride_length(1.2), expect, measured, offset, swing])
	ok(swing > 20.0, "hips oscillate %f" % swing)
	ok(absf(offset - PI) < 0.3, "legs anti-phase %f" % offset)
	ok(absf(measured - expect) / expect < 0.1, "cycle frequency matches speed/stride")
	for v in [0.3, 0.7, 1.2, 2.0, 2.5]:
		var r := gait_run(v, 5.0)
		print("  %.1f m/s: skate %.2f mm/frame, lowest sole %.1f mm, flight frames %d, hip height %.3f..%.3f" % [v, r.skate * 1000.0, r.low * 1000.0, r.flight, r.bob[0], r.bob[1]])
		ok(r.back_knee < 0.01, "knees never bend backwards at %.1f (%f)" % [v, r.back_knee])
		ok(r.skate < 0.002, "no foot skating at %.1f (%f)" % [v, r.skate])
		ok(r.low > -0.003, "soles stay above ground at %.1f (%f)" % [v, r.low])
		ok((r.flight > 0) == (v >= 0.7), "flight phase only when loping (%.1f: %d)" % [v, r.flight])
	var lt := gait_run(1.2, 4.0, 0.5)
	var rt := gait_run(1.2, 4.0, -0.5)
	print("  turning: skate %.2f mm/frame, lean left %.3f, right %.3f" % [lt.skate * 1000.0, lt.lean, rt.lean])
	ok(lt.lean < -0.02 and rt.lean > 0.02, "torso leans into the turn")
	ok(lt.skate < 0.003 and rt.skate < 0.003, "no skating while turning %f %f" % [lt.skate, rt.skate])
	ok(lt.back_knee < 0.01 and rt.back_knee < 0.01, "knees forward while turning")

	# blends, stopped at several points in the cycle
	var stand: Node3D = make("stand")
	var rest := rots(stand)
	var worst_walk := 0.0; var worst_stop := 0.0; var worst_start := 0.0; var worst_left := 0.0; var worst_resume := 0.0
	for stop_at in [50, 67, 83, 101, 119]:
		var a: Node3D = make("stand")
		var last := rots(a)
		for f in stop_at:
			advance(a, 1.2)
			var now := rots(a)
			if f < 20: worst_start = maxf(worst_start, biggest(last, now))
			else: worst_walk = maxf(worst_walk, biggest(last, now))
			last = now
		for f in 30:
			advance(a, 0.0)
			var now := rots(a)
			worst_stop = maxf(worst_stop, biggest(last, now))
			last = now
		worst_left = maxf(worst_left, biggest(last, rest))
		# stop again, resume half way through the settle
		for f in 40: advance(a, 1.2)
		for f in 7: advance(a, 0.0)
		last = rots(a)
		for f in 20:
			advance(a, 1.2)
			var now := rots(a)
			worst_resume = maxf(worst_resume, biggest(last, now))
			last = now
		a.free()
	print("joint deg/frame at 60 fps: walking %.1f, starting %.1f, stopping %.1f, resuming %.1f; off stand after 0.5 s %.2f deg" % [worst_walk, worst_start, worst_stop, worst_resume, worst_left])
	ok(worst_left < 1.0, "back to idle within 0.5 s")
	ok(worst_stop < 12.0, "no snapping when stopping")
	ok(worst_start < 12.0, "no snapping when starting")
	ok(worst_resume < 12.0, "no snapping when resuming")
	stand.free()

	# contract
	var c: Node3D = make("seated_hls")
	var got: Array = []
	c.pose_changed.connect(func(p): got.append(p))
	c.set_locomotion(0.0); c._process(DT)
	ok(c.get_pose() == "seated_hls" and got.is_empty(), "zero speed leaves the pose alone")
	for f in 30: advance(c, 1.2)
	ok(c.get_pose() == "stand" and got == ["stand"], "walking from a seat switches to stand, one signal")
	ok(not c.get_node("Skeleton/Harness").visible, "harness hidden while walking")
	c.set_pose("float")
	for f in 30: c._process(DT)
	ok(c.get_pose() == "float" and got == ["stand", "float"], "manual pose wins")
	c.set_locomotion(1.2)
	for f in 30: advance(c, 1.2)
	ok(c.get_pose() == "stand" and got.size() == 3, "locomotion resumes")
	c.idle_enabled = false
	c.set_pose("stand")
	var still: Node3D = make("stand")
	ok(biggest(rots(c), rots(still)) < 0.1 and got.size() == 3, "set_pose(stand) mid-walk snaps to stand, no signal")
	for f in 30: c._process(DT)
	ok(biggest(rots(c), rots(still)) < 0.5, "stays put until set_locomotion")
	c.idle_enabled = true
	c.position = Vector3.ZERO; c.rotation = Vector3.ZERO
	for f in 90:
		c.set_look_target(c.global_position + Vector3(-2, 1.6, -2.0))
		advance(c, 1.2)
	var fwd: Vector3 = -c.get_node("EyePoint").global_transform.basis.z
	ok(absf(rad_to_deg(atan2(-fwd.x, -fwd.z)) - 45.0) < 6.0, "head look works while walking %f" % rad_to_deg(atan2(-fwd.x, -fwd.z)))
	c.set_accent(Color.GREEN)
	ok(c.get_node("Skeleton/Body").get_surface_override_material(2).albedo_color == Color.GREEN, "accent while walking")
	c.clear_look_target()

	# visor wiring (what it actually reflects is checked by eye in demo/)
	var probe: ReflectionProbe = c.get_node("VisorProbe")
	var body: MeshInstance3D = c.get_node("Skeleton/Body")
	ok(probe.get_parent() == c and probe.reflection_mask == body.layers, "probe rides on the figure, lights only it")
	ok(probe.cull_mask & body.layers == 0 and probe.cull_mask & 1 == 1, "probe skips its own suit, sees the world")
	ok(still.get_node("Skeleton/Body").layers != body.layers, "each figure has its own layer")
	c.rotation.y = 1.2; c._process(0.2)
	var eye: Vector3 = c.get_node("EyePoint").global_position
	ok(probe.global_position.distance_to(eye) < 0.2, "probe stays at the head")
	c.visor_reflections = false
	ok(not probe.visible, "reflections can be switched off")
	var code: String = body.get_surface_override_material(1).shader.code
	ok(not code.contains("EMISSION"), "no painted reflection in the visor shader")
	c.free(); still.free()
