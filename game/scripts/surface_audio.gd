# Procedural audio bank for Wave 3B Surface & EVA (Shackleton 2030).
# - Elevator motor hum (stately 35 m ride)
# - Subtle regolith boot step crunch (transmitted through suit frame)
# - Rover wheel/motor hum
# - Calm SpaceX ops chime + sample/deploy click
class_name SurfaceAudio
extends Node

var _elev: AudioStreamPlayer
var _rover: AudioStreamPlayer
var _sfx: AudioStreamPlayer
var _chime: AudioStreamPlayer

var _step_stream: AudioStreamWAV
var _action_stream: AudioStreamWAV
var _chime_stream: AudioStreamWAV
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 20300625

	_elev = AudioStreamPlayer.new()
	_elev.name = "ElevatorHum"
	_elev.stream = _make_hum_loop(64.0, 128.0, 9600)
	_elev.volume_db = -30.0
	add_child(_elev)

	_rover = AudioStreamPlayer.new()
	_rover.name = "RoverDriveHum"
	_rover.stream = _make_hum_loop(92.0, 184.0, 8000)
	_rover.volume_db = -32.0
	add_child(_rover)

	_sfx = AudioStreamPlayer.new()
	_sfx.name = "SuitSfx"
	_sfx.volume_db = -10.0
	add_child(_sfx)

	_chime = AudioStreamPlayer.new()
	_chime.name = "CommsChime"
	_chime_stream = _make_chime()
	_chime.stream = _chime_stream
	_chime.volume_db = -10.0
	add_child(_chime)

	_step_stream = _make_step()
	_action_stream = _make_action_click()


func set_elevator(active: bool) -> void:
	if not _elev:
		return
	if active:
		_elev.volume_db = -15.0
		if not _elev.playing:
			_elev.play()
	elif _elev.playing:
		_elev.stop()


func set_rover_speed(speed_norm: float) -> void:
	if not _rover:
		return
	var sp := clampf(speed_norm, 0.0, 1.0)
	if sp <= 0.05:
		if _rover.playing:
			_rover.stop()
	else:
		_rover.volume_db = lerpf(-24.0, -14.0, sp)
		_rover.pitch_scale = lerpf(0.85, 1.35, sp)
		if not _rover.playing:
			_rover.play()


func play_step() -> void:
	if _sfx and _step_stream:
		_sfx.stream = _step_stream
		_sfx.volume_db = -15.0
		_sfx.pitch_scale = _rng.randf_range(0.92, 1.08)
		_sfx.play()


func play_action() -> void:
	if _sfx and _action_stream:
		_sfx.stream = _action_stream
		_sfx.volume_db = -11.0
		_sfx.pitch_scale = 1.0
		_sfx.play()


func play_chime() -> void:
	if _chime and _chime_stream:
		_chime.play()


func stop_all() -> void:
	set_elevator(false)
	set_rover_speed(0.0)


func _make_hum_loop(f1: float, f2: float, samples: int) -> AudioStreamWAV:
	var mix_rate := 16000
	var data := PackedByteArray()
	data.resize(samples * 2)
	for i in range(samples):
		var t := float(i) / float(mix_rate)
		var v := (sin(TAU * f1 * t) * 0.52 + sin(TAU * f2 * t) * 0.28 + sin(TAU * (f2 * 1.5) * t) * 0.10) * 0.48
		var pcm := int(clampf(v, -0.95, 0.95) * 32767.0)
		data[i * 2] = pcm & 0xFF
		data[i * 2 + 1] = (pcm >> 8) & 0xFF
	return _wav_from_pcm(data, mix_rate, true, samples)


func _make_step() -> AudioStreamWAV:
	var mix_rate := 16000
	var samples := 2400
	var data := PackedByteArray()
	data.resize(samples * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3104
	var lp := 0.0
	for i in range(samples):
		var t := float(i) / float(mix_rate)
		var env := exp(-t * 24.0) * minf(t * 140.0, 1.0)
		lp = lp * 0.78 + rng.randf_range(-1.0, 1.0) * 0.22
		var v := clampf((lp * 1.8 + sin(TAU * 75.0 * t) * 0.35) * env * 0.65, -0.9, 0.9)
		var pcm := int(v * 32767.0)
		data[i * 2] = pcm & 0xFF
		data[i * 2 + 1] = (pcm >> 8) & 0xFF
	return _wav_from_pcm(data, mix_rate, false, samples)


func _make_action_click() -> AudioStreamWAV:
	var mix_rate := 16000
	var samples := 1600
	var data := PackedByteArray()
	data.resize(samples * 2)
	for i in range(samples):
		var t := float(i) / float(mix_rate)
		var env := exp(-t * 36.0)
		var v := sin(TAU * 520.0 * t) * env * 0.45
		var pcm := int(clampf(v, -0.9, 0.9) * 32767.0)
		data[i * 2] = pcm & 0xFF
		data[i * 2 + 1] = (pcm >> 8) & 0xFF
	return _wav_from_pcm(data, mix_rate, false, samples)


func _make_chime() -> AudioStreamWAV:
	var mix_rate := 16000
	var samples := 3200
	var data := PackedByteArray()
	data.resize(samples * 2)
	for i in range(samples):
		var t := float(i) / float(mix_rate)
		var env := exp(-t * 16.0) * minf(t * 200.0, 1.0)
		var freq := 740.0 if t < 0.085 else 987.77
		var pcm := int(clampf(sin(TAU * freq * t) * env * 0.40, -0.9, 0.9) * 32767.0)
		data[i * 2] = pcm & 0xFF
		data[i * 2 + 1] = (pcm >> 8) & 0xFF
	return _wav_from_pcm(data, mix_rate, false, samples)


func _wav_from_pcm(data: PackedByteArray, mix_rate: int, looped: bool, loop_end: int) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix_rate
	wav.stereo = false
	if looped:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_end = loop_end
	wav.data = data
	return wav
