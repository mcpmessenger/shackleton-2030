class_name VisorMissionCard
extends PanelContainer

## Top-left objective card: tracked header, bold current line, muted next.
var _header: Label
var _current: Label
var _next: Label

func _init() -> void:
	add_theme_stylebox_override("panel", VisorTheme.panel())
	custom_minimum_size = Vector2(600, 122)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 2)
	add_child(vb)
	_header = VisorTheme.label("", 20, VisorTheme.MUTED, true, true)
	_current = VisorTheme.label("", 33, VisorTheme.INK, true)
	_next = VisorTheme.label("", 24, VisorTheme.MUTED)
	vb.add_child(_header)
	vb.add_child(_current)
	vb.add_child(_next)

func set_mission(header: String, current: String, next_line: String) -> void:
	_header.text = header
	_current.text = current
	_next.text = next_line

func header_text() -> String:
	return _header.text

func current_text() -> String:
	return _current.text
