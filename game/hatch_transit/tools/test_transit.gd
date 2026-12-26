extends SceneTree
## Headless end-to-end checks of the passage in the demo scene.
## Run: godot --headless --path <project> --fixed-fps 60 -s res://hatch_transit/tools/test_transit.gd

var demo: Node3D
var player: CharacterBody3D
var wall: Node
var floor_t: Node
var events: Array = []
var fails := 0


func _init() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		fails += 1


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _until(t: Node, state: String, limit := 1500) -> int:
	for i in limit:
		if t.State.keys()[t.state] == state:
			return i
		await physics_frame
	_check(false, "timed out waiting for %s, stuck in %s" % [state, t.State.keys()[t.state]])
	return limit


func _name(t: Node) -> String:
	return t.State.keys()[t.state]


func _put(pos: Vector3) -> void:
	player.global_position = pos
	player.velocity = Vector3.ZERO
	await _frames(20)


func _reset(pos: Vector3) -> void:
	Input.action_release("move_forward")
	await _put(Vector3(-1.8, 0, 3.5))
	await _until(wall, "IDLE")
	await _until(floor_t, "IDLE")
	await _put(pos)
	events.clear()


## Run one full passage, tracking jumps, camera and timing.
func _pass(t: Node, label: String, end: Vector3, ids: Array) -> void:
	print(label)
	var cam: Camera3D = player.camera
	var local_cam := cam.transform
	var yaw := player.basis
	_check(t.activate(), "activates")
	var last := player.global_position
	var worst := 0.0
	var frames := 0
	while _name(t) != "ARRIVED" and frames < 1500:
		await physics_frame
		frames += 1
		worst = maxf(worst, player.global_position.distance_to(last))
		last = player.global_position
	_check(_name(t) == "ARRIVED", "arrives (%.1f s)" % (frames / 60.0))
	_check(worst <= t.glide_speed / 60.0 * 1.05, "no jump, peak %.2f m/s" % (worst * 60.0))
	_check(cam.transform == local_cam and player.basis == yaw, "view untouched")
	_check(player.global_position.distance_to(end) < 0.05, "ends at %s (got %s)" % [end, player.global_position])
	var expect := ["started %s %s" % ids, "door_servo"]
	if t.hold_seconds > 0:
		expect.append("cycle")
	expect.append_array(["door_servo", "seal", "completed " + ids[1], "arrive"])
	_check(events == expect, "event order %s" % str(events))
	_check(t._hatch.get_open_amount() == 0.0 and not player.carried, "sealed, player free")


func _run() -> void:
	demo = load("res://hatch_transit/hatch_transit_demo.tscn").instantiate()
	root.add_child(demo)
	await _frames(5)
	player = demo.get_node("Player")
	wall = demo.get_node("WallHatch/Transit")
	floor_t = demo.get_node("FloorHatch/Transit")
	for t in [wall, floor_t]:
		t.cue.connect(func(n: String) -> void: events.append(n))
		t.transit_started.connect(func(a: String, b: String) -> void: events.append("started %s %s" % [a, b]))
		t.transit_completed.connect(func(b: String) -> void: events.append("completed " + b))

	await _reset(Vector3(0, 0, 0.8))
	await _pass(wall, "wall forward", Vector3(0, 0, -0.8), ["flight_deck", "crew_deck"])
	events.clear()
	await _pass(wall, "wall return", Vector3(0, 0, 0.8), ["crew_deck", "flight_deck"])
	await _reset(Vector3(0.8, 0, 0.5))
	await _pass(wall, "wall from beside the handle side", Vector3(0, 0, -0.8), ["flight_deck", "crew_deck"])

	await _reset(Vector3(-0.2, 0, -1.9))
	await _pass(floor_t, "floor down", Vector3(-0.2, -2.6, -3.7), ["crew_deck", "airlock"])
	events.clear()
	await _pass(floor_t, "floor up", Vector3(-0.2, 0, -1.9), ["airlock", "crew_deck"])

	for frac in [1, 40, 90, 150]:
		print("wall cancel %d frames into glide, then resume" % frac)
		await _reset(Vector3(0, 0, 0.8))
		wall.activate()
		await _until(wall, "GLIDING")
		await _frames(frac)
		Input.action_press("move_back")
		await _frames(1)
		var at := player.global_position
		_check(_name(wall) == "OPEN_IDLE" and not player.carried, "free within one step at z=%.2f" % at.z)
		Input.action_release("move_back")
		await _frames(90)
		_check(wall._hatch.get_open_amount() == 1.0, "door stays open")
		_check(wall.activate(), "can resume")
		await _until(wall, "ARRIVED")
		_check(player.global_position.distance_to(Vector3(0, 0, -0.8)) < 0.05, "resume continues forward")

	for frac in [1, 120, 250, 400]:
		print("floor cancel %d frames into glide" % frac)
		await _reset(Vector3(-0.2, 0, -1.9))
		floor_t.activate()
		await _until(floor_t, "GLIDING")
		await _frames(frac)
		Input.action_press("move_left")
		await _frames(2)
		Input.action_release("move_left")
		_check(not player.carried, "free at %s" % player.global_position)
		await _frames(150)
		var p := player.global_position
		_check(p.y > -2.65 and (absf(p.y) < 0.05 or absf(p.y + 2.6) < 0.05), "settles on a floor y=%.2f" % p.y)
		_check(floor_t.activate(), "can resume")
		await _until(floor_t, "ARRIVED")
		_check(player.global_position.distance_to(Vector3(-0.2, -2.6, -3.7)) < 0.05, "reaches the lower room")

	for stage in [["OPENING", 20], ["HOLD", 30]]:
		print("walk away during " + stage[0])
		await _reset(Vector3(-0.2, 0, -1.6))
		floor_t.activate()
		await _until(floor_t, stage[0])
		await _frames(stage[1])
		player.global_position = Vector3(-1.8, 0, -1.0)
		await _until(floor_t, "IDLE")
		_check(floor_t._hatch.get_open_amount() == 0.0 and not ("completed airlock" in events), "closes, no completion")

	print("return while the door is closing")
	await _reset(Vector3(0, 0, 0.8))
	wall.activate()
	await _frames(40)
	await _put(Vector3(-1.8, 0, 3.0))
	await _put(Vector3(0, 0, 0.6))
	await _frames(90)
	_check(_name(wall) == "OPEN_IDLE" and wall._hatch.get_open_amount() == 1.0, "reopens")

	print("step back into the doorway as it seals")
	await _reset(Vector3(0, 0, 0.8))
	wall.activate()
	await _until(wall, "SEALING")
	await _frames(20)
	player.global_position = Vector3(0, 0, -0.15)
	await _frames(200)
	_check(wall._hatch.get_open_amount() == 1.0 and not ("completed crew_deck" in events), "interlock holds door open")
	player.global_position = Vector3(0, 0, -0.8)
	await _until(wall, "ARRIVED")
	_check("completed crew_deck" in events, "completes once clear")

	print("movement held during activation")
	await _reset(Vector3(0, 0, 0.9))
	Input.action_press("move_forward")
	player.set_physics_process(false)
	wall.activate()
	await _frames(100)
	_check(_name(wall) == "OPEN_IDLE" and not player.carried, "never carries against input")
	Input.action_release("move_forward")
	player.set_physics_process(true)

	print("controller removed mid-glide")
	await _reset(Vector3(0, 0, 0.8))
	wall.activate()
	await _until(wall, "GLIDING")
	await _frames(30)
	wall.get_parent().remove_child(wall)
	_check(not player.carried and not player.has_meta("hatch_carrier"), "player released")
	wall.free()

	print("%d failure(s)" % fails)
	quit(1 if fails else 0)
