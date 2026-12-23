# Mission-control audio & procedural engine rumble player for Wave 2 beats.
class_name MissionAudio
extends Node

signal caption_changed(text: String)

var _voice: AudioStreamPlayer
var _rumble: AudioStreamPlayer
var _rumble_stream: AudioStreamWAV
var _played: Dictionary = {}


func _ready() -> void:
	_voice = AudioStreamPlayer.new()
	_voice.volume_db = -1.5
	add_child(_voice)

	_rumble_stream = _make_rumble_loop()
	_rumble = AudioStreamPlayer.new()
	_rumble.stream = _rumble_stream
	_rumble.volume_db = -30.0
	add_child(_rumble)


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
	var mix_rate := 16000
	var samples := 8000 # 0.5 s seamless filtered noise loop
	var data := PackedByteArray()
	data.resize(samples * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9001
	var lp := 0.0
	for i in range(samples):
		var t := float(i) / float(mix_rate)
		lp = lp * 0.92 + rng.randf_range(-1.0, 1.0) * 0.08
		var low := sin(TAU * 42.0 * t) * 0.35 + sin(TAU * 68.0 * t) * 0.18
		var v := clampf((lp * 2.1 + low) * 0.55, -0.95, 0.95)
		var pcm := int(v * 32767.0)
		data[i * 2] = pcm & 0xFF
		data[i * 2 + 1] = (pcm >> 8) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix_rate
	wav.stereo = false
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_end = samples
	wav.data = data
	return wav
