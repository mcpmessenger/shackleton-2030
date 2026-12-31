class_name VisorWorldTag
extends Node3D

## Floating glass tag for world objects: name + optional state line.
## v1 uses an outlined Label3D pair (billboarded, depth-test off) — readable
## at any range without a texture pipeline. A quad-glass backing can be
## layered behind it at integration time if a scene needs it.
var _name: Label3D
var _sub: Label3D

func _init() -> void:
	_name = Label3D.new()
	_name.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_name.no_depth_test = true
	_name.shaded = false
	_name.pixel_size = 0.0035
	_name.font_size = 64
	_name.modulate = VisorTheme.INK
	_name.outline_size = 16
	_name.outline_modulate = Color(0, 0, 0, 0.85)
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_name)
	_sub = Label3D.new()
	_sub.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_sub.no_depth_test = true
	_sub.shaded = false
	_sub.pixel_size = 0.0035
	_sub.font_size = 44
	_sub.modulate = VisorTheme.MUTED
	_sub.outline_size = 12
	_sub.outline_modulate = Color(0, 0, 0, 0.85)
	_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sub.position = Vector3(0, -0.16, 0)
	add_child(_sub)

func set_tag(tag_name: String, sub: String = "") -> void:
	_name.text = tag_name
	_sub.text = sub

func tag_text() -> String:
	return _name.text
