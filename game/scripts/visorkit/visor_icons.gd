class_name VisorIcons
extends RefCounted

## Vector glyph set for VisorKit — drawn in code, no image assets.
## Kinds: mic, grid, radar, hop, door, exit, cycle, lamp, gear, person,
## back, drop, bolt, o2, dust. Rect is expected to be roughly square.

static func _outline_sb(color: Color, w: int, radius: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0, 0, 0, 0)
	s.border_color = color
	s.set_border_width_all(w)
	s.set_corner_radius_all(radius)
	s.draw_center = false
	return s

static func _arrowhead(ci: CanvasItem, center: Vector2, r: float, ang: float, color: Color, sz: float) -> void:
	var p := center + Vector2(cos(ang), sin(ang)) * r
	var tang := Vector2(-sin(ang), cos(ang))
	var rad := Vector2(cos(ang), sin(ang))
	var pts := PackedVector2Array([
		p + tang * sz + rad * sz * 0.4,
		p - tang * sz + rad * sz * 0.4,
		p - rad * sz * 1.1,
	])
	ci.draw_colored_polygon(pts, color)

static func draw(ci: CanvasItem, kind: String, rect: Rect2, color: Color, w: float = 5.0) -> void:
	var x0 := rect.position.x
	var y0 := rect.position.y
	var s := rect.size.x
	var cx := x0 + s * 0.5
	var cy := y0 + rect.size.y * 0.5
	var c := Vector2(cx, cy)
	match kind:
		"mic":
			_outline_sb(color, int(w), 8).draw(ci.get_canvas_item(), Rect2(cx - s * 0.16, y0 + s * 0.06, s * 0.32, s * 0.46))
			ci.draw_arc(Vector2(cx, y0 + s * 0.53), s * 0.28, 0.0, PI, 24, color, w, true)
			ci.draw_line(Vector2(cx, y0 + s * 0.81), Vector2(cx, y0 + s * 0.93), color, w, true)
			ci.draw_line(Vector2(cx - s * 0.2, y0 + s * 0.93), Vector2(cx + s * 0.2, y0 + s * 0.93), color, w, true)
		"grid":
			for i in [-1, 0, 1]:
				for j in [-1, 0, 1]:
					ci.draw_circle(Vector2(cx + i * s * 0.28, cy + j * s * 0.28), s * 0.09, color)
		"radar":
			for rr in [0.16, 0.30, 0.44]:
				ci.draw_arc(c, s * rr, 0.0, TAU, 40, color, w, true)
			ci.draw_line(c, c + Vector2(s * 0.36, -s * 0.30), color, w, true)
			ci.draw_circle(c, 4.0, color)
		"hop":
			ci.draw_arc(Vector2(cx, cy + s * 0.02), s * 0.38, PI, deg_to_rad(340.0), 32, color, w, true)
			var p := Vector2(cx, cy + s * 0.02) + Vector2(cos(deg_to_rad(340.0)), sin(deg_to_rad(340.0))) * s * 0.38
			ci.draw_colored_polygon(PackedVector2Array([
				p + Vector2(s * 0.05, s * 0.10), p + Vector2(-s * 0.11, -s * 0.03), p + Vector2(s * 0.10, -s * 0.06)]), color)
			ci.draw_line(Vector2(x0 + s * 0.10, y0 + rect.size.y - s * 0.10), Vector2(x0 + s * 0.90, y0 + rect.size.y - s * 0.10), color, w, true)
		"door":
			_outline_sb(color, int(w), 6).draw(ci.get_canvas_item(), Rect2(cx - s * 0.26, y0 + s * 0.08, s * 0.52, s * 0.84))
			ci.draw_circle(Vector2(cx + s * 0.12, cy), 4.0, color)
		"exit":
			_outline_sb(color, int(w), 6).draw(ci.get_canvas_item(), Rect2(cx - s * 0.34, y0 + s * 0.08, s * 0.36, s * 0.84))
			ci.draw_line(Vector2(cx - s * 0.02, cy), Vector2(cx + s * 0.34, cy), color, w, true)
			ci.draw_colored_polygon(PackedVector2Array([
				Vector2(cx + s * 0.38, cy), Vector2(cx + s * 0.16, cy - s * 0.13), Vector2(cx + s * 0.16, cy + s * 0.13)]), color)
		"cycle":
			ci.draw_arc(c, s * 0.36, deg_to_rad(300.0), deg_to_rad(490.0), 32, color, w, true)
			ci.draw_arc(c, s * 0.36, deg_to_rad(120.0), deg_to_rad(310.0), 32, color, w, true)
			_arrowhead(ci, c, s * 0.36, deg_to_rad(300.0), color, s * 0.14)
			_arrowhead(ci, c, s * 0.36, deg_to_rad(120.0), color, s * 0.14)
		"lamp":
			var pts := PackedVector2Array([
				Vector2(cx - s * 0.30, y0 + s * 0.18), Vector2(cx + s * 0.02, y0 + s * 0.34),
				Vector2(cx + s * 0.02, y0 + s * 0.66), Vector2(cx - s * 0.30, y0 + s * 0.82),
				Vector2(cx - s * 0.30, y0 + s * 0.18)])
			ci.draw_polyline(pts, color, w, true)
			for dy in [-0.22, 0.0, 0.22]:
				ci.draw_line(Vector2(cx + s * 0.14, cy + s * dy), Vector2(cx + s * 0.40, cy + s * dy * 1.5), color, w, true)
		"gear":
			for k in range(8):
				var a := deg_to_rad(k * 45.0)
				ci.draw_line(c + Vector2(cos(a), sin(a)) * s * 0.26, c + Vector2(cos(a), sin(a)) * s * 0.42, color, w + 2.0, true)
			ci.draw_arc(c, s * 0.27, 0.0, TAU, 36, color, w, true)
			ci.draw_arc(c, s * 0.09, 0.0, TAU, 20, color, w, true)
		"person":
			ci.draw_arc(Vector2(cx, y0 + s * 0.24), s * 0.14, 0.0, TAU, 24, color, w, true)
			ci.draw_arc(Vector2(cx, y0 + s * 0.72), s * 0.30, PI, TAU, 24, color, w, true)
		"back":
			ci.draw_line(Vector2(cx + s * 0.28, cy - s * 0.26), Vector2(cx - s * 0.22, cy), color, w, true)
			ci.draw_line(Vector2(cx - s * 0.22, cy), Vector2(cx + s * 0.28, cy + s * 0.26), color, w, true)
		"drop":
			ci.draw_line(Vector2(cx, y0 + s * 0.08), Vector2(cx - s * 0.24, y0 + s * 0.52), color, w, true)
			ci.draw_line(Vector2(cx, y0 + s * 0.08), Vector2(cx + s * 0.24, y0 + s * 0.52), color, w, true)
			ci.draw_arc(Vector2(cx, y0 + s * 0.54), s * 0.24, 0.0, PI, 24, color, w, true)
		"bolt":
			ci.draw_colored_polygon(PackedVector2Array([
				Vector2(cx + s * 0.08, y0 + s * 0.04), Vector2(cx - s * 0.22, y0 + s * 0.52),
				Vector2(cx - s * 0.02, y0 + s * 0.52), Vector2(cx - s * 0.10, y0 + s * 0.96),
				Vector2(cx + s * 0.24, y0 + s * 0.40), Vector2(cx + s * 0.03, y0 + s * 0.40)]), color)
		"o2":
			ci.draw_arc(c, s * 0.30, 0.0, TAU, 32, color, w, true)
			ci.draw_line(Vector2(cx - s * 0.12, cy + s * 0.12), Vector2(cx + s * 0.14, cy - s * 0.14), color, w, true)
		"dust":
			for spec in [[-0.22, -0.10, 5.0], [0.05, -0.24, 4.0], [0.24, 0.02, 6.0], [-0.05, 0.16, 4.0], [-0.28, 0.22, 3.0], [0.16, 0.26, 3.0]]:
				ci.draw_circle(Vector2(cx + s * spec[0], cy + s * spec[1]), spec[2], color)
		_:
			ci.draw_arc(c, s * 0.3, 0.0, TAU, 24, color, w, true)
