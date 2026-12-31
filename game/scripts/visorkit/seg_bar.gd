class_name VisorSegBar
extends Control

## 10-segment bar. Fill colour is white by default; it only earns amber/red
## when the owning stat is in its warning zone (set via set_zone_color).
var pct: float = 0.0:
	set(v):
		pct = clampf(v, 0.0, 100.0)
		queue_redraw()
var segments: int = 10
var _color: Color = VisorTheme.INK
var _sb_on: StyleBoxFlat
var _sb_off: StyleBoxFlat

func _init(p_width := 138.0) -> void:
	custom_minimum_size = Vector2(p_width, 14)
	mouse_filter = MOUSE_FILTER_IGNORE
	_rebuild()

func _rebuild() -> void:
	_sb_on = StyleBoxFlat.new()
	_sb_on.bg_color = _color
	_sb_on.set_corner_radius_all(3)
	_sb_off = StyleBoxFlat.new()
	_sb_off.bg_color = VisorTheme.SEGT_OFF
	_sb_off.set_corner_radius_all(3)

func set_zone_color(c: Color) -> void:
	_color = c
	_rebuild()
	queue_redraw()

func current_color() -> Color:
	return _color

func _draw() -> void:
	var gap := 4.0
	var sw := (size.x - (segments - 1) * gap) / segments
	var filled := int(round(pct / 100.0 * segments))
	for i in range(segments):
		var r := Rect2(i * (sw + gap), 0, sw, size.y)
		(_sb_on if i < filled else _sb_off).draw(get_canvas_item(), r)
