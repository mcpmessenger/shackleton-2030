extends SceneTree

func _initialize() -> void:
	var main_sc := load("res://main.tscn") as PackedScene
	var main: Node = main_sc.instantiate()
	root.add_child(main)
	call_deferred("_run", main)


func _run(main: Node) -> void:
	for _i in range(3): await process_frame
	main.call("_enter_mode", "descent", false)
	for _i in range(5): await process_frame
	var ds: Node = main.get("active_scene")
	var cam: Camera3D = main.get("menu_cam")
	print("[CHECK] initial cam_basis=%s look_yaw=%.2f look_pitch=%.2f" % [str(cam.global_basis.z), float(ds.get("look_yaw")), float(ds.get("look_pitch"))])

	# Drag right/down
	var mb_d := InputEventMouseButton.new()
	mb_d.button_index = MOUSE_BUTTON_LEFT; mb_d.pressed = true; mb_d.position = Vector2(500, 300)
	main.call("_input", mb_d); ds.call("_input", mb_d)
	await process_frame
	for i in range(1, 10):
		var mm := InputEventMouseMotion.new()
		mm.position = Vector2(500 + i * 20, 300 + i * 10); mm.relative = Vector2(20, 10); mm.button_mask = MOUSE_BUTTON_MASK_LEFT
		main.call("_input", mm); ds.call("_input", mm)
		await process_frame
	var mb_u := InputEventMouseButton.new()
	mb_u.button_index = MOUSE_BUTTON_LEFT; mb_u.pressed = false; mb_u.position = Vector2(680, 390)
	main.call("_input", mb_u); ds.call("_input", mb_u)
	for _i in range(3): await process_frame
	print("[CHECK] after_drag cam_basis=%s look_yaw=%.2f look_pitch=%.2f" % [str(cam.global_basis.z), float(ds.get("look_yaw")), float(ds.get("look_pitch"))])

	# Tap center
	var t_d := InputEventMouseButton.new()
	t_d.button_index = MOUSE_BUTTON_LEFT; t_d.pressed = true; t_d.position = Vector2(640, 360)
	main.call("_input", t_d); ds.call("_input", t_d)
	await process_frame
	var t_u := InputEventMouseButton.new()
	t_u.button_index = MOUSE_BUTTON_LEFT; t_u.pressed = false; t_u.position = Vector2(640, 360)
	main.call("_input", t_u); ds.call("_input", t_u)
	for _i in range(3): await process_frame
	quit(0)
