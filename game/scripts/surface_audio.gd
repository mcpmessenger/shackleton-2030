extends Node
class_name SurfaceAudio

## Procedural audio for surface / EVA / rover / elevator:
## - CONDUCTION (low-pass/dry "Conduction" bus, contact-gated):
##   - Elevator motor hum (only while riding or standing on the platform)
##   - Rover drive hum (only while driving)
##   - Player footsteps (dry crunch conducted through frame; no companion footsteps)
## - RADIO (full fidelity "Master" bus):
##   - Action clicks, objective chimes

var _elev_player: AudioStreamPlayer
var _rover_player: AudioStreamPlayer
var _jetpack_player: AudioStreamPlayer
var _step_player: AudioStreamPlayer
var _action_player: AudioStreamPlayer
var _chime_player: AudioStreamPlayer
var _rng := RandomNumberGenerator.new()

# MCP-observable active flags
var elev_audio_active: bool = false
var rover_audio_active: bool = false
var jetpack_audio_active: bool = false
var step_audio_gated: bool = false
var companion_step_audio_active: bool = false


func _ready() -> void:
	_rng.seed = 9001
	var cond_bus := DescentAudio.ensure_conduction_bus()

	_elev_player = AudioStreamPlayer.new()
	_elev_player.bus = cond_bus
	_elev_player.stream = _make_hum_loop(64.0, 128.0, 2.0) # 2.0 s steady motor hum
	_elev_player.volume_db = -16.0
	add_child(_elev_player)

	_rover_player = AudioStreamPlayer.new()
	_rover_player.bus = cond_bus
	_rover_player.stream = _make_hum_loop(92.0, 184.0, 2.0) # 2.0 s steady drive hum
	_rover_player.volume_db = -80.0
	add_child(_rover_player)

	_jetpack_player = AudioStreamPlayer.new()
	_jetpack_player.bus = cond_bus
	_jetpack_player.stream = _make_hum_loop(52.0, 104.0, 2.0) # 2.0 s steady suit-conducted thruster rumble
	_jetpack_player.volume_db = -14.0
	add_child(_jetpack_player)

	_step_player = AudioStreamPlayer.new()
	_step_player.bus = cond_bus
	_step_player.stream = _make_step_stream()
	_step_player.volume_db = -10.0
	add_child(_step_player)

	_action_player = AudioStreamPlayer.new()
	_action_player.bus = "Master"
	_action_player.stream = _make_action_stream()
	_action_player.volume_db = -8.0
	add_child(_action_player)

	_chime_player = AudioStreamPlayer.new()
	_chime_player.bus = "Master"
	_chime_player.stream = _make_chime_stream()
	_chime_player.volume_db = -10.0
	add_child(_chime_player)


func set_elevator(on: bool, in_contact: bool = true) -> void:
	if not _elev_player:
		return
	var active := on and in_contact
	elev_audio_active = active
	if active:
		if not _elev_player.playing:
			_elev_player.play()
	else:
		if _elev_player.playing:
			_elev_player.stop()


func set_rover_speed(norm: float, in_contact: bool = true) -> void:
	if not _rover_player:
		return
	var active := in_contact and norm > 0.01
	rover_audio_active = active
	if not active:
		if _rover_player.playing:
			_rover_player.stop()
		return
	if not _rover_player.playing:
		_rover_player.play()
	_rover_player.pitch_scale = lerpf(0.85, 1.38, clampf(norm, 0.0, 1.0))
	_rover_player.volume_db = lerpf(-22.0, -10.0, clampf(norm, 0.0, 1.0))


func play_step(own_player: bool = true) -> void:
	if not own_player:
		companion_step_audio_active = false
		return
	step_audio_gated = true
	if _step_player:
		_step_player.pitch_scale = _rng.randf_range(0.90, 1.12)
		_step_player.play()


func set_step_gated(walking_on_ground: bool) -> void:
	step_audio_gated = walking_on_ground


func play_action() -> void:
	if _action_player:
		_action_player.play()


func play_chime() -> void:
	if _chime_player:
		_chime_player.play()


func set_jetpack_active(active: bool) -> void:
	jetpack_audio_active = active
	if not _jetpack_player:
		return
	if active:
		if not _jetpack_player.playing:
			_jetpack_player.play()
	else:
		if _jetpack_player.playing:
			_jetpack_player.stop()


func stop_all() -> void:
	set_elevator(false, false)
	set_rover_speed(0.0, false)
	set_jetpack_active(false)
	step_audio_gated = false


func _make_hum_loop(base_hz: float, harm_hz: float, dur_s: float) -> AudioStreamWAV:
	# >= 2.0 s steady motor hum at project mix_rate + 64 wrap frames past loop_end
	var mix_rate := DescentAudio._proj_mix_rate()
	var loop_frames := int(round(dur_s * float(mix_rate)))
	var tail_frames := 64
	var total_frames := loop_frames + tail_frames
	var data := PackedByteArray()
	data.resize(total_frames * 2)
	for i in range(loop_frames):
		var t := float(i) / float(mix_rate)
		var s := sin(t * TAU * base_hz) * 0.45 + sin(t * TAU * harm_hz) * 0.22
		var pcm := int(clampf(s, -0.90, 0.90) * 32767.0)
		data[i * 2] = pcm & 0xFF
		data[i * 2 + 1] = (pcm >> 8) & 0xFF
	for j in range(tail_frames):
		data[(loop_frames + j) * 2] = data[j * 2]
		data[(loop_frames + j) * 2 + 1] = data[j * 2 + 1]
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix_rate
	wav.stereo = false
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = loop_frames
	wav.data = data
	return wav


func _make_step_stream() -> AudioStreamWAV:
	var mix_rate := DescentAudio._proj_mix_rate()
	var samples := int(round(0.15 * float(mix_rate))) # 0.15 s dry regolith crunch conducted through frame
	var data := PackedByteArray()
	data.resize(samples * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var lp := 0.0
	var p_lp := pow(0.72, 16000.0 / float(mix_rate))
	for i in range(samples):
		var u := float(i) / float(samples)
		var env := exp(-u * 6.5) * sin(minf(u * 10.0, 1.0) * PI * 0.5)
		var n := rng.randf_range(-1.0, 1.0)
		lp = lp * p_lp + n * (1.0 - p_lp)
		var pcm := int(clampf(lp * env * 0.85, -0.90, 0.90) * 32767.0)
		data[i * 2] = pcm & 0xFF
		data[i * 2 + 1] = (pcm >> 8) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix_rate
	wav.stereo = false
	wav.data = data
	return wav


func _make_action_stream() -> AudioStreamWAV:
	var mix_rate := DescentAudio._proj_mix_rate()
	var samples := int(round(0.10 * float(mix_rate))) # 0.10 s crisp click
	var data := PackedByteArray()
	data.resize(samples * 2)
	for i in range(samples):
		var t := float(i) / float(mix_rate)
		var env := exp(-t * 32.0)
		var s := sin(t * TAU * 620.0) * 0.50 + sin(t * TAU * 1240.0) * 0.28
		var pcm := int(clampf(s * env, -0.90, 0.90) * 32767.0)
		data[i * 2] = pcm & 0xFF
		data[i * 2 + 1] = (pcm >> 8) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix_rate
	wav.stereo = false
	wav.data = data
	return wav


func _make_chime_stream() -> AudioStreamWAV:
	var mix_rate := DescentAudio._proj_mix_rate()
	var samples := int(round(0.20 * float(mix_rate)))
	var data := PackedByteArray()
	data.resize(samples * 2)
	for i in range(samples):
		var t := float(i) / float(mix_rate)
		var env := exp(-t * 14.0) * (1.0 - exp(-t * 160.0))
		var s := (sin(t * TAU * 880.0) * 0.50 + sin(t * TAU * 1320.0) * 0.25) * env
		var pcm := int(clampf(s * 0.80, -0.90, 0.90) * 32767.0)
		data[i * 2] = pcm & 0xFF
		data[i * 2 + 1] = (pcm >> 8) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix_rate
	wav.stereo = false
	wav.data = data
	return wav
