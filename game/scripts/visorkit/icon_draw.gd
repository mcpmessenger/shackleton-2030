class_name VisorIcon
extends Control

## A single VisorIcons glyph as a Control.
var kind: String = "radar":
	set(v):
		kind = v
		queue_redraw()
var color: Color = VisorTheme.INK:
	set(v):
		color = v
		queue_redraw()
var line_width: float = 5.0:
	set(v):
		line_width = v
		queue_redraw()

func _init(p_kind := "radar", p_color: Color = VisorTheme.INK, p_size := 54.0, p_width := 5.0) -> void:
	kind = p_kind
	color = p_color
	line_width = p_width
	custom_minimum_size = Vector2(p_size, p_size)
	mouse_filter = MOUSE_FILTER_IGNORE

func _draw() -> void:
	VisorIcons.draw(self, kind, Rect2(Vector2.ZERO, size), color, line_width)
