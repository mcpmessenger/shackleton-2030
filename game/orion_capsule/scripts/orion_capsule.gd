extends Node3D
## Orion crew module interior. Public contract: see INTEGRATION.md.
## Origin = centre of the cabin floor, forward = -Z.

signal hatch_forward_opened
signal hatch_forward_closed
signal button_pressed(id: String)
signal display_page_changed(seat: String, page: String)

const Mats := preload("orion_mats.gd")
const Geo := preload("orion_geo.gd")
const Shell := preload("orion_shell.gd")
const Seats := preload("orion_seats.gd")
const PanelBuild := preload("orion_panel.gd")
const Hatches := preload("orion_hatches.gd")
const Display := preload("orion_display.gd")
const Page := preload("orion_page.gd")

const STATES := ["pad", "ascent", "coast", "docked"]
const DISPLAY_SEATS := {"left": "commander", "center": "pilot", "right": "specialist"}
const START_PAGES := {"left": "pfd", "center": "systems", "right": "dock"}
const LIGHT_MODES := ["warm", "white", "low"]
const HATCH_SECONDS := 2.2

## clip_id -> video path (Ogg Theora .ogv). The integrator fills this in.
@export var camera_clips: Dictionary = {}
## Feed shown for each flight state (also the CAM SEL cycle).
@export var state_feeds: Dictionary = {"pad": "pad", "ascent": "booster_sep", "coast": "service_module", "docked": "docking"}
@export var auto_show_feed := true
@export var feed_volume_db := -80.0
@export var display_resolution := Vector2i(640, 480)
@export var click_stream: AudioStream
@export_flags_3d_physics var control_collision_layer := 1 << 19
@export var build_wall_collision := true
@export var ascent_shadows := true
@export var mouse_debug := false

var telemetry: Dictionary = {}
var controls: Dictionary = {}
var displays: Dictionary = {} # seat -> display node

var _mats = Mats.new()
var _hinges: Dictionary = {}
var _hatch_open := {"forward": false, "side": false}
var _hatch_tweens := {}
var _hatch_bodies := {}
var _video: VideoStreamPlayer
var _feeds: Array = []
var _strip_mat: StandardMaterial3D
var _clock := 0.0
var _phase_time := 0.0
var _light_time := 0.0
var _dock_auto := true
var _held_by_mouse := ""

func _init() -> void:
	telemetry = {
		"state": "pad", "met": 0.0, "pitch": 90.0, "roll": 0.0, "yaw": 90.0,
		"alt_km": 0.0, "vel_ms": 0.0, "g": 1.0,
		"press_kpa": 101.3, "o2_pct": 21.0, "co2": 2.1, "temp_c": 22.0, "rh": 45.0,
		"o2_tank": 99.0, "batt_pct": 100.0, "load_a": 0.0,
		"bus_a": true, "bus_b": true, "batt_1": true, "batt_2": true, "array": false,
		"hatch_fwd": false, "hatch_side": false, "cabin_fan": false, "cb_closed": 0, "cb_total": 0,
		"range_m": 20.0, "rate_ms": 0.0, "align_x": 1.6, "align_y": -1.1, "align_roll": 0.8, "dock_external": false,
		"feed": {"index": 0, "id": "pad", "playing": false},
	}

func _ready() -> void:
	var interior := Node3D.new()
	interior.name = "Interior"
	add_child(interior)
	var shell := Shell.new()
	shell.build(interior, _mats)
	Seats.new().build(interior, _mats)
	var panel := PanelBuild.new()
	panel.build(interior, _mats, self)
	_hinges = Hatches.new().build(interior, _mats)
	_build_displays(panel)
	_build_light_strips(interior)
	_build_collision(interior)
	_build_click()
	for key in ["pad", "ascent", "coast", "docked"]:
		if state_feeds.has(key):
			_feeds.append(state_feeds[key])
	_set_light_mode(0)
	_sync_switches()
	_update_telemetry(0.0)
	_redraw_all()

# ------------------------------------------------------------------ build
func _build_displays(panel) -> void:
	var root := Node3D.new()
	root.name = "Displays"
	add_child(root)
	for side in ["left", "center", "right"]:
		var seat: String = DISPLAY_SEATS[side]
		var d := Display.new()
		d.name = "Display" + side.capitalize()
		d.transform = panel.facets[side] * Transform3D(Basis.IDENTITY, Vector3(0, PanelBuild.DISPLAY_Y, PanelBuild.SLAB_FRONT + 0.0045))
		root.add_child(d)
		d.build(telemetry, seat, START_PAGES[side], PanelBuild.DISPLAY_SIZE, display_resolution)
		displays[seat] = d
	_video = VideoStreamPlayer.new()
	_video.name = "FeedPlayer"
	_video.size = Vector2(2, 2)
	_video.position = Vector2(-10, -10)
	_video.expand = true
	_video.volume_db = feed_volume_db
	displays["pilot"].viewport.add_child(_video)
	_video.finished.connect(_on_video_finished)

func _build_light_strips(parent: Node3D) -> void:
	_strip_mat = _mats.unique("cap_white")
	_strip_mat.emission_enabled = true
	var g := Geo.new()
	for deg in [62.0, 118.0]:
		for z in [-0.45, 0.45]:
			g.rbox(_strip_mat, Transform3D(Basis(Vector3.BACK, deg_to_rad(deg - 90.0)), Shell.point(z, deg, 0.035)), Vector3(0.07, 0.022, 0.55), 0.009, 1)
	var mi := g.commit(parent, "LightStrips")
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _build_collision(parent: Node3D) -> void:
	if not build_wall_collision:
		return
	var shell_mesh: MeshInstance3D = parent.get_node("Shell")
	var body := StaticBody3D.new()
	body.name = "WallCollision"
	var cs := CollisionShape3D.new()
	var shape: ConcavePolygonShape3D = shell_mesh.mesh.create_trimesh_shape()
	shape.backface_collision = true
	cs.shape = shape
	body.add_child(cs)
	parent.add_child(body)
	for key in _hinges:
		var hinge: Node3D = _hinges[key]
		var door: MeshInstance3D = hinge.get_node("Door")
		var db := AnimatableBody3D.new()
		db.name = "DoorBody"
		db.sync_to_physics = false
		var dcs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		var bounds := door.mesh.get_aabb()
		box.size = bounds.size
		dcs.shape = box
		dcs.position = bounds.get_center()
		db.add_child(dcs)
		hinge.add_child(db)
		_hatch_bodies[key] = db

func _build_click() -> void:
	if click_stream == null:
		var rate := 22050
		var bytes := PackedByteArray()
		bytes.resize(int(rate * 0.025) * 2)
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		for i in bytes.size() / 2:
			var env := exp(-float(i) / (rate * 0.003))
			bytes.encode_s16(i * 2, int((rng.randf_range(-1, 1) * 0.6 + sin(i * TAU * 2400.0 / rate) * 0.4) * env * 14000))
		var wav := AudioStreamWAV.new()
		wav.format = AudioStreamWAV.FORMAT_16_BITS
		wav.mix_rate = rate
		wav.data = bytes
		click_stream = wav
	$ClickPlayer.stream = click_stream

# ------------------------------------------------------------------ public API
func set_flight_state(state: String) -> void:
	if not state in STATES:
		push_warning("OrionCapsule: unknown flight state '%s'" % state)
		return
	if state == telemetry["state"]:
		return
	telemetry["state"] = state
	_phase_time = 0.0
	match state:
		"pad":
			telemetry["met"] = 0.0
		"docked":
			_dock_auto = not telemetry["dock_external"]
			if _dock_auto:
				telemetry.merge({"range_m": 20.0, "align_x": 1.6, "align_y": -1.1, "align_roll": 0.8}, true)
	var feed: String = state_feeds.get(state, "")
	if feed != "":
		_select_feed(maxi(_feeds.find(feed), 0), feed)
	$Lights/SunShaft.shadow_enabled = ascent_shadows and state == "ascent"
	_update_telemetry(0.0)
	_redraw_all()

func set_attitude(pitch_deg: float, roll_deg: float, yaw_deg: float) -> void:
	telemetry["pitch"] = pitch_deg
	telemetry["roll"] = roll_deg
	telemetry["yaw"] = yaw_deg
	for d in displays.values():
		if d.page_node.page == "pfd":
			d.redraw()

## Play a registered clip on the feed display (the pilot's / centre display).
func play_camera_feed(clip_id: String) -> void:
	var i := _feeds.find(clip_id)
	if i < 0:
		_feeds.append(clip_id)
		i = _feeds.size() - 1
	_select_feed(i, clip_id)
	if auto_show_feed and telemetry["feed"]["playing"]:
		set_display_page("pilot", "camera")
	_redraw_all()

func register_camera_clip(clip_id: String, path: String) -> void:
	camera_clips[clip_id] = path

## seat: "commander", "pilot", "specialist"; page: "pfd", "systems", "camera", "dock".
func set_display_page(seat: String, page: String) -> void:
	if not displays.has(seat) or not page in Page.PAGES:
		push_warning("OrionCapsule: bad display page '%s' / '%s'" % [seat, page])
		return
	var d = displays[seat]
	if d.page_node.page == page:
		return
	d.page_node.set_page(page)
	d.redraw()
	display_page_changed.emit(seat, page)

func get_display_page(seat: String) -> String:
	return displays[seat].page_node.page

## Optional: drive the DOCK page from the real HLS motion. Call every frame while approaching.
func set_dock_telemetry(range_m: float, rate_mps: float, align_x_deg: float, align_y_deg: float, roll_err_deg: float = 0.0) -> void:
	_dock_auto = false
	telemetry.merge({"dock_external": true, "range_m": range_m, "rate_ms": rate_mps,
		"align_x": align_x_deg, "align_y": align_y_deg, "align_roll": roll_err_deg}, true)

## Press a control by id (same effect as a physical push). False if unknown or blocked.
func press_control(id: String) -> bool:
	if not controls.has(id):
		return false
	return controls[id].press()

## Release a held control (only the push-to-talk button cares).
func release_control(id: String) -> void:
	if controls.has(id):
		controls[id].release()

## Id of the nearest control hit by a world-space ray, or "".
func raycast_control(from: Vector3, direction: Vector3, max_distance: float = 2.0) -> String:
	var best := ""
	var best_d := max_distance
	var dir := direction.normalized()
	for id in controls:
		var d: float = controls[id].ray_distance(from, dir)
		if d >= 0.0 and d <= best_d:
			best_d = d
			best = id
	return best

func get_control_ids() -> Array:
	return controls.keys()

func set_forward_hatch(open: bool) -> void:
	_set_hatch("forward", open)

func set_side_hatch(open: bool) -> void:
	_set_hatch("side", open)

func is_forward_hatch_open() -> bool:
	return _hatch_open["forward"]

# ------------------------------------------------------------------ controls
func register_control(c) -> void:
	controls[c.id] = c
	c.activated.connect(_on_control)

func _on_control(c) -> void:
	_click_at(c.global_position)
	match c.id:
		"cabin_light":
			_set_light_mode(c.index)
		"page_left", "page_center", "page_right":
			var seat: String = DISPLAY_SEATS[c.id.trim_prefix("page_")]
			var i := Page.PAGES.find(get_display_page(seat))
			set_display_page(seat, Page.PAGES[(i + 1) % Page.PAGES.size()])
		"feed_select":
			if get_display_page("pilot") != "camera":
				set_display_page("pilot", "camera")
				_select_feed(telemetry["feed"]["index"], telemetry["feed"]["id"])
			else:
				var n: int = (telemetry["feed"]["index"] + 1) % _feeds.size()
				_select_feed(n, _feeds[n])
		"hatch_fwd":
			_set_hatch("forward", not _hatch_open["forward"])
		"hatch_side":
			_set_hatch("side", not _hatch_open["side"])
		"las_guard":
			if not c.on: # closing the cover returns the switch to safe
				controls["las_arm"].set_on(false)
	_sync_switches()
	_update_telemetry(0.0)
	_redraw_all()
	button_pressed.emit(c.id)

func _sync_switches() -> void:
	for pair in [["bus_a", "pwr_bus_a"], ["bus_b", "pwr_bus_b"], ["batt_1", "pwr_batt_1"],
			["batt_2", "pwr_batt_2"], ["array", "pwr_array"], ["cabin_fan", "cabin_fan"]]:
		telemetry[pair[0]] = controls[pair[1]].on
	var total := 0
	var closed := 0
	for id in controls:
		if controls[id].kind == "breaker":
			total += 1
			closed += 1 if controls[id].on else 0
	telemetry["cb_total"] = total
	telemetry["cb_closed"] = closed
	telemetry["load_a"] = (18.0 + closed * 0.9) if telemetry["bus_a"] else 0.0

func _click_at(pos: Vector3) -> void:
	$ClickPlayer.global_position = pos
	$ClickPlayer.play()

# ------------------------------------------------------------------ hatches
func _set_hatch(which: String, open: bool) -> void:
	if _hatch_open[which] == open:
		return
	_hatch_open[which] = open
	var forward := which == "forward"
	telemetry["hatch_fwd" if forward else "hatch_side"] = open
	var lamp = controls["hatch_fwd" if forward else "hatch_side"]
	lamp.set_on(open, false)
	var angle := (-95.0 if forward else 100.0) if open else 0.0
	if _hatch_tweens.has(which) and _hatch_tweens[which].is_valid():
		_hatch_tweens[which].kill()
	var tw := create_tween()
	tw.tween_property(_hinges[which], "rotation:y", deg_to_rad(angle), HATCH_SECONDS).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if forward:
		tw.tween_callback(func() -> void:
			if open:
				hatch_forward_opened.emit()
			else:
				hatch_forward_closed.emit())
	_hatch_tweens[which] = tw
	_redraw_all()

# ------------------------------------------------------------------ camera feed
func _select_feed(index: int, id: String) -> void:
	if _video == null:
		return # not in the tree yet
	telemetry["feed"] = {"index": index, "id": id, "playing": false}
	_video.stop()
	_video.stream = null
	var path: String = camera_clips.get(id, "")
	if path != "":
		var stream: VideoStream = null
		if ResourceLoader.exists(path):
			stream = load(path) as VideoStream
		elif FileAccess.file_exists(path) and path.get_extension().to_lower() == "ogv":
			var theora := VideoStreamTheora.new()
			theora.file = path
			stream = theora
		if stream == null:
			push_warning("OrionCapsule: cannot play clip '%s' at %s (needs Ogg Theora .ogv)" % [id, path])
		else:
			_video.stream = stream
			_video.play()
			telemetry["feed"]["playing"] = true
	_update_video_textures()

func _on_video_finished() -> void:
	telemetry["feed"]["playing"] = false # last frame stays on screen
	_redraw_all()

func _update_video_textures() -> void:
	var tex: Texture2D = _video.get_video_texture() if _video.stream else null
	for d in displays.values():
		d.page_node.video.texture = tex

# ------------------------------------------------------------------ lights
func _set_light_mode(i: int) -> void:
	var mode: String = LIGHT_MODES[i]
	var color: Color = {"warm": Color(1.0, 0.93, 0.84), "white": Color(0.91, 0.95, 1.0), "low": Color(1.0, 0.55, 0.38)}[mode]
	var level: float = {"warm": 1.0, "white": 1.15, "low": 0.2}[mode]
	for n in ["CabinFore", "CabinAft"]:
		var l: OmniLight3D = $Lights.get_node(n)
		l.light_color = color
		l.light_energy = 0.85 * level
	_strip_mat.albedo_color = color
	_strip_mat.emission = color
	_strip_mat.emission_energy_multiplier = 1.4 * level

# ------------------------------------------------------------------ per frame
func _update_telemetry(delta: float) -> void:
	var t := telemetry
	var state: String = t["state"]
	_phase_time += delta
	if state != "pad":
		t["met"] += delta
	var s := _phase_time
	match state:
		"pad":
			t.merge({"alt_km": 0.0, "vel_ms": 0.0, "g": 1.0, "press_kpa": 101.3, "o2_pct": 21.0, "temp_c": 22.0, "batt_pct": 100.0}, true)
		"ascent": # cosmetic profile, about eight minutes to orbit
			var k := clampf(t["met"] / 490.0, 0.0, 1.0)
			t.merge({"alt_km": 160.0 * (1.0 - pow(1.0 - k, 1.8)), "vel_ms": 7800.0 * pow(k, 1.35),
				"g": 1.2 + 1.3 * smoothstep(0.0, 0.25, k) + 0.5 * smoothstep(0.55, 0.95, k),
				"press_kpa": lerpf(101.3, 70.3, smoothstep(0.0, 0.3, k)), "o2_pct": lerpf(21.0, 26.5, k), "temp_c": 22.0 + 2.5 * k}, true)
		"coast":
			t.merge({"alt_km": 185.0, "vel_ms": 7790.0, "g": 0.0, "press_kpa": 70.3, "o2_pct": 26.5, "temp_c": 21.5, "batt_pct": 96.0}, true)
		"docked":
			t.merge({"g": 0.0, "press_kpa": 70.3, "o2_pct": 27.0, "temp_c": 21.8, "batt_pct": 94.0}, true)
			if _dock_auto:
				var k := clampf(s / 45.0, 0.0, 1.0)
				var rng := 20.0 * pow(1.0 - k, 1.6)
				t["rate_ms"] = 0.0 if k >= 1.0 else 20.0 * 1.6 * pow(1.0 - k, 0.6) / 45.0
				t["range_m"] = rng
				var damp := pow(1.0 - k, 1.5)
				t["align_x"] = 1.6 * damp * cos(s * 0.35)
				t["align_y"] = -1.1 * damp * cos(s * 0.27)
				t["align_roll"] = 0.8 * damp
	t["co2"] = 2.1 + 0.15 * sin(_light_time * 0.11) + (0.0 if controls.has("ecls_scrub") and controls["ecls_scrub"].on else 2.4)

func _process(delta: float) -> void:
	_light_time += delta
	_update_telemetry(delta)
	var shaft: SpotLight3D = $Lights/SunShaft
	if telemetry["state"] == "ascent":
		shaft.rotation.y = -PI / 2 + sin(_light_time * 0.23) * 0.22
		shaft.rotation.x = -0.45 + sin(_light_time * 0.17) * 0.12
		shaft.light_energy = 1.6 + 0.25 * sin(_light_time * 3.1)
	else:
		shaft.light_energy = 0.7
	if telemetry["feed"]["playing"]:
		_update_video_textures()
		for d in displays.values():
			if d.page_node.page == "camera":
				d.redraw()
	_clock += delta
	if _clock >= 0.1: # instruments refresh at 10 Hz
		_clock = 0.0
		_redraw_all()

func _redraw_all() -> void:
	for d in displays.values():
		d.redraw()

func _unhandled_input(event: InputEvent) -> void:
	if not mouse_debug or not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	if event.pressed:
		_held_by_mouse = raycast_control(cam.project_ray_origin(event.position), cam.project_ray_normal(event.position), 5.0)
		press_control(_held_by_mouse)
	else:
		release_control(_held_by_mouse)
