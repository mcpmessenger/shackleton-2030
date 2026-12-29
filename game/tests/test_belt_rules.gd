extends GdUnitTestSuite

const SurfaceSceneScript := preload("res://scripts/surface_scene.gd")


func _make_surface_stub() -> Node3D:
	var sf: Node3D = auto_free(SurfaceSceneScript.new())
	sf._loop = LoopState.new()
	sf._registry = ActionRegistry.new()
	sf._player_deck = 0
	sf._wake_active = false
	sf._register_actions()
	return sf


func test_hud_unbuckle_when_landed_and_belted() -> void:
	var sf := _make_surface_stub()
	sf._is_belted = true
	sf._flight_stage = SurfaceSceneScript.FlightStage.LANDED
	sf._on_hud_button("unbuckle_seatbelt")
	assert_bool(sf._is_belted).is_false()


func test_belt_refusal_before_touchdown_is_nonsilent() -> void:
	var sf := _make_surface_stub()
	sf._is_belted = true
	sf._flight_stage = SurfaceSceneScript.FlightStage.DESCEND_RAIL
	sf.unbuckle_cabin_seat()
	assert_bool(sf._is_belted).is_true()
	assert_str(sf._refusal_hint).contains("STAY BELTED")


func test_sit_and_unbuckle_symmetry_in_orbit_hold_and_landed() -> void:
	var sf := _make_surface_stub()
	for stage in [SurfaceSceneScript.FlightStage.ORBIT_HOLD, SurfaceSceneScript.FlightStage.LANDED]:
		sf._flight_stage = stage
		sf._is_belted = false
		sf.sit_cabin_seat()
		assert_bool(sf._is_belted).is_true()
		assert_bool(sf._registry.is_available("unbuckle_seatbelt")).is_true()
		sf.unbuckle_cabin_seat()
		assert_bool(sf._is_belted).is_false()
