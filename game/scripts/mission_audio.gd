# Mission-control audio & procedural engine rumble player for Wave 2 beats.
class_name MissionAudio
extends Node

signal caption_changed(text: String)

var _voice: AudioStreamPlayer
var _rumble: AudioStreamPlayer
var _puff: AudioStreamPlayer
var _rumble_stream: AudioStreamWAV
var _puff_stream: AudioStreamWAV
var _played: Dictionary = {}


func _ready() -> void:
	var cond_bus := DescentAudio.ensure_conduction_bus()
	_voice = AudioStreamPlayer.new()
	_voice.bus = "Master"
	_voice.volume_db = -1.5
	add_child(_voice)

	_rumble_stream = _make_rumble_loop()
	_rumble = AudioStreamPlayer.new()
	_rumble.bus = cond_bus
	_rumble.stream = _rumble_stream
	_rumble.volume_db = -30.0
	add_child(_rumble)

	_puff_stream = _make_puff_sound()
	_puff = AudioStreamPlayer.new()
	_puff.bus = cond_bus
	_puff.stream = _puff_stream
	_puff.volume_db = -16.0
	add_child(_puff)


func play_rcs_puff() -> void:
	if _puff and _puff_stream:
		_puff.play()


func play_callout(key: String, wav_path: String, caption_text: String, tag: String = "MC") -> void:
	if _played.has(key):
		return
	_played[key] = true
	caption_changed.emit(caption_text)
	print("[%s] CALLOUT key=%s caption=\"%s\"" % [tag, key, caption_text])
	if ResourceLoader.exists(wav_path):
		var s := ResourceLoader.load(wav_path) as AudioStream
		if s:
			_voice.stream = s
			_voice.play()


func set_rumble(level_0_to_1: float) -> void:
	if not _rumble:
		return
	if level_0_to_1 <= 0.02:
		if _rumble.playing:
			_rumble.stop()
	else:
		_rumble.volume_db = lerpf(-26.0, -7.5, clampf(level_0_to_1, 0.0, 1.0))
		if not _rumble.playing:
			_rumble.play()


func stop_all() -> void:
	if _voice and _voice.playing:
		_voice.stop()
	if _rumble and _rumble.playing:
		_rumble.stop()


func _make_rumble_loop() -> AudioStreamWAV:
	# 2.5 s (>= 2.0 s) deep conducted cabin rumble + 64 wrap frames past loop_end
	var mix_rate := DescentAudio._proj_mix_rate()
	var loop_frames := int(round(2.5 * float(mix_rate)))
	var tail_frames := 64
	var total_frames := loop_frames + tail_frames
	var data := PackedByteArray()
	data.resize(total_frames * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9001
	var lp := 0.0
	var lp2 := 0.0
	var p1 := pow(0.93, 16000.0 / float(mix_rate))
	var p2 := pow(0.87, 16000.0 / float(mix_rate))
	for i in range(loop_frames):
		lp = lp * p1 + rng.randf_range(-1.0, 1.0) * (1.0 - p1)
		lp2 = lp2 * p2 + lp * (1.0 - p2)
		var v := clampf(tanh(lp2 * 2.0) * 0.85, -0.90, 0.90)
		var pcm := int(v * 32767.0)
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


func _make_puff_sound() -> AudioStreamWAV:
	var mix_rate := DescentAudio._proj_mix_rate()
	var samples := int(round(0.25 * float(mix_rate))) # 0.25 s crisp cold-gas hiss
	var data := PackedByteArray()
	data.resize(samples * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4207
	var hp := 0.0
	var prev := 0.0
	var p_hp := pow(0.80, 16000.0 / float(mix_rate))
	for i in range(samples):
		var u := float(i) / float(samples)
		var env := sin(minf(u * 5.0, 1.0) * PI * 0.5) * (1.0 - u) * (1.0 - u)
		var n := rng.randf_range(-1.0, 1.0)
		hp = p_hp * (hp + n - prev)
		prev = n
		var pcm := int(clampf(hp * env * 0.65, -0.90, 0.90) * 32767.0)
		data[i * 2] = pcm & 0xFF
		data[i * 2 + 1] = (pcm >> 8) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix_rate
	wav.stereo = false
	wav.data = data
	return wav
