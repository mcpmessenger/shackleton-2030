extends GdUnitTestSuite


func _extract_func_body(src: String, func_sig: String) -> String:
	var idx := src.find(func_sig)
	if idx < 0:
		return ""
	var rest := src.substr(idx + func_sig.length())
	var next_fn := rest.find("\nfunc ")
	if next_fn >= 0:
		return rest.substr(0, next_fn)
	return rest


func test_every_unit_hud_button_id_is_handled_in_on_hud_button() -> void:
	var f := FileAccess.open("res://scripts/surface_scene.gd", FileAccess.READ)
	assert_object(f).is_not_null()
	var src := f.get_as_text()
	f.close()

	var refresh_body := _extract_func_body(src, "func _refresh_hud(")
	var dispatch_body := _extract_func_body(src, "func _on_hud_button(")
	assert_str(refresh_body).is_not_empty()
	assert_str(dispatch_body).is_not_empty()

	var rx_id := RegEx.new()
	rx_id.compile("\"id\":\\s*\"([a-z0-9_]+)\"")
	var emitted_ids := {}
	for m in rx_id.search_all(refresh_body):
		emitted_ids[m.get_string(1)] = true

	assert_int(emitted_ids.size()).is_greater(0)

	var rx_branch := RegEx.new()
	rx_branch.compile("btn_id\\s*==\\s*\"([a-z0-9_]+)\"")
	var handled_ids := {}
	for m in rx_branch.search_all(dispatch_body):
		handled_ids[m.get_string(1)] = true

	for btn_id in emitted_ids.keys():
		assert_bool(handled_ids.has(btn_id)).override_failure_message(
			"Unhandled UnitHudPanel button ID in SurfaceScene._on_hud_button(): '%s'" % btn_id
		).is_true()
