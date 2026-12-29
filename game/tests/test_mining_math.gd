extends GdUnitTestSuite

const SurfaceSceneScript := preload("res://scripts/surface_scene.gd")


func test_first_dig_yield_and_deterministic_reserves_seed_20300624() -> void:
	var loop := LoopState.new()
	loop.init_reserves(20300624, 4)
	var sf: Node3D = auto_free(SurfaceSceneScript.new())
	# Teaching hotspot peak ~92.7% gives snappedf(12.0 + 92.7 * 0.45, 0.1) == 53.7 kg
	var yield_kg: float = sf._compute_extract_yield_kg(92.7)
	assert_float(yield_kg).is_equal_approx(53.7, 0.01)
	var ext := loop.extract_from_site(1, yield_kg, 92.7)
	assert_float(float(ext["extracted_kg"])).is_equal_approx(53.7, 0.01)


func test_processing_100kg_splits_60_water_and_40_at_8_to_1_o2_h2() -> void:
	var loop := LoopState.new()
	loop.stockpile_kg = 100.0
	loop.stockpile_ice_kg = 100.0
	var start_res := loop.start_process_batch()
	assert_bool(bool(start_res["ok"])).is_true()
	var out := loop.finish_process_batch()
	assert_float(float(out["water"])).is_equal_approx(60.0, 0.01)
	assert_float(float(out["o2"]) + float(out["h2"])).is_equal_approx(40.0, 0.1)
	# 8:1 O2:H2 mass ratio -> 35.6 kg O2, 4.4 kg H2
	assert_float(float(out["o2"])).is_equal_approx(35.6, 0.1)
	assert_float(float(out["h2"])).is_equal_approx(4.4, 0.1)


func test_rover_cargo_capacity_and_prospect_threshold() -> void:
	assert_float(LoopState.CARGO_CAPACITY_KG).is_equal_approx(200.0, 0.01)
	var f := FileAccess.open("res://scripts/surface_scene.gd", FileAccess.READ)
	var src := f.get_as_text()
	f.close()
	assert_bool(src.contains("conc >= 60.0")).is_true()
