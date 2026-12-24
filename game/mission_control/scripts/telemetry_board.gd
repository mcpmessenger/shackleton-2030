extends Node2D

var data: Dictionary = {}
var met_text := "T+00:00:00"


func _value(key: String, pattern: String) -> String:
	return pattern % data[key] if data.has(key) else "---"


func _draw() -> void:
	var font := ThemeDB.fallback_font
	draw_rect(Rect2(0, 0, 640, 820), Color(0.015, 0.03, 0.055))
	draw_rect(Rect2(0, 0, 640, 70), Color(0.05, 0.12, 0.2))
	draw_string(font, Vector2(28, 49), "TELEMETRY", HORIZONTAL_ALIGNMENT_LEFT, -1, 38, Color(0.6, 0.85, 1.0))
	var rows := [
		["MISSION ELAPSED", met_text],
		["VEHICLE", _value("vehicle", "%s")],
		["PHASE", _value("phase", "%s")],
		["ALTITUDE  km", _value("altitude_km", "%.1f")],
		["VELOCITY  m/s", _value("velocity_mps", "%.0f")],
		["PROPELLANT  %", _value("propellant_pct", "%.1f")],
		["NEXT EVENT", _value("next_event", "%s")],
	]
	for i in rows.size():
		var top := 82.0 + i * 104.0
		var label: String = rows[i][0]
		var value: String = rows[i][1]
		draw_string(font, Vector2(28, top + 30), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color(0.45, 0.6, 0.75))
		var size := 52
		var width := font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		if width > 584.0:
			size = maxi(int(size * 584.0 / width), 22)
		draw_string(font, Vector2(28, top + 82), value, HORIZONTAL_ALIGNMENT_LEFT, 584, size, Color(0.9, 0.97, 1.0))
		draw_line(Vector2(28, top + 98), Vector2(612, top + 98), Color(0.1, 0.2, 0.3), 2.0)
	if data.has("propellant_pct"):
		var fraction := clampf(data["propellant_pct"] / 100.0, 0.0, 1.0)
		var color := Color(1.0, 0.6, 0.15) if fraction < 0.2 else Color(0.25, 0.85, 0.5)
		draw_rect(Rect2(300, 642, 312, 26), Color(0.08, 0.14, 0.2))
		draw_rect(Rect2(300, 642, 312 * fraction, 26), color)
