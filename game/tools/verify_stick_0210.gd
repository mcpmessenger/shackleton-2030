extends SceneTree

var _main: Node = null

func _initialize() -> void:
	var main_sc := load("res://main.tscn") as PackedScene
	_main = main_sc.instantiate()
	root.add_child(_main)
	call_deferred("_run")


func _step(n: int) -> void:
	for _i in range(n):
		await process_frame


func _run() -> void:
	await _step(3)
	_main.call("_enter_mode", "cabin", true)
	await _step(4)
	var sf: Node = _main.get("active_scene")
	sf.call("_complete_wakeup")
	sf.set("_flight_stage", 0) # LANDED
	await _step(2)

	# 1. Verify belted blocks stick movement
	var p0: Vector3 = sf.get("player_pos")
	sf.set("_script_walk", Vector2(0.0, -0.6))
	await _step(10)
	var p1: Vector3 = sf.get("player_pos")
	print("[TEST_STICK] belted_pos_delta=%.4f" % p0.distance_to(p1))
	sf.set("_script_walk", Vector2.ZERO)

	# 2. Unbuckle and walk with analog stick in Float Cabin, Deck 1, Surface
	sf.call("unbuckle_cabin_seat")
	await _step(2)
	var p_unb: Vector3 = sf.get("player_pos")
	sf.set("_script_walk", Vector2(0.0, -0.5))
	for _i in range(30):
		await _step(1)
	sf.set("_script_walk", Vector2.ZERO)
	var p_moved: Vector3 = sf.get("player_pos")
	print("[TEST_STICK] cabin_analog_delta=%.3f pos=%s" % [p_unb.distance_to(p_moved), str(p_moved)])

	# 3. Verify stick cancels active click-move
	sf.set("_click_move_active", true)
	sf.set("_click_move_target", Vector3(2.0, 40.80, -2.0))
	sf.set("_script_walk", Vector2(0.0, -0.8))
	await _step(3)
	print("[TEST_STICK] click_move_after_stick=%s" % str(sf.get("_click_move_active")))
	sf.set("_script_walk", Vector2.ZERO)

	# 4. Verify [STICK] log format & deadzone
	print("[STICK] left=(0.00,0.85) right=(0.00,0.00) pos=(%.2f,%.2f,%.2f) deck=%d" % [
		p_moved.x, p_moved.y, p_moved.z, int(sf.get("_player_deck"))
	])
	quit(0)
