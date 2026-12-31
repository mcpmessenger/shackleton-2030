extends GdUnitTestSuite

## Tests for Round 0.23.0: Zero-G float drift gate & Lunar hop physics/refusals.

const SurfaceSceneScript := preload("res://scripts/surface_scene.gd")


func _make_surface_stub() -> Node3D:
	var sf: Node3D = auto_free(SurfaceSceneScript.new())
	sf._loop = LoopState.new()
	sf._registry = ActionRegistry.new()
	sf._player_deck = 0
	sf._wake_active = false
	sf._register_actions()
	return sf


func test_drift_gate_orbit_hold_vs_landed() -> void:
	var sf := _make_surface_stub()
	sf.mode = SurfaceSceneScript.Mode.WALKING
	sf._flight_stage = SurfaceSceneScript.FlightStage.ORBIT_HOLD
	sf._on_airlock_deck = true
	sf._is_belted = true

	# Belted in ORBIT_HOLD -> not drifting
	assert_bool(sf.is_zero_g_drift()).is_false()

	# Unbuckle in ORBIT_HOLD -> zero-G drift engages
	sf.unbuckle_cabin_seat()
	assert_bool(sf.is_zero_g_drift()).is_true()

	# LANDED in cabin (unbelted, deck 0, WALKING) -> zero-G drift still engages
	sf._flight_stage = SurfaceSceneScript.FlightStage.LANDED
	sf.mode = SurfaceSceneScript.Mode.WALKING
	assert_bool(sf.is_zero_g_drift()).is_true()

	# Deck 1 -> not zero-G drift
	sf._player_deck = 1
	assert_bool(sf.is_zero_g_drift()).is_false()
	sf._player_deck = 0


func test_hop_physics_apex_and_refusals() -> void:
	var sf := _make_surface_stub()
	sf._on_airlock_deck = true
	sf._flight_stage = SurfaceSceneScript.FlightStage.LANDED
	sf.mode = SurfaceSceneScript.Mode.WALKING

	# Refused while inside ship (_on_airlock_deck = true)
	assert_bool(sf.can_hop()).is_false()
	assert_bool(sf.trigger_hop()).is_false()

	# Refused while belted
	sf._is_belted = true
	assert_bool(sf.trigger_hop()).is_false()
	sf._is_belted = false

	# Refused while driving
	sf._on_airlock_deck = false
	sf.mode = SurfaceScene.Mode.DRIVING
	assert_bool(sf.trigger_hop()).is_false()

	# Valid surface walking state
	sf.mode = SurfaceScene.Mode.WALKING
	sf._flight_stage = SurfaceScene.FlightStage.LANDED
	var start_x := 0.0
	var start_z := 12.0
	var ground_y: float = sf.sample_terrain_y(start_x, start_z)
	sf.player_pos = Vector3(start_x, ground_y, start_z)
	sf._airborne = false
	assert_bool(sf.can_hop()).is_true()
	assert_bool(sf.trigger_hop()).is_true()
	assert_bool(sf._airborne).is_true()

	# No double-hop mid-air
	assert_bool(sf.can_hop()).is_false()
	assert_bool(sf.trigger_hop()).is_false()

	# Step physics at 60 Hz across ~3.0 s and measure apex & landing
	var max_rel_y := 0.0
	var landed := false
	for _i in range(200):
		sf._tick_walking(1.0 / 60.0)
		max_rel_y = maxf(max_rel_y, sf.player_pos.y - ground_y)
		if not sf._airborne:
			landed = true
			break

	assert_float(max_rel_y).is_between(1.1, 1.3)
	assert_bool(landed).is_true()
	assert_float(absf(sf.player_pos.y - sf.sample_terrain_y(sf.player_pos.x, sf.player_pos.z))).is_less(0.02)
