# Procedural audio bank for Wave 3A Powered Descent (Shackleton 2030).
# Distinct engine voices per FACTS.md:
# - Deep Raptor roar (1,000 m -> ~100 m)
# - Clean Raptor cutoff -> 0.5 s comparative quiet
# - Sharper, quieter hot-gas methox ring crackle (~100 m -> contact)
# - Silence + cooling-hull metallic creaks on safe contact
# - Heavy impact thud on crash
class_name DescentAudio
extends Node

var _raptor: AudioStreamPlayer
var _ring: AudioStreamPlayer
var _sfx: AudioStreamPlayer
var _chime: AudioStreamPlayer

var _creak_stream: AudioStreamWAV
var _thud_stream: AudioStreamWAV
var _chime_stream: AudioStreamWAV

var _raptor_active := false
var _ring_active := false
var _creak_mode := false
var _creak_timer := 0.0
var _creak_count := 0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 20300624

	_raptor = AudioStreamPlayer.new()
	_raptor.name = "RaptorRoar"
	_raptor.stream = _make_raptor_loop()
	_raptor.volume_db = -40.0
	add_child(_raptor)

	_ring = AudioStreamPlayer.new()
	_ring.name = "MethoxRingCrackle"
	_ring.stream = _make_ring_loop()
	_ring.volume_db = -40.0
	add_child(_ring)

	_sfx = AudioStreamPlayer.new()
	_sfx.name = "HullSfx"
	_sfx.volume_db = -6.0
	add_child(_sfx)

	_chime = AudioStreamPlayer.new()
	_chime.name = "CommsChime"
	_chime_stream = _make_chime()
	_chime.stream = _chime_stream
	_chime.volume_db = -10.0
	add_child(_chime)

	_creak_stream = _make_hull_creak()
	_thud_stream = _make_impact_thud()


func set_raptor(level: float) -> void:
	if not _raptor:
		return
	var lv := clampf(level, 0.0, 1.0)
	if lv <= 0.01:
		if _raptor.playing:
			_raptor.stop()
		_raptor_active = false
	else:
		_raptor.volume_db = lerpf(-22.0, -5.5, lv)
		if not _raptor.playing:
			_raptor.play()
		_raptor_active = true


func set_ring(level: float) -> void:
	if not _ring:
		return
	var lv := clampf(level, 0.0, 1.0)
	if lv <= 0.01:
		if _ring.playing:
			_ring.stop()
		_ring_active = false
	else:
		# Quieter and sharper than Raptor roar per SURFACE-ACT.md
		_ring.volume_db = lerpf(-28.0, -13.5, lv)
		_ring.pitch_scale = lerpf(0.88, 1.18, lv)
		if not _ring.playing:
			_ring.play()
		_ring_active = true


func play_chime() -> void:
	if _chime and _chime_stream:
		_chime.play()


func start_post_landing_silence() -> void:
	set_raptor(0.0)
	set_ring(0.0)
	_creak_mode = true
	_creak_count = 0
	_creak_timer = 1.6  # First silence beat before cooling hull ticks


func stop_post_landing_creaks() -> void:
	_creak_mode = false


func play_crash_thud() -> void:
	set_raptor(0.0)
	set_ring(0.0)
	_creak_mode = false
	if _sfx and _thud_stream:
		_sfx.stream = _thud_stream
		_sfx.volume_db = -3.0
		_sfx.play()


func stop_all() -> void:
	set_raptor(0.0)
	set_ring(0.0)
	_creak_mode = false
	if _sfx and _sfx.playing:
		_sfx.stop()


func _process(delta: float) -> void:
	if not _creak_mode:
		return
	_creak_timer -= delta
	if _creak_timer <= 0.0 and _creak_count < 8:
		_creak_count += 1
		if _sfx and _creak_stream:
			_sfx.stream = _creak_stream
			_sfx.volume_db = -14.0 - float(_creak_count) * 1.1
			_sfx.pitch_scale = _rng.randf_range(0.78, 1.32)
			_sfx.play()
		_creak_timer = _rng.randf_range(2.2, 4.4)


func _make_raptor_loop() -> AudioStreamWAV:
	var mix_rate := 16000
	var samples := 16000  # 1.0 s loop
	var data := PackedByteArray()
	data.resize(samples * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3001
	var lp1 := 0.0
	var lp2 := 0.0
	for i in range(samples):
		var t := float(i) / float(mix_rate)
		var n := rng.randf_range(-1.0, 1.0)
		lp1 = lp1 * 0.94 + n * 0.06
		lp2 = lp2 * 0.86 + lp1 * 0.14
		var sub := sin(TAU * 36.0 * t) * 0.34 + sin(TAU * 58.0 * t) * 0.22 + sin(TAU * 92.0 * t) * 0.10
		var v := clampf((lp2 * 4.0 + sub) * 0.62, -0.96, 0.96)
		var pcm := int(v * 32767.0)
		data[i * 2] = pcm & 0xFF
		data[i * 2 + 1] = (pcm >> 8) & 0xFF
	return _wav_from_pcm(data, mix_rate, true, samples)


func _make_ring_loop() -> AudioStreamWAV:
	var mix_rate := 16000
	var samples := 12000  # 0.75 s loop
	var data := PackedByteArray()
	data.resize(samples * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3007
	var hp := 0.0
	var prev := 0.0
	var bp := 0.0
	for i in range(samples):
		var t := float(i) / float(mix_rate)
		var n := rng.randf_range(-1.0, 1.0)
		# Sharper mid-high crackle: high-pass + gentle low-pass + burst modulation
		hp = 0.76 * (hp + n - prev)
		prev = n
		bp = bp * 0.48 + hp * 0.52
		var crackle := 0.55 + 0.45 * sin(TAU * 29.0 * t) * sin(TAU * 71.0 * t + 0.4)
		var buzz := sin(TAU * 165.0 * t) * 0.12
		var v := clampf((bp * 1.15 * crackle + buzz) * 0.58, -0.92, 0.92)
		var pcm := int(v * 32767.0)
		data[i * 2] = pcm & 0xFF
		data[i * 2 + 1] = (pcm >> 8) & 0xFF
	return _wav_from_pcm(data, mix_rate, true, samples)


func _make_hull_creak() -> AudioStreamWAV:
	var mix_rate := 16000
	var samples := 9600  # 0.60 s resonant stainless-steel cooling ping/creak
	var data := PackedByteArray()
	data.resize(samples * 2)
	for i in range(samples):
		var t := float(i) / float(mix_rate)
		var env := exp(-t * 8.5) * sin(minf(t * 95.0, 1.0) * PI * 0.5)
		var f1 := 312.0 - t * 28.0
		var f2 := 648.0 - t * 44.0
		var s := sin(TAU * f1 * t) * 0.55 + sin(TAU * f2 * t) * 0.30 + sin(TAU * 1040.0 * t) * 0.15
		var pcm := int(clampf(s * env * 0.55, -0.95, 0.95) * 32767.0)
		data[i * 2] = pcm & 0xFF
		data[i * 2 + 1] = (pcm >> 8) & 0xFF
	return _wav_from_pcm(data, mix_rate, false, samples)


func _make_impact_thud() -> AudioStreamWAV:
	var mix_rate := 16000
	var samples := 11200  # 0.70 s heavy low impact
	var data := PackedByteArray()
	data.resize(samples * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3099
	var lp := 0.0
	for i in range(samples):
		var t := float(i) / float(mix_rate)
		var env := exp(-t * 5.2) * minf(t * 120.0, 1.0)
		var n := rng.randf_range(-1.0, 1.0)
		lp = lp * 0.88 + n * 0.12
		var thump := sin(TAU * (62.0 - t * 38.0) * t) * 0.72
		var v := clampf((thump + lp * 2.2) * env * 0.85, -0.98, 0.98)
		var pcm := int(v * 32767.0)
		data[i * 2] = pcm & 0xFF
		data[i * 2 + 1] = (pcm >> 8) & 0xFF
	return _wav_from_pcm(data, mix_rate, false, samples)


func _make_chime() -> AudioStreamWAV:
	var mix_rate := 16000
	var samples := 3200  # 0.20 s calm two-tone SpaceX ops chime
	var data := PackedByteArray()
	data.resize(samples * 2)
	for i in range(samples):
		var t := float(i) / float(mix_rate)
		var env := exp(-t * 16.0) * minf(t * 200.0, 1.0)
		var freq := 740.0 if t < 0.085 else 987.77
		var pcm := int(clampf(sin(TAU * freq * t) * env * 0.42, -0.9, 0.9) * 32767.0)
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
