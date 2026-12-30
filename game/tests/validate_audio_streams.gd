extends SceneTree

func _init() -> void:
	var proj_rate := int(ProjectSettings.get_setting("audio/driver/mix_rate", 44100))
	var srv_rate := int(AudioServer.get_mix_rate())
	print("=== AUDIO STREAM VALIDATION (project mix_rate=%d, AudioServer mix_rate=%d) ===" % [proj_rate, srv_rate])

	var da := DescentAudio.new()
	var sa := SurfaceAudio.new()
	var ma := MissionAudio.new()
	root.add_child(da)
	root.add_child(sa)
	root.add_child(ma)
	da._ready()
	sa._ready()
	ma._ready()

	var streams: Array[Array] = [
		["DescentAudio._raptor_player", da._raptor_player.stream],
		["DescentAudio._creak_stream", da._creak_stream],
		["DescentAudio._rcs_puff_stream", da._rcs_puff_stream],
		["DescentAudio._thud_stream", da._thud_stream],
		["DescentAudio._chime_player", da._chime_player.stream],
		["SurfaceAudio._elev_player", sa._elev_player.stream],
		["SurfaceAudio._rover_player", sa._rover_player.stream],
		["SurfaceAudio._step_player", sa._step_player.stream],
		["SurfaceAudio._action_player", sa._action_player.stream],
		["SurfaceAudio._chime_player", sa._chime_player.stream],
		["MissionAudio._rumble_stream", ma._rumble_stream],
		["MissionAudio._puff_stream", ma._puff_stream],
	]

	var violations := 0
	for item in streams:
		var name_s: String = item[0]
		var wav := item[1] as AudioStreamWAV
		if wav == null:
			print("  [VIOLATION] %s: null or not AudioStreamWAV" % name_s)
			violations += 1
			continue
		var bytes := wav.data.size()
		var bytes_per_frame := (2 if wav.format == AudioStreamWAV.FORMAT_16_BITS else 1) * (2 if wav.stereo else 1)
		var whole_frames := (bytes % bytes_per_frame) == 0
		var frames := bytes / bytes_per_frame
		var loop_ok := true
		if wav.loop_mode != AudioStreamWAV.LOOP_DISABLED:
			loop_ok = (wav.loop_begin >= 0 and wav.loop_end <= frames - 64 and wav.loop_begin < wav.loop_end)
		var rate_ok := (wav.mix_rate == proj_rate)
		var status := "OK"
		if not whole_frames or not loop_ok or not rate_ok:
			status = "VIOLATION"
			violations += 1
		print("  [%s] %-28s fmt=%d stereo=%s rate=%d (proj=%d) bytes=%d frames=%d loop_mode=%d begin=%d end=%d" % [
			status, name_s, wav.format, str(wav.stereo), wav.mix_rate, proj_rate, bytes, frames, wav.loop_mode, wav.loop_begin, wav.loop_end
		])

	print("=== VALIDATION DONE: %d violation(s) ===" % violations)
	da.queue_free()
	sa.queue_free()
	ma.queue_free()
	quit(1 if violations > 0 else 0)
