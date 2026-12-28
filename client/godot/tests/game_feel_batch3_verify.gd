extends SceneTree
## Batch3: audio layering + swing-contact sync. Logic assertions only — no wall-clock timing.

var failures := 0

func check(ok: bool, message: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", message])
	if not ok:
		failures += 1

func wait_real(seconds: float) -> void:
	var deadline := Time.get_ticks_usec() + int(seconds * 1000000.0)
	while Time.get_ticks_usec() < deadline:
		await process_frame

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	RenderingServer.render_loop_enabled = false
	root.disable_3d = true
	Engine.max_fps = 120

	var audio := load("res://scripts/game/combat_audio.gd").new() as Node
	root.add_child(audio)
	await process_frame
	var voices: Dictionary = audio.get("_voices")
	check(voices.has("slash") and voices.has("impact") and voices.has("material"), "three combat layers present")
	check(is_equal_approx(voices.impact.volume_db - voices.slash.volume_db, 8.0), "hit is +8dB over swing (6–10dB guide)")
	check(is_equal_approx(voices.material.volume_db - voices.slash.volume_db, 2.0), "material sits +2dB over swing")
	check(voices.impact.volume_db > voices.material.volume_db, "hit louder than material")
	check(voices.slash.bus == "SFX" and voices.impact.bus == "SFX" and voices.material.bus == "SFX", "all layers on SFX bus")
	audio.play_contact_layers()
	check(voices.impact.playing and voices.material.playing, "contact layers fire together")
	check(not voices.slash.playing, "contact does not auto-fire swing")
	audio.free()

	var combat_src := FileAccess.get_file_as_string("res://scripts/game/map_world_combat.gd")
	check(combat_src.contains("schedule_swing_contact"), "combat module exposes swing-contact scheduler")
	var perform_i := combat_src.find("func _perform_mu_attack")
	var perform_end := combat_src.find("\nfunc ", perform_i + 1)
	var perform_body := combat_src.substr(perform_i, perform_end - perform_i)
	check(perform_body.contains('play_combat_sfx("slash")'), "swing whoosh on attack start")
	check(perform_body.contains("schedule_swing_contact"), "contact scheduled from local swing")
	check(not perform_body.contains('play_combat_sfx("impact")'), "impact not fired immediately on attack send")
	check(combat_src.contains("CONTACT_EARLY_SEC"), "one-frame-early constant present")
	check(combat_src.contains("_spawn_contact_spark"), "local contact spark helper present")
	check(combat_src.contains('CombatEffect.make("hit")'), "contact spark uses hit starburst")

	# Own 1016 path must not re-own the hit SFX (local contact already did).
	check(combat_src.contains("Own-hit SFX already fired on the local swing contact frame"), "own confirmed hit documents local contact ownership")
	var own_feel := combat_src.find("One discrete confirmed impact")
	var remote_impact := combat_src.find('play_combat_sfx("impact")', own_feel)
	var own_comment := combat_src.find("Own-hit SFX already fired", own_feel)
	check(own_feel >= 0 and own_comment >= 0 and remote_impact > own_comment, "remote impact SFX stays after own-hit skip")

	var app := root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_class = 1
	app.map_id = "lorencia"
	app.my_pos = Vector2i(50, 55)
	var world = load("res://scenes/map.tscn").instantiate()
	world.hide()
	root.add_child(world)
	await wait_real(0.8)
	for _i in range(5):
		await process_frame

	check(world.has_method("schedule_swing_contact"), "MapWorld forwards schedule_swing_contact")
	var before_token: int = world._swing_contact_token
	var before_children: int = world.get_child_count()
	world.schedule_swing_contact(Vector3(1, 0, 1), 0.0)
	await process_frame
	await process_frame
	check(world._swing_contact_token == before_token + 1, "contact token advances per swing")
	var ca = world._combat_audio
	check(ca._voices.impact.playing and ca._voices.material.playing, "zero-delay contact plays impact+material")
	var found_spark := false
	for child in world.get_children():
		if child is CombatEffect and child.name.begins_with("CombatFX_hit"):
			found_spark = true
			break
	check(found_spark or world.get_child_count() > before_children, "contact spark spawned on impact frame")

	# Delay formula: damage-frame fraction minus one frame early.
	var early: float = world._combat.CONTACT_EARLY_SEC
	check(is_equal_approx(early, 1.0 / 60.0), "early window is one 60fps frame")
	var dur: float = 0.65
	# --script compiles before GameApp exists; read the constant on the live EntityView.
	var expected: float = dur * world._me.DAMAGE_FRAME_FRACTION - early
	check(expected > 0.3 and expected < 0.4, "0.65s swing contacts near damage frame (~0.37s)")

	world.queue_free()
	await process_frame
	print("GAME_FEEL_BATCH3 failures=", failures)
	quit(0 if failures == 0 else 1)
