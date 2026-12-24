# Visual Pass (0.2.1): cheap flickering point light for engine burns (no shadows).
# Only animates while visible in the tree (i.e. while the parent plume is lit).
class_name EngineFlickerLight
extends OmniLight3D

var base_energy := 2.0
var _t := 0.0


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_t += delta
	light_energy = base_energy * (0.82 + 0.10 * sin(_t * 29.0) + 0.08 * sin(_t * 47.3 + 1.3))
