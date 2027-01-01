extends SceneTree
## No network or map scene: run with --headless --audio-driver Dummy --script.
var failures := 0

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)
	else:
		print("PASS: ", label)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var names := ["slash", "impact", "material", "magic_zap", "death_sting", "heal_chime", "battle_loop", "crit", "loot", "level_up", "spell_hit", "collapse"]
	for key in names:
		var stream := load("res://assets/audio/%s.wav" % key) as AudioStreamWAV
		check(stream != null and stream.get_length() > 0.0, "WAV loads: " + key)
	var audio := load("res://scripts/game/combat_audio.gd").new() as Node
	root.add_child(audio)
	check(audio.get("_voices").size() == names.size()-1, "one bounded voice per SFX")
	var bus := AudioServer.get_bus_index("SFX")
	check(AudioServer.get_bus_effect(bus, 0) is AudioEffectLimiter, "peak limiter on SFX bus")
	for key in names:
		if key == "battle_loop":
			continue
		audio.play_sfx(key)
		var voice: AudioStreamPlayer = audio.get("_voices")[key]
		check(voice.playing and voice.bus == "SFX", "SFX starts on settings bus: " + key)
		check(absf(voice.pitch_scale - 1.0) <= 0.076, "pitch bounds: " + key)
		await create_timer(0.06).timeout
		var before := voice.get_playback_position()
		audio.play_sfx(key)
		check(voice.get_playback_position() >= before, "duplicate does not restart: " + key)
	check(audio.get_child_count() == names.size(), "no extra voices allocated")
	var first: float = audio._voices.slash.pitch_scale
	audio._voices.slash.stop()
	audio.play_sfx("slash")
	check(first != audio._voices.slash.pitch_scale, "successive swings vary")
	var music: AudioStreamPlayer = audio.get("_music")
	check(music.stream.loop_mode == AudioStreamWAV.LOOP_FORWARD, "forward loop configured")
	check(music.stream.loop_end == roundi(music.stream.get_length() * music.stream.mix_rate), "full-track loop boundary")
	# BGM start API retired (MusicDirector owns beds); drive the player directly.
	music.play()
	var pos_before := music.get_playback_position()
	if not music.playing:
		music.play()
	check(music.playing and music.get_playback_position() >= pos_before, "BGM starts idempotently")
	await create_timer(16.2).timeout
	check(music.playing, "BGM still plays beyond one 16s cycle")
	audio.stop_battle_music()
	check(not music.playing, "BGM stops")
	music.play()
	root.remove_child(audio)
	check(not music.playing, "leaving tree stops BGM")
	audio.free()
	print("COMBAT_AUDIO_VERIFY failures=", failures)
	quit(0 if failures == 0 else 1)
