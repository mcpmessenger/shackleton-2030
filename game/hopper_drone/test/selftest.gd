extends SceneTree
## Automated checks:
## godot --headless --fixed-fps 60 --path <project> -s res://hopper_drone/test/selftest.gd

var fails := 0
var d: Node3D
var log_landed: Array[float] = []
var counts := {"took_off": 0, "low": 0, "flameout": 0}
var pings: Array = []


func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func until(cond: Callable, max_s := 120.0) -> bool:
	for i in int(max_s * 60):
		if cond.call():
			return true
		await physics_frame
	return false


func climb(height: float) -> void:
	d.ignite()
	d.set_input(Vector2.ZERO, 0.25, 0.0)
	await until(func() -> bool: return d.get_altitude() >= height)
	d.set_input(Vector2.ZERO, 0.0, 0.0)
	await frames(180)


func drop(height: float) -> float:
	d.stow()
	d.deploy(Vector3.ZERO)
	await climb(height)
	log_landed.clear()
	d.cut_engine()
	d.set_input(Vector2.ZERO, 0.0, 0.0)
	await until(func() -> bool: return not d.is_airborne())
	return log_landed[-1] if log_landed else -1.0


func _initialize() -> void:
	d = (load("res://hopper_drone/hopper_drone.tscn") as PackedScene).instantiate()
	root.add_child(d)
	d.landed.connect(func(h: float) -> void: log_landed.append(h))
	d.took_off.connect(func() -> void: counts.took_off += 1)
	d.propellant_low.connect(func() -> void: counts.low += 1)
	d.flameout.connect(func() -> void: counts.flameout += 1)
	d.prospect_ping.connect(func(p: Vector3, ice: float) -> void: pings.append([p, ice]))
	run.call_deferred()


func run() -> void:
	await physics_frame
	d.set_ice_sampler(func(_p: Vector3) -> float: return 0.7)
	d.deploy(Vector3.ZERO)
	check(not d.is_airborne() and not d.is_crashed() and d.get_propellant() == 100.0, "deploy: landed, intact, full")
	await frames(185)
	check(pings.size() == 2 and is_equal_approx(pings[0][1], 0.7), "ping every 1.5 s while landed (%d in 3.1 s)" % pings.size())

	d.ignite()
	d.set_input(Vector2.ZERO, 1.0, 0.0)
	await frames(120)
	check(d.is_airborne() and counts.took_off == 1, "takeoff, took_off fired once")
	d.set_input(Vector2(0, -1), 0.0, 0.0)
	var max_tilt := 0.0
	for i in 240:
		await physics_frame
		max_tilt = maxf(max_tilt, rad_to_deg((d.get_node("Tilt") as Node3D).basis.y.angle_to(Vector3.UP)))
	check(max_tilt > 27.0 and max_tilt <= 28.1, "tilt limit %.1f deg" % max_tilt)
	check(d.get_velocity().z < -3.0, "forward input flies toward -Z (%.1f m/s)" % d.get_velocity().z)
	var speed: float = d.get_velocity().z
	d.set_input(Vector2.ZERO, 0.0, 0.0)
	await frames(180)
	check(d.get_velocity().z < speed * 0.85, "released stick coasts (%.1f m/s)" % d.get_velocity().z)
	var yaw0: float = d.rotation.y
	d.set_input(Vector2.ZERO, 0.0, 1.0)
	await frames(60)
	check(d.rotation.y > yaw0 + 0.9, "yaw")

	d.stow()
	check(not d.visible and not d.is_airborne(), "stow hides and resets")
	d.deploy(Vector3.ZERO)
	d.ignite()
	d.set_input(Vector2.ZERO, 1.0, 0.0)
	var top := 0.0
	for i in 1200:
		await physics_frame
		top = maxf(top, d.get_altitude())
	check(top > 55.0 and top <= 60.5, "soft ceiling, peak %.1f m" % top)

	d.stow()
	d.deploy(Vector3.ZERO)
	await climb(4.0)
	log_landed.clear()
	d.set_input(Vector2.ZERO, -0.4, 0.0)
	await until(func() -> bool: return not d.is_airborne())
	check(log_landed == [0.0] and not d.is_crashed(), "soft landing")
	var model: Node3D = d.get_node("Tilt/Model")
	check(is_equal_approx(model.position.y, -0.06), "legs compress 0.06 m")

	var h: float = await drop(3.0)
	check(h > 0.0 and h < 1.0 and not d.is_crashed(), "hard landing, hardness %.2f" % h)
	h = await drop(12.0)
	check(h == 1.0 and d.is_crashed(), "crash")
	await frames(60)
	var lean: float = rad_to_deg((d.get_node("Tilt") as Node3D).basis.y.angle_to(Vector3.UP))
	check(absf(lean - 25.0) < 0.5, "crashed craft tips %.1f deg" % lean)
	d.ignite()
	d.set_input(Vector2.ZERO, 1.0, 0.0)
	await frames(120)
	check(not d.is_airborne(), "controls locked after crash")
	d.stow()
	d.deploy(Vector3.ZERO)
	check(not d.is_crashed() and d.get_propellant() == 100.0, "stow + deploy clears crash")

	# burn rate at hover
	await climb(8.0)
	var p0: float = d.get_propellant()
	await frames(300)
	var rate: float = (p0 - d.get_propellant()) / 5.0
	check(absf(rate - 2.0) < 0.05, "hover burn %.2f /s" % rate)

	counts.low = 0
	counts.flameout = 0
	log_landed.clear()
	await until(func() -> bool: return counts.flameout > 0)
	check(counts.low == 1, "propellant_low once")
	check(counts.flameout == 1 and d.get_propellant() == 0.0, "flameout on empty tank")
	await until(func() -> bool: return not d.is_airborne())
	check(log_landed.size() == 1 and log_landed[0] >= 0.25, "flameout ends in hard landing (%s)" % str(log_landed))
	d.ignite()
	await frames(60)
	check(not d.is_airborne() and not d.is_engine_on(), "cannot ignite at 0")

	d.stow()
	d.deploy(Vector3(20, 0, 0))
	await climb(6.0)
	d.set_input(Vector2.ZERO, -0.4, 0.0)
	await until(func() -> bool: return not d.is_airborne())
	d.cut_engine()
	await frames(30)  # let the engine spool down
	var far: Array[Vector3] = [Vector3(27, 0, 0)]
	d.set_refill_points(far)
	var low: float = d.get_propellant()
	await frames(60)
	check(d.get_propellant() == low, "no refill at 7 m")
	var near: Array[Vector3] = [Vector3(25, 0, 0)]
	d.set_refill_points(near)
	await frames(30)
	check(absf(d.get_propellant() - low - 10.0) < 0.5, "refill 20 /s within 6 m (+%.1f in 0.5 s)" % (d.get_propellant() - low))

	d.set_terrain_sampler(func(p: Vector3) -> float: return 5.0 - p.z * 0.2)
	d.stow()
	d.deploy(Vector3.ZERO)
	check(is_equal_approx(d.global_position.y, 5.44), "terrain sampler: deploy sits on ground")
	await climb(1.5)
	d.set_input(Vector2(0, -1), 0.0, 0.0)
	var min_alt := 99.0
	for i in 600:
		await physics_frame
		min_alt = minf(min_alt, d.get_altitude())
	check(min_alt > -0.001, "never below terrain on a rising slope (min %.3f)" % min_alt)

	# the shipped test scene, driven by simulated keys
	d.queue_free()
	var scene: Node = (load("res://hopper_drone/test/test_flight.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await frames(5)
	var drone: Node3D = scene.get_node("Drone")
	await key(KEY_SPACE, true)
	await key(KEY_SPACE, false)
	await key(KEY_R, true)
	await frames(180)
	check(drone.is_airborne(), "test scene: SPACE + R takes off")
	await key(KEY_R, false)
	await key(KEY_W, true)
	await frames(180)
	await key(KEY_W, false)
	check(drone.global_position.z < -1.0, "test scene: W flies forward")
	check((scene.get_node("HUD/Readout") as Label).text.contains("PROPELLANT"), "test scene: readout")

	print("RESULT: %s (%d failed)" % ["OK" if fails == 0 else "FAILED", fails])
	quit(fails)


func key(code: Key, pressed: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = pressed
	Input.parse_input_event(e)
	await frames(2)
