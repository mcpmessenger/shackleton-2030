extends Control
## Draws one display (640x480) in a quiet flight-instrument dialect: dark field,
## thin lines, plain technical type. Text and numbers only.

const W := 640.0
const H := 480.0
const PAGES := ["pfd", "systems", "camera", "dock"]
const C_BG := Color(0.012, 0.022, 0.034)
const C_LINE := Color(0.30, 0.42, 0.52)
const C_DIM := Color(0.46, 0.56, 0.64)
const C_TXT := Color(0.88, 0.93, 0.96)
const C_OK := Color(0.35, 0.90, 0.55)
const C_WARN := Color(1.0, 0.74, 0.20)
const C_CUE := Color(0.35, 0.82, 0.95)

const BALL_C := Vector2(320, 246)
const BALL_R := 150.0

const BALL_SHADER := """
shader_type canvas_item;
render_mode unshaded;
uniform vec3 axis_r = vec3(1.0, 0.0, 0.0);
uniform vec3 axis_u = vec3(0.0, 1.0, 0.0);
uniform vec3 axis_f = vec3(0.0, 0.0, 1.0);

float line_at(float dist, float width, float aa) {
	return 1.0 - smoothstep(width - aa, width + aa, dist);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	p.y = -p.y;
	float r2 = dot(p, p);
	float px = fwidth(p.x);
	float z = sqrt(max(1.0 - r2, 0.0));
	// world direction seen at this pixel: x = east, y = up, z = north
	vec3 d = p.x * axis_r + p.y * axis_u + z * axis_f;
	float lat = degrees(asin(clamp(d.y, -1.0, 1.0)));
	float lon = degrees(atan(d.x, d.z));
	float cl = max(length(d.xz), 0.001);
	float aa = clamp(degrees(px) / max(z, 0.25), 0.2, 3.0);
	vec3 col = lat >= 0.0 ? vec3(0.62, 0.71, 0.80) : vec3(0.16, 0.13, 0.11);
	vec3 ink = lat >= 0.0 ? vec3(0.05, 0.08, 0.12) : vec3(0.86, 0.84, 0.80);
	// pitch ladder: major every 30, minor every 10, ticks every 5
	float d10 = abs(mod(lat + 5.0, 10.0) - 5.0);
	float d30 = abs(mod(lat + 15.0, 30.0) - 15.0);
	float d5 = abs(mod(lat + 2.5, 5.0) - 2.5);
	float mer = abs(mod(lon + 15.0, 30.0) - 15.0) * cl;
	float near_mer = abs(mod(lon + 15.0, 30.0) - 15.0) * cl;
	float ladder = 0.0;
	if (abs(lat) < 85.0) {
		ladder = line_at(d10, 0.35, aa) * step(near_mer, 9.0);
		ladder = max(ladder, line_at(d5, 0.25, aa) * step(near_mer, 3.5));
		ladder = max(ladder, line_at(d30, 0.55, aa));
	}
	ladder = max(ladder, line_at(mer, 0.35, aa) * step(abs(lat), 80.0));
	col = mix(col, ink, ladder);
	col = mix(col, vec3(1.0), line_at(abs(lat), 0.9, aa));
	col *= 0.45 + 0.55 * z;
	float edge = 1.0 - smoothstep(1.0 - 2.0 * px, 1.0, sqrt(r2));
	COLOR = vec4(col, edge);
}
"""

var telemetry: Dictionary = {} # shared with the capsule
var page := "pfd"
var seat := "commander"
var font: Font
var ball: ColorRect
var overlay: Control
var video: TextureRect

func setup(shared: Dictionary, seat_id: String, start_page: String) -> void:
	telemetry = shared
	seat = seat_id
	page = start_page
	font = ThemeDB.fallback_font
	size = Vector2(W, H)
	ball = ColorRect.new()
	ball.name = "NavBall"
	ball.position = BALL_C - Vector2(BALL_R, BALL_R)
	ball.size = Vector2(BALL_R, BALL_R) * 2.0
	var sh := Shader.new()
	sh.code = BALL_SHADER
	var sm := ShaderMaterial.new()
	sm.shader = sh
	ball.material = sm
	add_child(ball)
	video = TextureRect.new()
	video.name = "Video"
	video.position = Vector2(40, 70)
	video.size = Vector2(560, 360)
	video.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	video.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	add_child(video)
	overlay = Control.new()
	overlay.name = "Overlay"
	overlay.size = size
	overlay.draw.connect(_draw_overlay)
	add_child(overlay)
	set_page(start_page)

func set_page(p: String) -> void:
	page = p
	ball.visible = page == "pfd"
	video.visible = page == "camera"
	refresh()

func attitude_axes() -> Array:
	var th := deg_to_rad(telemetry["pitch"])
	var ph := deg_to_rad(telemetry["roll"])
	var ps := deg_to_rad(telemetry["yaw"])
	var f := Vector3(cos(th) * sin(ps), sin(th), cos(th) * cos(ps))
	var r0 := Vector3(cos(ps), 0, -sin(ps))
	var u0 := Vector3(-sin(th) * sin(ps), cos(th), -sin(th) * cos(ps))
	return [r0 * cos(ph) - u0 * sin(ph), u0 * cos(ph) + r0 * sin(ph), f]

func refresh() -> void:
	if ball == null:
		return
	if page == "pfd":
		var a := attitude_axes()
		var sm := ball.material as ShaderMaterial
		sm.set_shader_parameter("axis_r", a[0])
		sm.set_shader_parameter("axis_u", a[1])
		sm.set_shader_parameter("axis_f", a[2])
	queue_redraw()
	overlay.queue_redraw()

# --- drawing helpers ---
func _text(ci: CanvasItem, pos: Vector2, s: String, px: int = 18, col: Color = C_TXT, align: int = 0) -> void:
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var off := 0.0 if align == 0 else (-w * 0.5 if align == 1 else -w)
	ci.draw_string(font, pos + Vector2(off, 0), s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, col)

func _box(ci: CanvasItem, r: Rect2, col: Color = C_LINE, width: float = 1.5) -> void:
	ci.draw_rect(r, col, false, width)

func _field(ci: CanvasItem, pos: Vector2, name_: String, value: String, col: Color = C_TXT, w: float = 130) -> void:
	_text(ci, pos, name_, 14, C_DIM)
	_text(ci, pos + Vector2(w, 26), value, 24, col, 2)
	ci.draw_line(pos + Vector2(0, 33), pos + Vector2(w, 33), C_LINE, 1.0)

func _met() -> String:
	var t := int(telemetry["met"])
	return "%03d:%02d:%02d" % [t / 3600, (t / 60) % 60, t % 60]

func _draw() -> void:
	draw_rect(Rect2(0, 0, W, H), C_BG)
	var titles := {"pfd": "PFD", "systems": "SYSTEMS", "camera": "CAMERA", "dock": "DOCK"}
	_text(self, Vector2(16, 32), titles[page], 24)
	_text(self, Vector2(320, 32), "MET " + _met(), 20, C_TXT, 1)
	_text(self, Vector2(624, 32), str(telemetry["state"]).to_upper(), 20, C_CUE, 2)
	draw_line(Vector2(10, 44), Vector2(630, 44), C_LINE, 1.5)
	for i in PAGES.size():
		var r := Rect2(12 + i * 156, 452, 148, 22)
		var sel: bool = PAGES[i] == page
		if sel:
			draw_rect(r, Color(0.16, 0.30, 0.40))
		_box(self, r)
		_text(self, r.position + Vector2(74, 17), titles[PAGES[i]], 15, C_TXT if sel else C_DIM, 1)

func _draw_overlay() -> void:
	match page:
		"pfd": _pfd(overlay)
		"systems": _systems(overlay)
		"camera": _camera(overlay)
		"dock": _dock(overlay)

func _pfd(ci: CanvasItem) -> void:
	var axes := attitude_axes()
	var r: Vector3 = axes[0]
	var u: Vector3 = axes[1]
	var f: Vector3 = axes[2]
	# ladder numbers, pinned to the ball
	var ps := deg_to_rad(telemetry["yaw"])
	for lat in [-60, -30, 30, 60]:
		for side in [-14.0, 14.0]:
			var lo: float = ps + deg_to_rad(side)
			var la := deg_to_rad(lat)
			var d := Vector3(cos(la) * sin(lo), sin(la), cos(la) * cos(lo))
			var z := d.dot(f)
			if z > 0.45:
				var p := BALL_C + Vector2(d.dot(r), -d.dot(u)) * BALL_R
				_text(ci, p + Vector2(0, 5), str(absi(lat)), 15, Color(0.05, 0.08, 0.12) if lat > 0 else C_TXT, 1)
	ci.draw_arc(BALL_C, BALL_R + 2, 0, TAU, 96, C_LINE, 2.0, true)
	# roll scale
	for deg in [-60, -45, -30, -20, -10, 0, 10, 20, 30, 45, 60]:
		var a := deg_to_rad(deg - 90.0)
		var v := Vector2(cos(a), sin(a))
		ci.draw_line(BALL_C + v * (BALL_R + 4), BALL_C + v * (BALL_R + (16 if deg % 30 == 0 else 10)), C_TXT, 1.5, true)
	var ra := deg_to_rad(-float(telemetry["roll"]) - 90.0)
	var tip := BALL_C + Vector2(cos(ra), sin(ra)) * (BALL_R + 3)
	var side_v := Vector2(-sin(ra), cos(ra))
	var out_v := Vector2(cos(ra), sin(ra))
	ci.draw_colored_polygon(PackedVector2Array([tip, tip + out_v * 16 + side_v * 8, tip + out_v * 16 - side_v * 8]), C_WARN)
	# fixed boresight symbol
	for seg in [[Vector2(-70, 0), Vector2(-26, 0)], [Vector2(26, 0), Vector2(70, 0)], [Vector2(-26, 0), Vector2(-13, 13)],
			[Vector2(-13, 13), Vector2(0, 0)], [Vector2(0, 0), Vector2(13, 13)], [Vector2(13, 13), Vector2(26, 0)]]:
		ci.draw_line(BALL_C + seg[0], BALL_C + seg[1], C_WARN, 3.0, true)
	_field(ci, Vector2(14, 70), "PITCH DEG", "%+06.1f" % telemetry["pitch"], C_TXT, 126)
	_field(ci, Vector2(14, 128), "ROLL DEG", "%+06.1f" % telemetry["roll"], C_TXT, 126)
	_field(ci, Vector2(14, 186), "YAW DEG", "%05.1f" % fposmod(telemetry["yaw"], 360.0), C_TXT, 126)
	_field(ci, Vector2(500, 70), "ALT KM", "%.1f" % telemetry["alt_km"], C_TXT, 126)
	_field(ci, Vector2(500, 128), "VEL M/S", "%d" % int(telemetry["vel_ms"]), C_TXT, 126)
	_field(ci, Vector2(500, 186), "ACCEL G", "%.2f" % telemetry["g"], C_WARN if telemetry["g"] > 2.8 else C_TXT, 126)
	var phase: String = {"pad": "PRELAUNCH", "ascent": "POWERED ASCENT", "coast": "COAST", "docked": "MATED OPS"}[telemetry["state"]]
	_text(ci, Vector2(14, 436), "PHASE  " + phase, 16, C_DIM)
	_text(ci, Vector2(626, 436), "ATT REF INRTL", 16, C_DIM, 2)

func _bar(ci: CanvasItem, pos: Vector2, name_: String, frac: float, value: String, col: Color = C_OK) -> void:
	_text(ci, pos + Vector2(0, 14), name_, 15, C_DIM)
	var r := Rect2(pos + Vector2(78, 2), Vector2(130, 14))
	ci.draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(frac, 0, 1), r.size.y)), Color(col, 0.55))
	_box(ci, r)
	_text(ci, pos + Vector2(292, 15), value, 17, C_TXT, 2)

func _node(ci: CanvasItem, r: Rect2, name_: String, live: bool) -> void:
	_box(ci, r, C_OK if live else C_LINE, 2.0 if live else 1.0)
	_text(ci, r.get_center() + Vector2(0, 5), name_, 14, C_TXT if live else C_DIM, 1)

func _systems(ci: CanvasItem) -> void:
	var t := telemetry
	_text(ci, Vector2(16, 68), "ELECTRICAL", 16, C_CUE)
	var deployed: bool = t["state"] in ["coast", "docked"]
	var bus_a: bool = t["bus_a"]
	var bus_b: bool = t["bus_b"]
	_node(ci, Rect2(16, 80, 92, 30), "ARRAY", deployed and t["array"])
	_node(ci, Rect2(124, 80, 92, 30), "BATT 1", t["batt_1"])
	_node(ci, Rect2(232, 80, 92, 30), "BATT 2", t["batt_2"])
	for x in [62, 170, 278]:
		ci.draw_line(Vector2(x, 110), Vector2(x, 130), C_LINE, 2)
	ci.draw_line(Vector2(62, 130), Vector2(278, 130), C_LINE, 2)
	_node(ci, Rect2(60, 140, 92, 30), "BUS A", bus_a)
	_node(ci, Rect2(188, 140, 92, 30), "BUS B", bus_b)
	ci.draw_line(Vector2(106, 130), Vector2(106, 140), C_OK if bus_a else C_LINE, 2)
	ci.draw_line(Vector2(234, 130), Vector2(234, 140), C_OK if bus_b else C_LINE, 2)
	_field(ci, Vector2(16, 184), "BUS A V", "%.1f" % (120.2 if bus_a else 0.0), C_TXT if bus_a else C_WARN, 92)
	_field(ci, Vector2(124, 184), "BUS B V", "%.1f" % (120.1 if bus_b else 0.0), C_TXT if bus_b else C_WARN, 92)
	_field(ci, Vector2(232, 184), "LOAD A", "%.1f" % t["load_a"], C_TXT, 92)
	_text(ci, Vector2(336, 68), "CABIN ATMOSPHERE", 16, C_CUE)
	_bar(ci, Vector2(336, 80), "PRESS", t["press_kpa"] / 110.0, "%.1f kPa" % t["press_kpa"])
	_bar(ci, Vector2(336, 108), "O2", t["o2_pct"] / 40.0, "%.1f %%" % t["o2_pct"])
	_bar(ci, Vector2(336, 136), "CO2", t["co2"] / 8.0, "%.1f mmHg" % t["co2"], C_OK if t["co2"] < 4.0 else C_WARN)
	_bar(ci, Vector2(336, 164), "TEMP", t["temp_c"] / 40.0, "%.1f C" % t["temp_c"])
	_bar(ci, Vector2(336, 192), "HUMID", t["rh"] / 100.0, "%d %%" % int(t["rh"]))
	ci.draw_line(Vector2(10, 244), Vector2(630, 244), C_LINE, 1.5)
	_text(ci, Vector2(16, 268), "CONSUMABLES", 16, C_CUE)
	_bar(ci, Vector2(16, 282), "O2 TANK", t["o2_tank"] / 100.0, "%d %%" % int(t["o2_tank"]))
	_bar(ci, Vector2(16, 310), "N2 TANK", 0.93, "93 %")
	_bar(ci, Vector2(16, 338), "WATER", 0.88, "88 %")
	_bar(ci, Vector2(16, 366), "BATTERY", t["batt_pct"] / 100.0, "%d %%" % int(t["batt_pct"]))
	_text(ci, Vector2(336, 268), "VEHICLE", 16, C_CUE)
	var rows := [["FWD HATCH", "OPEN" if t["hatch_fwd"] else "CLOSED", t["hatch_fwd"]],
		["SIDE HATCH", "OPEN" if t["hatch_side"] else "CLOSED", t["hatch_side"]],
		["SOLAR ARRAY", "DEPLOYED" if deployed else "STOWED", false],
		["TUNNEL", "MATED" if t["state"] == "docked" else "NONE", false],
		["CABIN FAN", "ON" if t["cabin_fan"] else "OFF", false]]
	for i in rows.size():
		var y := 294 + i * 28
		_text(ci, Vector2(336, y), rows[i][0], 15, C_DIM)
		_text(ci, Vector2(626, y), rows[i][1], 18, C_WARN if rows[i][2] else C_TXT, 2)
		ci.draw_line(Vector2(336, y + 7), Vector2(626, y + 7), Color(C_LINE, 0.5), 1)
	_text(ci, Vector2(16, 436), "CB CLOSED  %d / %d" % [t["cb_closed"], t["cb_total"]], 16, C_DIM)

func _camera(ci: CanvasItem) -> void:
	var feed: Dictionary = telemetry["feed"]
	_box(ci, Rect2(38, 68, 564, 364))
	if video.texture == null:
		for i in 9:
			ci.draw_line(Vector2(40 + i * 70, 70), Vector2(40 + i * 70, 430), Color(C_LINE, 0.18), 1)
		for i in 6:
			ci.draw_line(Vector2(40, 70 + i * 72), Vector2(600, 70 + i * 72), Color(C_LINE, 0.18), 1)
		_text(ci, Vector2(320, 258), "NO SIGNAL", 34, C_WARN, 1)
	_text(ci, Vector2(48, 92), "CAM %d  %s" % [feed["index"] + 1, str(feed["id"]).to_upper().replace("_", " ")], 18)
	_text(ci, Vector2(592, 92), "LIVE" if feed["playing"] else "STBY", 18, C_OK if feed["playing"] else C_DIM, 2)

func _dock(ci: CanvasItem) -> void:
	var t := telemetry
	var live: bool = t["state"] == "docked" or t["dock_external"]
	var c := Vector2(230, 248)
	var col := C_TXT if live else Color(C_DIM, 0.5)
	for rad in [52, 104, 168]:
		ci.draw_arc(c, rad, 0, TAU, 72, C_LINE, 1.5, true)
	ci.draw_line(c - Vector2(180, 0), c + Vector2(180, 0), C_LINE, 1)
	ci.draw_line(c - Vector2(0, 180), c + Vector2(0, 180), C_LINE, 1)
	var err := Vector2(t["align_x"], -t["align_y"])
	var target := c + (err * 30.0).limit_length(160.0)
	var rng: float = t["range_m"]
	var half := clampf(120.0 / maxf(rng, 1.0), 18.0, 90.0)
	var tcol := C_OK if live and err.length() < 0.5 else (C_WARN if live else col)
	_box(ci, Rect2(target - Vector2(half, half), Vector2(half, half) * 2), tcol, 2.0)
	ci.draw_line(target - Vector2(half + 20, 0), target + Vector2(half + 20, 0), tcol, 2.5, true)
	ci.draw_line(target - Vector2(0, half + 20), target + Vector2(0, half + 20), tcol, 2.5, true)
	ci.draw_arc(c, 8, 0, TAU, 24, C_TXT, 2.0, true)
	_field(ci, Vector2(470, 70), "RANGE M", "%.2f" % rng if live else "---", col, 156)
	_field(ci, Vector2(470, 128), "RATE M/S", "%+.3f" % -t["rate_ms"] if live else "---", col, 156)
	_field(ci, Vector2(470, 186), "ALIGN X DEG", "%+.2f" % t["align_x"] if live else "---", col, 156)
	_field(ci, Vector2(470, 244), "ALIGN Y DEG", "%+.2f" % t["align_y"] if live else "---", col, 156)
	_field(ci, Vector2(470, 302), "ROLL ERR DEG", "%+.2f" % t["align_roll"] if live else "---", col, 156)
	var status := "STANDBY"
	if live:
		status = "HARD DOCK" if rng <= 0.005 else ("CONTACT" if rng < 0.15 else ("FINAL APPROACH" if rng < 5.0 else "APPROACH"))
	_box(ci, Rect2(470, 380, 156, 46), C_OK if live else C_LINE, 2.0)
	_text(ci, Vector2(548, 409), status, 18, C_OK if live else C_DIM, 1)
