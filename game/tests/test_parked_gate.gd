extends GdUnitTestSuite


func test_parked_beats_are_blocked_and_active_beats_admitted() -> void:
	var scene: PackedScene = load("res://main.tscn")
	var main_node: Node = auto_free(scene.instantiate())
	get_tree().root.add_child(main_node)
	await get_tree().process_frame

	assert_str(main_node.active_mode).is_equal("mission_select")

	for parked in ["mission_control", "beat4", "beat5"]:
		main_node._enter_mode(parked, false)
		assert_str(main_node.active_mode).override_failure_message(
			"Parked mode '%s' should stay at mission_select" % parked
		).is_equal("mission_select")

	# NEW GAME (full_run=true) and direct entry 7 (descent) must leave mission_select
	main_node._enter_mode("descent", false)
	assert_str(main_node.active_mode).is_equal("descent")
	main_node._enter_mode("mission_select", false)
	assert_str(main_node.active_mode).is_equal("mission_select")

	main_node._enter_mode("cabin", true)
	assert_str(main_node.active_mode).is_not_equal("mission_select")
