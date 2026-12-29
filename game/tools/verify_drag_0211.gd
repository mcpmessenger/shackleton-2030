extends SceneTree

var _main: Node = null

func _initialize() -> void:
	var main_sc := load("res://main.tscn") as PackedScene
	_main = main_sc.instantiate()
	root.add_child(_main)
	call_deferred("_run")


func _step(n: int = 1) -> void:
	for _i in range(n):
		await process_frame


func _send_ev(ev: InputEvent, sf: Node) -> void:
	_main.call("_input", ev)
	sf.call("_input", ev)


func _run() -> void:
	await _step(3)
	_main.call("_enter_mode", "cabin", true)
	await _step(4)
	var sf: Node = _main.get("active_scene")
	sf.call("_complete_wakeup")
	sf.set("_flight_stage", 0) # LANDED
	sf.call("unbuckle_cabin_seat")
	await _step(3)

	# Scenario A: 12-step drag (~240 px)
	var mb_d := InputEventMouseButton.new()
	mb_d.button_index = MOUSE_BUTTON_LEFT; mb_d.pressed = true; mb_d.position = Vector2(500, 300)
	_send_ev(mb_d, sf)
	await _step(1)
	for i in range(1, 13):
		var mm := InputEventMouseMotion.new()
		mm.position = Vector2(500, 300 + i * 20)
		mm.relative = Vector2(0, 20)
		mm.button_mask = MOUSE_BUTTON_MASK_LEFT
		_send_ev(mm, sf)
		await _step(1)
	var mb_u := InputEventMouseButton.new()
	mb_u.button_index = MOUSE_BUTTON_LEFT; mb_u.pressed = false; mb_u.position = Vector2(500, 540)
	_send_ev(mb_u, sf)
	await _step(2)

	# Scenario B: Relative-only drag (cursor warped/locked at (500, 300), 12 x 20px relative)
	var mb_d2 := InputEventMouseButton.new()
	mb_d2.button_index = MOUSE_BUTTON_LEFT; mb_d2.pressed = true; mb_d2.position = Vector2(500, 300)
	_send_ev(mb_d2, sf)
	await _step(1)
	for i in range(12):
		var mm2 := InputEventMouseMotion.new()
		mm2.position = Vector2(500, 300)
		mm2.relative = Vector2(0, 20)
		mm2.button_mask = MOUSE_BUTTON_MASK_LEFT
		_send_ev(mm2, sf)
		await _step(1)
	var mb_u2 := InputEventMouseButton.new()
	mb_u2.button_index = MOUSE_BUTTON_LEFT; mb_u2.pressed = false; mb_u2.position = Vector2(500, 300)
	_send_ev(mb_u2, sf)
	await _step(2)

	# Scenario C: Dual MouseButton + ScreenTouch mid-drag
	var mb_d3 := InputEventMouseButton.new()
	mb_d3.button_index = MOUSE_BUTTON_LEFT; mb_d3.pressed = true; mb_d3.position = Vector2(500, 300)
	_send_ev(mb_d3, sf)
	await _step(1)
	var mm3 := InputEventMouseMotion.new()
	mm3.position = Vector2(500, 480); mm3.relative = Vector2(0, 180); mm3.button_mask = MOUSE_BUTTON_MASK_LEFT
	_send_ev(mm3, sf)
	await _step(1)
	var st_dup := InputEventScreenTouch.new()
	st_dup.index = 0; st_dup.pressed = true; st_dup.position = Vector2(500, 480)
	_send_ev(st_dup, sf)
	await _step(1)
	var mb_u3 := InputEventMouseButton.new()
	mb_u3.button_index = MOUSE_BUTTON_LEFT; mb_u3.pressed = false; mb_u3.position = Vector2(500, 480)
	_send_ev(mb_u3, sf)
	await _step(2)

	# Scenario D: Clean tap (3 px travel)
	var mb_d4 := InputEventMouseButton.new()
	mb_d4.button_index = MOUSE_BUTTON_LEFT; mb_d4.pressed = true; mb_d4.position = Vector2(640, 400)
	_send_ev(mb_d4, sf)
	await _step(1)
	var mm4 := InputEventMouseMotion.new()
	mm4.position = Vector2(643, 400); mm4.relative = Vector2(3, 0); mm4.button_mask = MOUSE_BUTTON_MASK_LEFT
	_send_ev(mm4, sf)
	await _step(1)
	var mb_u4 := InputEventMouseButton.new()
	mb_u4.button_index = MOUSE_BUTTON_LEFT; mb_u4.pressed = false; mb_u4.position = Vector2(643, 400)
	_send_ev(mb_u4, sf)
	await _step(2)

	quit(0)
