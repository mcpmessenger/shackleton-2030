extends Node2D
## Four console displays in a 2 x 2 atlas (512 x 320 each).

var variant := 0
var time := 0.0

const GREEN := Color(0.3, 1.0, 0.55)
const BLUE := Color(0.4, 0.75, 1.0)
const AMBER := Color(1.0, 0.7, 0.2)
const DIM := Color(0.12, 0.25, 0.32)


func _draw() -> void:
	for cell in 4:
		var o := Vector2((cell % 2) * 512, (cell / 2) * 320)
		draw_rect(Rect2(o, Vector2(512, 320)), Color(0.01, 0.035, 0.05))
		draw_rect(Rect2(o + Vector2(16, 14), Vector2(150, 14)), BLUE)
		draw_rect(Rect2(o + Vector2(400, 14), Vector2(96, 14)), DIM)
		match variant * 4 + cell:
			0: _wave(o, GREEN, 1.0)
			1: _chart(o)
			2: _status(o)
			3: _orbit(o)
			4: _wave(o, AMBER, 2.7)
			5: _bars(o)
			6: _table(o)
			7: _sweep(o)


func _grid(o: Vector2) -> void:
	for i in 9:
		draw_line(o + Vector2(16 + i * 60, 50), o + Vector2(16 + i * 60, 300), DIM, 2.0)
	for i in 6:
		draw_line(o + Vector2(16, 50 + i * 50), o + Vector2(496, 50 + i * 50), DIM, 2.0)


func _wave(o: Vector2, color: Color, freq: float) -> void:
	_grid(o)
	var pts := PackedVector2Array()
	for i in 97:
		var a := i * 0.13 * freq + time * 3.0
		pts.append(o + Vector2(16 + i * 5, 175 + sin(a) * 60.0 + sin(a * 2.9) * 18.0))
	draw_polyline(pts, color, 4.0)


func _chart(o: Vector2) -> void:
	_grid(o)
	for s in 2:
		var pts := PackedVector2Array()
		for i in 25:
			var v := 280.0 - i * (7.0 - s * 2.5) + sin(i * 0.9 + s * 2.0) * 9.0
			pts.append(o + Vector2(16 + i * 20, v))
		draw_polyline(pts, BLUE if s == 0 else AMBER, 4.0)
	var x := 16.0 + fmod(time * 30.0, 480.0)
	draw_line(o + Vector2(x, 50), o + Vector2(x, 300), GREEN, 2.0)


func _status(o: Vector2) -> void:
	for i in 24:
		var p := o + Vector2(16 + (i % 6) * 81, 52 + (i / 6) * 63)
		var color := Color(0.1, 0.45, 0.25)
		if i == int(time / 3.0) % 24:
			color = AMBER
		draw_rect(Rect2(p, Vector2(72, 52)), color)
		draw_rect(Rect2(p + Vector2(10, 20), Vector2(52, 10)), Color(0.75, 0.95, 0.85))


func _orbit(o: Vector2) -> void:
	var c := o + Vector2(256, 178)
	draw_circle(c, 62.0, Color(0.08, 0.22, 0.35))
	draw_arc(c, 62.0, 0.0, TAU, 40, BLUE, 3.0)
	draw_arc(c, 115.0, 0.0, TAU, 56, DIM, 3.0)
	draw_circle(c + Vector2.from_angle(time * 0.35) * 115.0, 9.0, AMBER)


func _bars(o: Vector2) -> void:
	for i in 8:
		var h := 130.0 + sin(time * 0.6 + i * 1.7) * 25.0 + (i % 3) * 30.0
		draw_rect(Rect2(o + Vector2(28 + i * 59, 50), Vector2(38, 248)), DIM)
		draw_rect(Rect2(o + Vector2(28 + i * 59, 298 - h), Vector2(38, h)), GREEN if i != 5 else AMBER)


func _table(o: Vector2) -> void:
	for r in 9:
		var y := 52 + r * 29
		draw_rect(Rect2(o + Vector2(16, y), Vector2(110 + (r * 37) % 60, 12)), DIM.lightened(0.3))
		for c in 3:
			var w := 34 + (r * 13 + c * 29 + int(time)) % 40
			draw_rect(Rect2(o + Vector2(230 + c * 92, y), Vector2(w, 12)), BLUE if c < 2 else GREEN)


func _sweep(o: Vector2) -> void:
	var c := o + Vector2(256, 178)
	for r in [40.0, 80.0, 120.0]:
		draw_arc(c, r, 0.0, TAU, 48, DIM.lightened(0.2), 3.0)
	draw_line(c, c + Vector2.from_angle(time * 1.3) * 120.0, GREEN, 4.0)
	for i in 4:
		draw_circle(c + Vector2.from_angle(i * 1.9 + 0.4) * (45.0 + i * 20.0), 6.0, GREEN)
