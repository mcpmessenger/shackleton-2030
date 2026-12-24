extends Node3D
## Mission Control room. Public interface: see ../INTEGRATION.md.

signal clip_finished(clip_id: String)
signal clip_started(clip_id: String)

const RoomBuilder := preload("room_builder.gd")
const TrackingBoard := preload("tracking_board.gd")
const TelemetryBoard := preload("telemetry_board.gd")
const CommsBoard := preload("comms_board.gd")
const ConsoleAtlas := preload("console_atlas.gd")

const MAIN_PX := Vector2i(1280, 720)
const BOARD_PX := Vector2i(640, 820)
const ATLAS_PX := Vector2i(1024, 640)
const MAX_LINES := 12
const BANNER_WIDTH_M := 6.4
const BANNER_PIXEL := 0.0022

## Volume of the video feed's own audio. -80 is silent.
@export_range(-80.0, 12.0) var feed_volume_db: float = -80.0:
	set(value):
		feed_volume_db = value
		if _player:
			_player.volume_db = value
## Redraw the small console monitors at 10 Hz. Turn off to save GPU time.
@export var animate_consoles: bool = true

var _clips: Dictionary = {}
var _current: String = ""
var _pending: String = ""
var _lines: Array = []
var _banner_text: String = ""
var _met: float = 0.0
var _telemetry: Dictionary = {}

var _built := false
var _main_vp: SubViewport
var _left_vp: SubViewport
var _right_vp: SubViewport
var _atlases: Array[SubViewport] = []
var _tracking: TrackingBoard
var _telemetry_board: TelemetryBoard
var _comms_board: CommsBoard
var _player: VideoStreamPlayer
var _clock_label: Label3D
var _banner_label: Label3D
var _main_dirty := true
var _left_dirty := true
var _right_dirty := true
var _ticks := 0


func _ready() -> void:
	set_process(false)
	_build_viewports()
	var textures: Array[Texture2D] = [
		_main_vp.get_texture(), _left_vp.get_texture(), _right_vp.get_texture(),
		_atlases[0].get_texture(), _atlases[1].get_texture()]
	var builder := RoomBuilder.new()
	builder.build(self, textures)
	_clock_label = builder.clock_label
	_banner_label = builder.banner_label
	var timer := Timer.new()
	timer.name = "RefreshTimer"
	timer.wait_time = 0.1
	timer.autostart = true
	timer.timeout.connect(_on_tick)
	add_child(timer)
	_built = true
	_apply_clock()
	_apply_banner()
	_on_tick()
	if _pending != "":
		var id := _pending
		_pending = ""
		play_clip.call_deferred(id)


# ---------------------------------------------------------------- interface

func register_clip(clip_id: String, path: String) -> void:
	_clips[clip_id] = path


func play_clip(clip_id: String) -> void:
	if not _built:
		_pending = clip_id
		return
	_halt_video()
	if not _clips.has(clip_id):
		return
	var stream := _load_stream(_clips[clip_id])
	if stream == null:
		push_warning("MissionControl: cannot load clip '%s' from %s" % [clip_id, _clips[clip_id]])
		return
	_player.stream = stream
	_player.position = Vector2.ZERO
	_player.size = Vector2(MAIN_PX)
	_player.play()
	if not _player.is_playing():
		push_warning("MissionControl: clip '%s' did not start" % clip_id)
		return
	_current = clip_id
	_tracking.visible = false
	_player.visible = true
	_main_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	set_process(true)  # only until the video size is known
	clip_started.emit(clip_id)


func stop_clip() -> void:
	_pending = ""
	if _built:
		_halt_video()


func set_telemetry(met_s: float, vehicle: String, phase: String, altitude_km: float,
		velocity_mps: float, propellant_pct: float, next_event: String) -> void:
	_telemetry = {
		"vehicle": vehicle, "phase": phase, "altitude_km": altitude_km,
		"velocity_mps": velocity_mps, "propellant_pct": propellant_pct,
		"next_event": next_event}
	_left_dirty = true
	_main_dirty = true
	set_clock(met_s)


func push_transcript(speaker: String, line: String) -> void:
	_lines.append([speaker, line])
	while _lines.size() > MAX_LINES:
		_lines.pop_front()
	_right_dirty = true


func set_event_banner(text: String) -> void:
	_banner_text = text
	if _built:
		_apply_banner()


func set_clock(met_s: float) -> void:
	if not is_finite(met_s):
		return
	if int(floorf(met_s)) != int(floorf(_met)):
		_left_dirty = true
		_main_dirty = true
	_met = met_s
	if _built:
		_apply_clock()


static func format_met(met_s: float) -> String:
	var total := int(floorf(met_s))
	var sign_text := "-" if total < 0 else "+"
	total = absi(total)
	return "T%s%02d:%02d:%02d" % [sign_text, total / 3600, (total / 60) % 60, total % 60]


# ---------------------------------------------------------------- internals

func _apply_clock() -> void:
	var text := format_met(_met)
	if _clock_label.text != text:
		_clock_label.text = text


func _apply_banner() -> void:
	_banner_label.text = _banner_text
	var width := ThemeDB.fallback_font.get_string_size(
		_banner_text, HORIZONTAL_ALIGNMENT_LEFT, -1, _banner_label.font_size).x
	_banner_label.pixel_size = minf(BANNER_PIXEL, BANNER_WIDTH_M / maxf(width, 1.0))


func _load_stream(path: String) -> VideoStream:
	if ResourceLoader.exists(path):
		return load(path) as VideoStream
	if FileAccess.file_exists(path) and path.get_extension().to_lower() == "ogv":
		var stream := VideoStreamTheora.new()
		stream.file = path
		return stream
	return null


func _halt_video() -> void:
	_current = ""
	set_process(false)
	_player.stop()
	_player.stream = null
	_player.visible = false
	_tracking.visible = true
	_main_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_main_dirty = true


func _on_video_finished() -> void:
	if _current == "":
		return
	var id := _current
	_halt_video()  # restore the board first, so a handler may start the next clip
	clip_finished.emit(id)


func _process(_delta: float) -> void:
	# Scale the video to cover the whole screen, cropping any overflow.
	var tex := _player.get_video_texture()
	if tex == null or tex.get_width() <= 0 or tex.get_height() <= 0:
		return
	var frame := Vector2(tex.get_width(), tex.get_height())
	var cover := maxf(MAIN_PX.x / frame.x, MAIN_PX.y / frame.y)
	_player.size = frame * cover
	_player.position = (Vector2(MAIN_PX) - _player.size) * 0.5
	set_process(false)


func _on_tick() -> void:
	if _main_dirty and _current == "":
		_main_dirty = false
		_tracking.met_s = _met
		_tracking.vehicle = _telemetry.get("vehicle", "")
		_tracking.phase = _telemetry.get("phase", "")
		_refresh(_main_vp, _tracking)
	if _left_dirty:
		_left_dirty = false
		_telemetry_board.data = _telemetry
		_telemetry_board.met_text = format_met(_met)
		_refresh(_left_vp, _telemetry_board)
	if _right_dirty:
		_right_dirty = false
		_comms_board.lines = _lines
		_refresh(_right_vp, _comms_board)
	if animate_consoles or _ticks == 0:
		for vp in _atlases:
			var atlas := vp.get_child(0) as ConsoleAtlas
			atlas.time = _ticks * 0.1
			_refresh(vp, atlas)
	_ticks += 1


func _refresh(vp: SubViewport, canvas: CanvasItem) -> void:
	canvas.queue_redraw()
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE


func _make_viewport(vp_name: String, size_px: Vector2i) -> SubViewport:
	var vp := SubViewport.new()
	vp.name = vp_name
	vp.size = size_px
	vp.disable_3d = true
	vp.gui_disable_input = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(vp)
	return vp


func _build_viewports() -> void:
	_main_vp = _make_viewport("MainViewport", MAIN_PX)
	var black := ColorRect.new()
	black.color = Color.BLACK
	black.size = Vector2(MAIN_PX)
	_main_vp.add_child(black)
	_tracking = TrackingBoard.new()
	_main_vp.add_child(_tracking)
	_player = VideoStreamPlayer.new()
	_player.name = "FeedPlayer"
	_player.expand = true
	_player.visible = false
	_player.volume_db = feed_volume_db
	_player.finished.connect(_on_video_finished)
	_main_vp.add_child(_player)

	_left_vp = _make_viewport("TelemetryViewport", BOARD_PX)
	_telemetry_board = TelemetryBoard.new()
	_left_vp.add_child(_telemetry_board)

	_right_vp = _make_viewport("CommsViewport", BOARD_PX)
	_comms_board = CommsBoard.new()
	_right_vp.add_child(_comms_board)

	for i in 2:
		var vp := _make_viewport("ConsoleViewport%d" % i, ATLAS_PX)
		var atlas := ConsoleAtlas.new()
		atlas.variant = i
		vp.add_child(atlas)
		_atlases.append(vp)
