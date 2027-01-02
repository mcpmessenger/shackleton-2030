class_name LunarlinkRadio
extends Node

## Earth Radio over Lunarlink: 3 live MP3 streams (HTTPClient) + in-code SYNTH fallback.

signal state_changed

const CHANNELS := [
	{"id": "COUNTRY", "name": "181.fm Kickin' Country", "url": "https://listen.181fm.com/181-kickincountry_128k.mp3"},
	{"id": "REGGAE", "name": "La Grosse Radio Reggae", "url": "http://hd.lagrosseradio.info/lagrosseradio-reggae-192.mp3"},
	{"id": "RAP", "name": "181.fm The Beat", "url": "https://listen.181fm.com/181-beat_128k.mp3"},
	{"id": "SYNTH", "name": "Lunarlink Ambient", "url": ""},
]
const CHUNK_TARGET_BYTES := 28672
const STALL_TIMEOUT_S := 5.0
const MAX_PENDING_CHUNKS := 4

var current_channel: String = "COUNTRY"
var is_playing: bool = false
var is_connecting: bool = false
var signal_lost: bool = false
var status_text: String = "STOPPED"
var volume: float = 0.75
var last_error: String = ""
var _duck_scale: float = 1.0

var _http: HTTPClient = null
var _req_sent: bool = false
var _resp_checked: bool = false
var _redirect_hops: int = 0
var _cur_host: String = ""
var _cur_port: int = 80
var _cur_use_tls: bool = false
var _cur_path: String = "/"
var _rx_buf: PackedByteArray = PackedByteArray()
var _pending_streams: Array[AudioStreamMP3] = []
var _stall_timer: float = 0.0
var _bytes_received: int = 0

var _player_a: AudioStreamPlayer
var _player_b: AudioStreamPlayer
var _synth_player: AudioStreamPlayer
var _active_slot: int = 0


func _ready() -> void:
	_player_a = AudioStreamPlayer.new()
	_player_a.bus = &"Radio"
	add_child(_player_a)

	_player_b = AudioStreamPlayer.new()
	_player_b.bus = &"Radio"
	add_child(_player_b)

	_synth_player = AudioStreamPlayer.new()
	_synth_player.bus = &"Radio"
	_synth_player.stream = _build_synth_loop()
	add_child(_synth_player)

	_apply_volume()


func _exit_tree() -> void:
	stop_radio()


func _apply_volume() -> void:
	var eff := volume * _duck_scale
	var db := -80.0 if eff <= 0.01 else linear_to_db(clampf(eff, 0.01, 1.0))
	if _player_a:
		_player_a.volume_db = db
	if _player_b:
		_player_b.volume_db = db
	if _synth_player:
		_synth_player.volume_db = db


func set_ducked(ducked: bool) -> void:
	var tgt := 0.16 if ducked else 1.0
	if absf(_duck_scale - tgt) < 0.01:
		return
	_duck_scale = tgt
	_apply_volume()


func is_ducked() -> bool:
	return _duck_scale < 0.5


func set_volume(v: float) -> void:
	volume = clampf(v, 0.0, 1.0)
	_apply_volume()
	state_changed.emit()


func adjust_volume(delta_v: float) -> void:
	set_volume(volume + delta_v)


func select_and_play(channel_id: String) -> void:
	var found := false
	var url := ""
	for ch in CHANNELS:
		if str(ch["id"]) == channel_id:
			found = true
			url = str(ch["url"])
			break
	if not found:
		return
	stop_radio()
	current_channel = channel_id
	signal_lost = false
	last_error = ""
	if url.is_empty():
		is_playing = true
		is_connecting = false
		status_text = "PLAYING · SYNTH"
		_synth_player.play()
		state_changed.emit()
		return
	_start_stream(url)


func force_stream_url(url: String) -> void:
	## Test hook: stream from a custom URL (e.g., invalid endpoint to verify SIGNAL LOST -> SYNTH fallback).
	stop_radio()
	current_channel = "COUNTRY"
	signal_lost = false
	last_error = ""
	_start_stream(url)


func toggle_play_stop() -> void:
	if is_playing or is_connecting:
		stop_radio()
	else:
		select_and_play(current_channel)


func stop_radio() -> void:
	is_playing = false
	is_connecting = false
	_req_sent = false
	_resp_checked = false
	_stall_timer = 0.0
	_rx_buf.clear()
	_pending_streams.clear()
	if _http != null:
		_http.close()
		_http = null
	if _player_a and _player_a.playing:
		_player_a.stop()
	if _player_b and _player_b.playing:
		_player_b.stop()
	if _synth_player and _synth_player.playing:
		_synth_player.stop()
	status_text = "STOPPED"
	state_changed.emit()


func _start_stream(url: String) -> void:
	_redirect_hops = 0
	is_connecting = true
	is_playing = false
	status_text = "CONNECTING · %s" % current_channel
	_connect_url(url)
	state_changed.emit()


func _connect_url(url: String) -> void:
	if _http != null:
		_http.close()
	_http = HTTPClient.new()
	_req_sent = false
	_resp_checked = false
	_stall_timer = 0.0
	_bytes_received = 0
	_rx_buf.clear()

	var use_tls := url.begins_with("https://")
	var rest := url.substr(8) if use_tls else (url.substr(7) if url.begins_with("http://") else url)
	var slash := rest.find("/")
	var host_port := rest if slash < 0 else rest.substr(0, slash)
	var path := "/" if slash < 0 else rest.substr(slash)
	var colon := host_port.find(":")
	var host := host_port if colon < 0 else host_port.substr(0, colon)
	var port := (443 if use_tls else 80) if colon < 0 else int(host_port.substr(colon + 1))

	_cur_host = host
	_cur_port = port
	_cur_use_tls = use_tls
	_cur_path = path

	var tls_opts := TLSOptions.client() if use_tls else null
	var err := _http.connect_to_host(host, port, tls_opts)
	if err != OK:
		_trigger_fallback("connect_err=%d" % err)


func _trigger_fallback(reason: String) -> void:
	last_error = reason
	if _http != null:
		_http.close()
		_http = null
	if _player_a and _player_a.playing:
		_player_a.stop()
	if _player_b and _player_b.playing:
		_player_b.stop()
	_pending_streams.clear()
	_rx_buf.clear()
	current_channel = "SYNTH"
	is_connecting = false
	is_playing = true
	signal_lost = true
	status_text = "SIGNAL LOST — SYNTH"
	if _synth_player and not _synth_player.playing:
		_synth_player.play()
	print("[RADIO] FALLBACK reason=%s -> SIGNAL LOST — SYNTH" % reason)
	state_changed.emit()


func _process(delta: float) -> void:
	_tick_stream(delta)
	_tick_playback()


func _tick_stream(delta: float) -> void:
	if _http == null:
		return
	_http.poll()
	var st := _http.get_status()
	match st:
		HTTPClient.STATUS_RESOLVING, HTTPClient.STATUS_CONNECTING, HTTPClient.STATUS_REQUESTING:
			_stall_timer += delta
			if _stall_timer > STALL_TIMEOUT_S:
				_trigger_fallback("timeout_status=%d" % st)
		HTTPClient.STATUS_CONNECTED:
			if not _req_sent:
				_req_sent = true
				var hdrs := PackedStringArray([
					"User-Agent: Shackleton2030/0.30.0",
					"Accept: audio/mpeg, */*",
					"Connection: keep-alive",
				])
				var err := _http.request(HTTPClient.METHOD_GET, _cur_path, hdrs)
				if err != OK:
					_trigger_fallback("request_err=%d" % err)
			else:
				_stall_timer += delta
				if _stall_timer > STALL_TIMEOUT_S:
					_trigger_fallback("eof_or_stall")
		HTTPClient.STATUS_BODY:
			if not _resp_checked:
				_resp_checked = true
				var code := _http.get_response_code()
				if code in [301, 302, 303, 307, 308]:
					var hdrs_dict := _http.get_response_headers_as_dictionary()
					var loc := str(hdrs_dict.get("Location", hdrs_dict.get("location", "")))
					if not loc.is_empty() and _redirect_hops < 3:
						_redirect_hops += 1
						_connect_url(loc)
						return
					_trigger_fallback("redirect_failed_%d" % code)
					return
				if code >= 400 or code == 0:
					_trigger_fallback("http_%d" % code)
					return
			var chunk := _http.read_response_body_chunk()
			if chunk.size() > 0:
				_stall_timer = 0.0
				_bytes_received += chunk.size()
				_rx_buf.append_array(chunk)
				if _rx_buf.size() >= CHUNK_TARGET_BYTES:
					_push_mp3_chunk()
			else:
				_stall_timer += delta
				if _stall_timer > STALL_TIMEOUT_S:
					_trigger_fallback("body_stall")
		HTTPClient.STATUS_CANT_CONNECT, HTTPClient.STATUS_CANT_RESOLVE, HTTPClient.STATUS_CONNECTION_ERROR, HTTPClient.STATUS_TLS_HANDSHAKE_ERROR, HTTPClient.STATUS_DISCONNECTED:
			_trigger_fallback("http_status=%d" % st)


func _find_mp3_sync(buf: PackedByteArray) -> int:
	var limit := buf.size() - 2
	for i in range(limit):
		if buf[i] == 0xFF and (buf[i + 1] & 0xE0) == 0xE0:
			return i
	return 0


func _push_mp3_chunk() -> void:
	var sync_idx := _find_mp3_sync(_rx_buf)
	var slice := _rx_buf.slice(sync_idx) if sync_idx > 0 else _rx_buf.duplicate()
	_rx_buf.clear()
	if slice.size() < 256:
		return
	var mp3 := AudioStreamMP3.new()
	mp3.data = slice
	mp3.loop = false
	if _pending_streams.size() < MAX_PENDING_CHUNKS:
		_pending_streams.append(mp3)
	if is_connecting:
		is_connecting = false
		is_playing = true
		status_text = "PLAYING · %s" % current_channel
		state_changed.emit()


func _tick_playback() -> void:
	if not is_playing or current_channel == "SYNTH":
		return
	var cur := _player_a if _active_slot == 0 else _player_b
	var nxt := _player_b if _active_slot == 0 else _player_a
	if not cur.playing and _pending_streams.size() > 0:
		var s: AudioStreamMP3 = _pending_streams.pop_front()
		nxt.stream = s
		nxt.play()
		_active_slot = 1 - _active_slot


func _build_synth_loop() -> AudioStreamWAV:
	var rate := maxi(16000, int(ProjectSettings.get_setting("audio/driver/mix_rate", 44100)))
	var dur_s := 4.0
	var loop_frames := int(roundi(float(rate) * dur_s))
	var tail_frames := 64
	var total_frames := loop_frames + tail_frames
	var data := PackedByteArray()
	data.resize(total_frames * 2)
	for i in range(loop_frames):
		var t := float(i) / float(rate)
		var env := 0.72 + 0.28 * sin(TAU * t / dur_s)
		# Warm ambient pad: A2 (110 Hz) + E3 (165 Hz) + A3 (220 Hz)
		var sig := (
			0.45 * sin(TAU * 110.0 * t)
			+ 0.30 * sin(TAU * 165.0 * t)
			+ 0.20 * sin(TAU * 220.0 * t)
		) * env * 0.42
		var sample := clampi(int(roundf(sig * 32767.0)), -32767, 32767)
		data[i * 2] = sample & 0xFF
		data[i * 2 + 1] = (sample >> 8) & 0xFF
	for j in range(tail_frames):
		data[(loop_frames + j) * 2] = data[j * 2]
		data[(loop_frames + j) * 2 + 1] = data[j * 2 + 1]
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = loop_frames
	return wav


func get_state() -> Dictionary:
	return {
		"channel": current_channel,
		"is_playing": is_playing,
		"is_connecting": is_connecting,
		"signal_lost": signal_lost,
		"status_text": status_text,
		"volume": volume,
		"bytes_received": _bytes_received,
		"last_error": last_error,
	}
