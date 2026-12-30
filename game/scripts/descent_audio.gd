extends Node
class_name DescentAudio

## Procedural audio for powered descent:
## - Raptor burn rumble (CONDUCTION: low-pass/dry, belted only, >=2s aperiodic loop, fades over 2s at cutoff)
## - Terminal descent settle sequence (CONDUCTION: sparse creak ticks + 2-4 soft RCS puffs, event-scheduled)
## - Touchdown thud & post-landing hull creaks (CONDUCTION)
## - Guidance chime (RADIO: full fidelity)

const CONDUCTION_BUS := "Conduction"

var _raptor_player: AudioStreamPlayer
var _creak_player: AudioStreamPlayer
var _thud_player: AudioStreamPlayer
var _rcs_puff_player: AudioStreamPlayer
var _chime_player: AudioStreamPlayer

var _creak_stream: AudioStreamWAV
var _thud_stream: AudioStreamWAV
var _rcs_puff_stream: AudioStreamWAV

var _rng := RandomNumberGenerator.new()

# Raptor fade state
var _raptor_fading: bool = false
var _raptor_fade_t: float = 0.0
var _raptor_fade_dur: float = 2.0
var _raptor_fade_start_db: float = -7.0

# Settle sequence (replaces old periodic ring loop)
var _settle_active: bool = false
var _settle_elapsed: float = 0.0
var _settle_next_tick_t: float = 0.0
var _settle_puff_times: Array[float] = []
var _settle_puff_idx: int = 0
var _settle_event_log: Array[Dictionary] = []

# Post-landing sparse creaks
var _post_landing: bool = false
var _creak_timer: float = 0.0
var _next_creak_in: float = 3.2
var _creaks_remaining: int = 0

# Conduction gate (belted in cabin) + MCP-observable active flags
var _conduction_contact: bool = true
var raptor_active: bool = false
var settle_active: bool = false


static func ensure_conduction_bus() -> String:
	return CONDUCTION_BUS if AudioServer.get_bus_index(CONDUCTION_BUS) != -1 else "Master"


static func _proj_mix_rate() -> int:
	return int(ProjectSettings.get_setting("audio/driver/mix_rate", 44100))


func _ready() -> void:
	_rng.seed = 20300624
	var cond_bus := ensure_conduction_bus()

	_raptor_player = AudioStreamPlayer.new()
	_raptor_player.bus = cond_bus
	_raptor_player.stream = _make_raptor_loop()
	_raptor_player.volume_db = -80.0
	add_child(_raptor_player)

	_creak_stream = _make_creak_stream()
	_creak_player = AudioStreamPlayer.new()
	_creak_player.bus = cond_bus
	_creak_player.stream = _creak_stream
	_creak_player.volume_db = -11.0
	add_child(_creak_player)

	_rcs_puff_stream = _make_rcs_puff_stream()
	_rcs_puff_player = AudioStreamPlayer.new()
	_rcs_puff_player.bus = cond_bus
	_rcs_puff_player.stream = _rcs_puff_stream
	_rcs_puff_player.volume_db = -16.0
	add_child(_rcs_puff_player)

	_thud_stream = _make_thud_stream()
	_thud_player = AudioStreamPlayer.new()
	_thud_player.bus = cond_bus
	_thud_player.stream = _thud_stream
	_thud_player.volume_db = -4.0
	add_child(_thud_player)

	_chime_player = AudioStreamPlayer.new()
	_chime_player.bus = "Master"
	_chime_player.stream = _make_chime_stream()
	_chime_player.volume_db = -9.0
	add_child(_chime_player)


func set_conduction_contact(in_contact: bool) -> void:
	_conduction_contact = in_contact
	if not _conduction_contact:
		if _raptor_player and _raptor_player.playing:
			_raptor_player.stop()
		raptor_active = false
		_raptor_fading = false


func _process(delta: float) -> void:
	if _raptor_fading and _raptor_player:
		_raptor_fade_t += delta
		var u := clampf(_raptor_fade_t / maxf(_raptor_fade_dur, 0.05), 0.0, 1.0)
		_raptor_player.volume_db = lerpf(_raptor_fade_start_db, -60.0, u)
		if u >= 1.0 or not _conduction_contact:
			_raptor_fading = false
			_raptor_player.stop()
			raptor_active = false

	if _settle_active:
		_settle_elapsed += delta
		if _settle_elapsed >= _settle_next_tick_t:
			var pitch := _rng.randf_range(0.75, 1.30)
			if _conduction_contact and _creak_player:
				_creak_player.pitch_scale = pitch
				_creak_player.volume_db = _rng.randf_range(-16.0, -11.0)
				_creak_player.play()
			var ev := {"type": "creak_tick", "t": snappedf(_settle_elapsed, 0.01), "pitch": snappedf(pitch, 0.01)}
			_settle_event_log.append(ev)
			print("[AUDIO] SETTLE_EVENT type=creak_tick t=%.2f pitch=%.2f" % [_settle_elapsed, pitch])
			_settle_next_tick_t = _settle_elapsed + _rng.randf_range(1.5, 4.0)

		if _settle_puff_idx < _settle_puff_times.size() and _settle_elapsed >= _settle_puff_times[_settle_puff_idx]:
			var puff_pitch := _rng.randf_range(0.82, 1.20)
			if _conduction_contact and _rcs_puff_player:
				_rcs_puff_player.pitch_scale = puff_pitch
				_rcs_puff_player.volume_db = _rng.randf_range(-18.0, -14.0)
				_rcs_puff_player.play()
			var pev := {"type": "rcs_puff", "t": snappedf(_settle_elapsed, 0.01), "pitch": snappedf(puff_pitch, 0.01)}
			_settle_event_log.append(pev)
			print("[AUDIO] SETTLE_EVENT type=rcs_puff t=%.2f pitch=%.2f" % [_settle_elapsed, puff_pitch])
			_settle_puff_idx += 1

	if _post_landing and _creaks_remaining > 0:
		_creak_timer += delta
		if _creak_timer >= _next_creak_in:
			_creak_timer = 0.0
			_next_creak_in = _rng.randf_range(2.2, 5.2)
			_creaks_remaining -= 1
			if _conduction_contact and _creak_player:
				_creak_player.pitch_scale = _rng.randf_range(0.80, 1.22)
				_creak_player.volume_db = _rng.randf_range(-15.0, -10.0)
				_creak_player.play()


func set_raptor(level: float) -> void:
	if not _raptor_player:
		return
	if level <= 0.01 or not _conduction_contact:
		_raptor_fading = false
		if _raptor_player.playing:
			_raptor_player.stop()
		raptor_active = false
		return
	_raptor_fading = false
	if not _raptor_player.playing:
		_raptor_player.play()
	_raptor_player.volume_db = lerpf(-26.0, -7.0, clampf(level, 0.0, 1.0))
	raptor_active = true


func fade_raptor_out(duration: float = 2.0) -> void:
	if not _raptor_player or not _raptor_player.playing:
		raptor_active = false
		_raptor_fading = false
		return
	_raptor_fading = true
	_raptor_fade_t = 0.0
	_raptor_fade_dur = maxf(duration, 0.1)
	_raptor_fade_start_db = _raptor_player.volume_db


func start_settle_sequence() -> void:
	_settle_active = true
	settle_active = true
	_settle_elapsed = 0.0
	_settle_event_log.clear()
	_settle_next_tick_t = _rng.randf_range(0.4, 1.4)
	# Schedule 2-4 soft RCS puffs at irregular times across the ~11.5s terminal descent
	_settle_puff_times.clear()
	var puff_count := _rng.randi_range(2, 4)
	var t_cursor := _rng.randf_range(1.2, 2.6)
	for _i in range(puff_count):
		_settle_puff_times.append(t_cursor)
		t_cursor += _rng.randf_range(2.1, 3.6)
	_settle_puff_idx = 0


func stop_settle_sequence() -> void:
	_settle_active = false
	settle_active = false


func get_settle_event_log() -> Array[Dictionary]:
	return _settle_event_log.duplicate()


## Compatibility wrapper for legacy callers (replaces old periodic ring loop with settle sequence)
func set_ring(level: float) -> void:
	if level <= 0.01:
		stop_settle_sequence()
	elif not _settle_active:
		start_settle_sequence()


func start_post_landing_silence() -> void:
	stop_settle_sequence()
	set_raptor(0.0)
	if _conduction_contact and _thud_player:
		_thud_player.play()
	_post_landing = true
	_creak_timer = 0.0
	_next_creak_in = 1.6
	_creaks_remaining = 5


func play_crash_thud() -> void:
	stop_settle_sequence()
	set_raptor(0.0)
	if _conduction_contact and _thud_player:
		_thud_player.volume_db = 0.0
		_thud_player.play()


func play_chime() -> void:
	if _chime_player:
		_chime_player.play()


func stop_all() -> void:
	_post_landing = false
	_raptor_fading = false
	stop_settle_sequence()
	set_raptor(0.0)


func _make_raptor_loop() -> AudioStreamWAV:
	# 2.5 s (>= 2.0 s) deep conducted rumble + 64 wrap frames past loop_end so interpolators never read OOB
	var mix_rate := _proj_mix_rate()
	var loop_frames := int(round(2.5 * float(mix_rate)))
	var tail_frames := 64
	var total_frames := loop_frames + tail_frames
	var data := PackedByteArray()
	data.resize(total_frames * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1001
	var lp1 := 0.0
	var lp2 := 0.0
	var p1 := pow(0.94, 16000.0 / float(mix_rate))
	var p2 := pow(0.88, 16000.0 / float(mix_rate))
	for i in range(loop_frames):
		var n := rng.randf_range(-1.0, 1.0)
		lp1 = lp1 * p1 + n * (1.0 - p1)
		lp2 = lp2 * p2 + lp1 * (1.0 - p2)
		var s := tanh(lp2 * 2.2) * 0.88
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


func _make_rcs_puff_stream() -> AudioStreamWAV:
	# 0.28 s soft filtered-noise cold-gas puff (no periodic modulation, no constant tone)
	var mix_rate := _proj_mix_rate()
	var samples := int(round(0.28 * float(mix_rate)))
	var data := PackedByteArray()
	data.resize(samples * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3003
	var lp := 0.0
	var hp := 0.0
	var prev := 0.0
	var p_hp := pow(0.72, 16000.0 / float(mix_rate))
	var p_lp := pow(0.65, 16000.0 / float(mix_rate))
	for i in range(samples):
		var u := float(i) / float(samples)
		var env := sin(minf(u * 4.5, 1.0) * PI * 0.5) * pow(1.0 - u, 1.8)
		var n := rng.randf_range(-1.0, 1.0)
		hp = p_hp * (hp + n - prev)
		prev = n
		lp = lp * p_lp + hp * (1.0 - p_lp)
		var pcm := int(clampf(lp * env * 0.70, -0.90, 0.90) * 32767.0)
		data[i * 2] = pcm & 0xFF
		data[i * 2 + 1] = (pcm >> 8) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix_rate
	wav.stereo = false
	wav.data = data
	return wav


func _make_creak_stream() -> AudioStreamWAV:
	var mix_rate := _proj_mix_rate()
	var samples := int(round(0.60 * float(mix_rate))) # 0.60 s metallic thermal settle tick
	var data := PackedByteArray()
	data.resize(samples * 2)
	for i in range(samples):
		var t := float(i) / float(mix_rate)
		var env := exp(-t * 9.5) * (1.0 - exp(-t * 90.0))
		var glide := 1.0 - 0.14 * (t / 0.60)
		var s := (
			sin(t * TAU * 185.0 * glide) * 0.45 +
			sin(t * TAU * 310.0 * glide) * 0.30 +
			sin(t * TAU * 540.0 * glide) * 0.18
		) * env
		var pcm := int(clampf(s * 0.85, -0.90, 0.90) * 32767.0)
		data[i * 2] = pcm & 0xFF
		data[i * 2 + 1] = (pcm >> 8) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix_rate
	wav.stereo = false
	wav.data = data
	return wav


func _make_thud_stream() -> AudioStreamWAV:
	var mix_rate := _proj_mix_rate()
	var samples := int(round(0.70 * float(mix_rate))) # 0.70 s
	var data := PackedByteArray()
	data.resize(samples * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4004
	var lp := 0.0
	var p_lp := pow(0.86, 16000.0 / float(mix_rate))
	for i in range(samples):
		var t := float(i) / float(mix_rate)
		var env := exp(-t * 7.5)
		var n := rng.randf_range(-1.0, 1.0)
		lp = lp * p_lp + n * (1.0 - p_lp)
		var tone := sin(t * TAU * (52.0 * exp(-t * 3.0))) * 0.65
		var s := (tone + lp * 0.50) * env
		var pcm := int(clampf(s * 0.88, -0.90, 0.90) * 32767.0)
		data[i * 2] = pcm & 0xFF
		data[i * 2 + 1] = (pcm >> 8) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix_rate
	wav.stereo = false
	wav.data = data
	return wav


func _make_chime_stream() -> AudioStreamWAV:
	var mix_rate := _proj_mix_rate()
	var samples := int(round(0.20 * float(mix_rate))) # 0.20 s
	var data := PackedByteArray()
	data.resize(samples * 2)
	for i in range(samples):
		var t := float(i) / float(mix_rate)
		var env := exp(-t * 14.0) * (1.0 - exp(-t * 160.0))
		var s := (sin(t * TAU * 880.0) * 0.55 + sin(t * TAU * 1320.0) * 0.25) * env
		var pcm := int(clampf(s * 0.80, -0.90, 0.90) * 32767.0)
		data[i * 2] = pcm & 0xFF
		data[i * 2 + 1] = (pcm >> 8) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix_rate
	wav.stereo = false
	wav.data = data
	return wav
