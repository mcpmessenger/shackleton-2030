# Run headless: godot --headless --path game -s res://tools/make_action_map.gd
# Writes Godot's default OpenXR action map (includes trigger + primary thumbstick
# bound on both hands for every supported profile, incl. /interaction_profiles/bytedance/pico4_controller).
extends SceneTree

func _init() -> void:
	var map := OpenXRActionMap.new()
	map.create_default_action_sets()
	var err := ResourceSaver.save(map, "res://openxr_action_map.tres")
	print("action map save: ", error_string(err))
	quit(0 if err == OK else 1)
