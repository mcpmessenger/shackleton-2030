extends GdUnitTestSuite

## Permanent invariant check for all procedural AudioStreamWAV assets & static Conduction bus.

func test_all_generated_audio_streams_match_project_invariants() -> void:
	var proj_rate := int(ProjectSettings.get_setting("audio/driver/mix_rate", 44100))
	assert_int(AudioServer.get_bus_index("Conduction")).is_not_equal(-1)

	var da := DescentAudio.new()
	var sa := SurfaceAudio.new()
	var ma := MissionAudio.new()
	var lr := LunarlinkRadio.new()
	add_child(da)
	add_child(sa)
	add_child(ma)
	add_child(lr)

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
		["LunarlinkRadio._synth_player", lr._synth_player.stream],
	]

	for item in streams:
		var wav := item[1] as AudioStreamWAV
		assert_object(wav).is_not_null()
		var bytes := wav.data.size()
		var bpf := (2 if wav.format == AudioStreamWAV.FORMAT_16_BITS else 1) * (2 if wav.stereo else 1)
		assert_int(bytes % bpf).is_equal(0)
		assert_int(wav.mix_rate).is_equal(proj_rate)
		var frames := bytes / bpf
		if wav.loop_mode != AudioStreamWAV.LOOP_DISABLED:
			assert_int(wav.loop_begin).is_greater_equal(0)
			assert_int(wav.loop_end).is_less_equal(frames - 64)
			assert_int(wav.loop_begin).is_less(wav.loop_end)

	da.queue_free()
	sa.queue_free()
	ma.queue_free()
	lr.queue_free()
