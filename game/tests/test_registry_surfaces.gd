extends GdUnitTestSuite

const WHITELIST := {
	"airlock_cycle": "Superseded by airlock_inner_in/out and airlock_outer_in/out interact points",
	"open_inner_door": "Superseded by airlock_inner_in/out interact points",
	"open_outer_door": "Superseded by airlock_outer_in/out interact points",
	"call_elevator": "Generic alias; player uses call_top / call_bottom interact points",
	"step_off_elevator": "Generic alias; player uses step_off_top / step_off_bottom interact points",
	"stop_move": "Voice/internal stop-movement command",
	"status_callout": "Voice-only status readout",
	"objectives_callout": "Voice-only objectives readout",
	"test_complete_phase": "Debug-only (OS.is_debug_build()) test helper",
	"test_advance_phase": "Debug-only (OS.is_debug_build()) test helper",
}


func _extract_func_body(src: String, func_sig: String) -> String:
	var idx := src.find(func_sig)
	if idx < 0:
		return ""
	var rest := src.substr(idx + func_sig.length())
	var next_fn := rest.find("\nfunc ")
	if next_fn >= 0:
		return rest.substr(0, next_fn)
	return rest


func test_every_registered_action_has_player_surface_or_whitelist() -> void:
	var f := FileAccess.open("res://scripts/surface_scene.gd", FileAccess.READ)
	assert_object(f).is_not_null()
	var src := f.get_as_text()
	f.close()

	var reg_body := _extract_func_body(src, "func _register_actions(")
	var interact_body := _extract_func_body(src, "func _register_interact_points(")
	var hud_body := _extract_func_body(src, "func _on_hud_button(")
	assert_str(reg_body).is_not_empty()
	assert_str(interact_body).is_not_empty()
	assert_str(hud_body).is_not_empty()

	var rx_reg := RegEx.new()
	rx_reg.compile("_registry\\.register_action\\(\"([a-z0-9_]+)\"")
	var actions := {}
	for m in rx_reg.search_all(reg_body):
		actions[m.get_string(1)] = true
	assert_int(actions.size()).is_greater(20)

	var rx_pt := RegEx.new()
	rx_pt.compile("register_point\\(\\s*\"([a-z0-9_]+)\"")
	var interact_ids := {}
	for m in rx_pt.search_all(interact_body):
		interact_ids[m.get_string(1)] = true
	var rx_exec := RegEx.new()
	rx_exec.compile("_registry\\.execute\\(\"([a-z0-9_]+)\"\\)")
	for m in rx_exec.search_all(interact_body):
		interact_ids[m.get_string(1)] = true
	for m in rx_exec.search_all(hud_body):
		interact_ids[m.get_string(1)] = true

	# Direct HUD / key surfaces
	var direct_hud_surfaces := {
		"unbuckle_seatbelt": true,
		"exit_rover": true,
		"toggle_scanner": true,
		"drop_marker": true,
		"headlights": true,
		"menu": true,
		"respawn_airlock": true,
		"drift_rise": true,
		"drift_sink": true,
		"extract_regolith": interact_body.contains("_start_extraction"),
	}

	for act_id in actions.keys():
		var has_surface := interact_ids.has(act_id) or bool(direct_hud_surfaces.get(act_id, false)) or WHITELIST.has(act_id)
		assert_bool(has_surface).override_failure_message(
			"Registered action '%s' has no player surface (_register_interact_points / _on_hud_button) and is not whitelisted" % act_id
		).is_true()
