extends GdUnitTestSuite


func _lmb(pressed: bool, pos: Vector2) -> InputEventMouseButton:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = pressed
	ev.position = pos
	return ev


func _motion(pos: Vector2, rel: Vector2) -> InputEventMouseMotion:
	var ev := InputEventMouseMotion.new()
	ev.position = pos
	ev.relative = rel
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT
	return ev


func test_true_click_within_threshold_is_not_a_drag() -> void:
	var look := SharedLook.new()
	look.handle_mouse_event(_lmb(true, Vector2(200.0, 200.0)))
	look.handle_mouse_event(_motion(Vector2(202.0, 201.0), Vector2(2.0, 1.0)))
	look.handle_mouse_event(_lmb(false, Vector2(202.0, 201.0)))
	assert_bool(look.is_lmb_drag()).is_false()
	assert_float(look.get_lmb_travel_px()).is_less_equal(SharedLook.DRAG_THRESHOLD_PX)


func test_pointer_drag_beyond_threshold_is_rejected_as_drag() -> void:
	var look := SharedLook.new()
	look.handle_mouse_event(_lmb(true, Vector2(200.0, 200.0)))
	look.handle_mouse_event(_motion(Vector2(260.0, 240.0), Vector2(60.0, 40.0)))
	look.handle_mouse_event(_lmb(false, Vector2(260.0, 240.0)))
	assert_bool(look.is_lmb_drag()).is_true()
	assert_float(look.get_lmb_travel_px()).is_greater(SharedLook.DRAG_THRESHOLD_PX)
