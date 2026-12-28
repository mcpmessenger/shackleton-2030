extends SceneTree

const OUT_DIR := "C:/Users/senti/shackleton-2028/evidence/round-0.20.0"

var _main: Node = null
var _t: float = 0.0

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	var main_sc := load("res://main.tscn") as PackedScene
	_main = main_sc.instantiate()
	root.add_child(_main)
	call_deferred("_run_suite")


func _step_frames(n: int, dt: float = 0.05) -> void:
	for _i in range(n):
		await process_frame
		_t += dt


func _save_shot(filename: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(OUT_DIR + "/" + filename)
	print("[VERIFY] SAVED %s" % filename)


func _run_suite() -> void:
	await _step_frames(3)
	_main.call("_enter_mode", "cabin", true)
	await _step_frames(4)
	var sf: Node = _main.get("active_scene")
	if sf == null:
		print("[VERIFY] FAIL active_scene is null")
		quit(1)
		return

	# 1. Wake-up sequence screenshots
	await _step_frames(10) # ~0.5s
	await _save_shot("00_wake_boot_black.png")
	sf.set("_wake_elapsed", 3.1)
	sf.call("_tick_wakeup", 0.05)
	await _step_frames(2)
	await _save_shot("00b_wake_optics_fadein.png")
	sf.set("_wake_elapsed", 6.7)
	sf.call("_tick_wakeup", 0.05)
	await _step_frames(2)
	await _save_shot("00c_wake_nominal_click.png")

	# Click to take control
	sf.call("handle_world_tap", Vector3.ZERO, Vector3(0, 0, -1))
	await _step_frames(3)
	await _save_shot("01_wake_framing.png")

	# 2. Cabin wart sweep (every wall, ceiling, floor corner, console face-plant)
	var cam: Camera3D = _main.get("menu_cam")
	var orig_yaw: float = sf.get("_look").yaw
	var orig_pitch: float = sf.get("_look").pitch

	var sweep := [
		["02a_wall_fwd_window.png", 0.0, 0.0],
		["02b_wall_port.png", 90.0, 0.0],
		["02c_wall_aft.png", 180.0, 0.0],
		["02d_wall_stbd.png", -90.0, 0.0],
		["02e_ceiling.png", 0.0, 62.0],
		["02f_floor_hatch_corner.png", -65.0, -38.0],
		["02g_floor_corner_aft_port.png", 135.0, -35.0],
	]
	for item in sweep:
		sf.get("_look").set_angles(deg_to_rad(float(item[1])), deg_to_rad(float(item[2])))
		sf.set("look_yaw", sf.get("_look").yaw)
		sf.set("look_pitch", sf.get("_look").pitch)
		sf.call("_update_head_rig")
		await _step_frames(2)
		await _save_shot(str(item[0]))

	# Face-plant against main console
	sf.set("_is_belted", false)
	sf.set("player_pos", Vector3(-1.85, 40.80, -0.85))
	sf.get("_look").set_angles(deg_to_rad(28.0), deg_to_rad(-6.0))
	sf.set("look_yaw", sf.get("_look").yaw)
	sf.set("look_pitch", sf.get("_look").pitch)
	sf.call("_update_robot_unit", 0.0)
	sf.call("_update_head_rig")
	await _step_frames(2)
	await _save_shot("02h_console_faceplant.png")

	# Restore seated & test descent -> touchdown -> unbuckle -> drag test -> floor hatch down -> Deck 1 -> hatch up -> cabin
	sf.call("sit_cabin_seat")
	sf.get("_look").set_angles(orig_yaw, orig_pitch)
	sf.set("look_yaw", orig_yaw)
	sf.set("look_pitch", orig_pitch)
	sf.call("begin_cabin_descent")
	await _step_frames(3)
	sf.set("_flight_stage", 4) # DESCEND_AUTOLAND
	sf.set("_flight_t", 11.45)
	sf.call("_tick_flight", 0.1)
	await _step_frames(3)
	await _save_shot("03_landed_in_cabin.png")

	sf.call("unbuckle_cabin_seat")
	await _step_frames(3)

	# 3. Drag test (3 vertical drags > 6px across floor hatch)
	sf.set("player_pos", Vector3(-0.9, 40.80, 1.10))
	sf.get("_look").set_angles(deg_to_rad(-90.0), deg_to_rad(-42.0))
	sf.set("look_yaw", sf.get("_look").yaw)
	sf.set("look_pitch", sf.get("_look").pitch)
	sf.call("_update_robot_unit", 0.0)
	sf.call("_update_head_rig")
	await _step_frames(2)
	for d_i in range(3):
		var mb_down := InputEventMouseButton.new()
		mb_down.button_index = MOUSE_BUTTON_LEFT
		mb_down.pressed = true
		mb_down.position = Vector2(640, 360)
		_main.call("_input", mb_down)
		sf.call("_input", mb_down)
		await _step_frames(1)
		var mm := InputEventMouseMotion.new()
		mm.position = Vector2(640, 420)
		mm.relative = Vector2(0, 60)
		mm.button_mask = MOUSE_BUTTON_MASK_LEFT
		_main.call("_input", mm)
		sf.call("_input", mm)
		await _step_frames(1)
		var mb_up := InputEventMouseButton.new()
		mb_up.button_index = MOUSE_BUTTON_LEFT
		mb_up.pressed = false
		mb_up.position = Vector2(640, 420)
		_main.call("_input", mb_up)
		sf.call("_input", mb_up)
		await _step_frames(2)
		print("[VERIFY] DRAG_TEST %d deck=%d click_move=%s" % [d_i + 1, int(sf.get("_player_deck")), str(sf.get("_click_move_active"))])

	# 4. Hatch down to Deck 1 and back up to Float Cabin
	sf.set("player_pos", Vector3(0.0, 40.80, 0.45))
	await physics_frame
	await _step_frames(2)
	sf.call("_try_activate_hatch", "float_floor")
	var t_start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t_start < 5000:
		await _step_frames(1)
		if int(sf.get("_player_deck")) == 1 and not bool(sf.get("_hatch_carrying")):
			break
	await _save_shot("04_deck1_after_hatch_down.png")
	print("[VERIFY] AFTER_HATCH_DOWN deck=%d pos=%s" % [int(sf.get("_player_deck")), str(sf.get("player_pos"))])

	# Climb back up to Float Cabin
	sf.set("player_pos", Vector3(0.0, 38.0, 0.35))
	await physics_frame
	await _step_frames(2)
	sf.call("_try_activate_hatch", "float_floor")
	t_start = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t_start < 5000:
		await _step_frames(1)
		if int(sf.get("_player_deck")) == 0 and not bool(sf.get("_hatch_carrying")):
			break
	await _save_shot("05_float_cabin_after_hatch_up.png")
	print("[VERIFY] AFTER_HATCH_UP deck=%d pos=%s" % [int(sf.get("_player_deck")), str(sf.get("player_pos"))])
	quit(0)
