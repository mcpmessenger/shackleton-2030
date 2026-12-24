extends RefCounted
## Shared materials. One instance per name keeps surfaces mergeable.

var _cache: Dictionary = {}

const DEFS := {
	# name: [color, roughness, metallic, emission_strength]
	"shell": [Color(0.55, 0.56, 0.56), 0.85, 0.0, 0.0],
	"rib": [Color(0.40, 0.42, 0.44), 0.6, 0.2, 0.0],
	"floor": [Color(0.27, 0.29, 0.31), 0.8, 0.1, 0.0],
	"panel": [Color(0.66, 0.67, 0.68), 0.55, 0.15, 0.0],
	"panel_dark": [Color(0.33, 0.35, 0.37), 0.6, 0.15, 0.0],
	"black": [Color(0.04, 0.04, 0.045), 0.45, 0.1, 0.0],
	"glass_dark": [Color(0.015, 0.02, 0.025), 0.08, 0.3, 0.0],
	"metal": [Color(0.72, 0.73, 0.75), 0.3, 0.45, 0.0],
	"fabric": [Color(0.17, 0.19, 0.23), 0.95, 0.0, 0.0],
	"cushion": [Color(0.26, 0.28, 0.32), 0.95, 0.0, 0.0],
	"strap": [Color(0.48, 0.50, 0.52), 0.9, 0.0, 0.0],
	"bag": [Color(0.66, 0.64, 0.58), 0.95, 0.0, 0.0],
	"net": [Color(0.09, 0.09, 0.1), 0.9, 0.0, 0.0],
	"blue": [Color(0.05, 0.25, 0.75), 0.45, 0.2, 0.12],
	"red": [Color(0.72, 0.04, 0.03), 0.4, 0.1, 0.0],
	"cable": [Color(0.12, 0.12, 0.13), 0.7, 0.0, 0.0],
	"cap_off": [Color(0.14, 0.15, 0.17), 0.45, 0.1, 0.0],
	"cap_white": [Color(0.85, 0.87, 0.82), 0.4, 0.0, 0.0],
	"lamp_off": [Color(0.09, 0.11, 0.10), 0.3, 0.0, 0.0],
	"lamp_green": [Color(0.25, 1.0, 0.45), 0.4, 0.0, 1.6],
	"lamp_amber": [Color(1.0, 0.65, 0.1), 0.4, 0.0, 1.6],
	"lamp_red": [Color(1.0, 0.12, 0.08), 0.4, 0.0, 1.8],
	"lamp_blue": [Color(0.3, 0.65, 1.0), 0.4, 0.0, 1.6],
}

func m(key: String) -> StandardMaterial3D:
	if not _cache.has(key):
		var d: Array = DEFS[key]
		var mat := StandardMaterial3D.new()
		mat.albedo_color = d[0]
		mat.roughness = d[1]
		mat.metallic = d[2]
		if d[3] > 0.0:
			mat.emission_enabled = true
			mat.emission = d[0]
			mat.emission_energy_multiplier = d[3]
		_cache[key] = mat
	return _cache[key]

## Unique, non-cached copy (for materials the capsule animates, e.g. light strips).
func unique(key: String) -> StandardMaterial3D:
	return m(key).duplicate()

func window_glass() -> StandardMaterial3D:
	if not _cache.has("_window"):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.55, 0.72, 0.85, 0.07)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.roughness = 0.05
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_cache["_window"] = mat
	return _cache["_window"]
