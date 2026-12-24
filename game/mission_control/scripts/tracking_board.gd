extends Node2D
## World map, ground track and vehicle marker. The track is illustrative
## (a fixed 28.5 degree orbit driven by MET), not an ephemeris.

const SIZE := Vector2(1280, 720)
const MAP := Rect2(40, 70, 1200, 610)
const PERIOD := 5560.0
# Coarse coastlines as longitude, latitude pairs.
const LAND: Array = [
	[-168,66, -140,70, -95,72, -62,58, -55,50, -75,38, -81,25, -97,26, -97,18, -83,9, -106,23, -124,40, -135,58, -165,55],
	[-80,8, -60,11, -35,-6, -40,-22, -58,-38, -68,-55, -74,-45, -71,-18, -81,-4],
	[-17,15, -6,36, 11,37, 33,31, 43,12, 51,11, 40,-15, 28,-34, 18,-34, 12,-6, 9,4, -8,5],
	[-10,36, -9,43, -2,49, 9,55, 5,61, 25,71, 70,73, 140,73, 180,66, 160,60, 142,47, 122,39, 122,30, 108,18, 104,9, 98,8, 90,22, 80,7, 72,20, 57,25, 43,13, 35,30, 27,37, 12,44, 3,43],
	[114,-22, 130,-12, 142,-11, 153,-26, 147,-38, 131,-32, 115,-35],
	[-45,60, -22,70, -30,83, -60,80, -52,68],
]

var met_s := 0.0
var vehicle := ""
var phase := ""


func _pt(lon: float, lat: float) -> Vector2:
	return MAP.position + Vector2((lon + 180.0) / 360.0 * MAP.size.x, (90.0 - lat) / 180.0 * MAP.size.y)


func _track(t: float) -> Vector2:
	var u := maxf(t, 0.0)
	var lon := wrapf(-80.6 + 360.0 * u / PERIOD - 360.0 * u / 86164.0, -180.0, 180.0)
	var lat := 28.5 * sin(TAU * u / PERIOD + PI * 0.5)
	return _pt(lon, lat)


func _path(from_s: float, to_s: float, color: Color, width: float, dashed: bool) -> void:
	var steps := int((to_s - from_s) / 60.0)
	var prev := _track(from_s)
	for i in range(1, steps + 1):
		var next := _track(from_s + i * 60.0)
		if absf(next.x - prev.x) < MAP.size.x * 0.5 and (not dashed or i % 2 == 0):
			draw_line(prev, next, color, width)
		prev = next


func _draw() -> void:
	var font := ThemeDB.fallback_font
	draw_rect(Rect2(Vector2.ZERO, SIZE), Color(0.015, 0.035, 0.07))
	for lon in range(-180, 181, 30):
		draw_line(_pt(lon, 90), _pt(lon, -90), Color(0.1, 0.2, 0.32), 1.0)
	for lat in range(-90, 91, 30):
		draw_line(_pt(-180, lat), _pt(180, lat), Color(0.1, 0.2, 0.32), 1.0)
	for shape in LAND:
		var poly := PackedVector2Array()
		for i in range(0, shape.size(), 2):
			poly.append(_pt(shape[i], shape[i + 1]))
		draw_colored_polygon(poly, Color(0.07, 0.17, 0.22))
		poly.append(poly[0])
		draw_polyline(poly, Color(0.25, 0.6, 0.7), 2.0)
	var now := maxf(met_s, 0.0)
	_path(now, now + PERIOD, Color(0.5, 0.6, 0.75), 2.0, true)
	if now > 0.0:
		_path(maxf(now - PERIOD, 0.0), now, Color(1.0, 0.72, 0.2), 4.0, false)
	var p := _track(now)
	draw_circle(p, 8.0, Color(1.0, 0.95, 0.8))
	draw_arc(p, 18.0, 0.0, TAU, 32, Color(1.0, 0.72, 0.2), 3.0)
	draw_string(font, Vector2(40, 48), "TRACKING", HORIZONTAL_ALIGNMENT_LEFT, -1, 36, Color(0.6, 0.85, 1.0))
	draw_string(font, Vector2(520, 48), ("%s   %s" % [vehicle, phase]).strip_edges(),
		HORIZONTAL_ALIGNMENT_RIGHT, 720, 30, Color(0.85, 0.9, 1.0))
