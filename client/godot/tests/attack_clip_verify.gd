extends SceneTree
## A1: attack section playback — long SwordSlash window compressed into duration,
## restarting from `from` on every swing (Godot 4.2 has no play_section).
## A2: short attack blend (0.05) via _play_clip — first frame must already be the attack clip.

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
	var app = root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_class = 1

	var cfg: Dictionary = ClassVisuals.attack(1)
	check(not cfg.is_empty(), "knight attack config present")
	var from_t := float(cfg.get("from", 1.25))
	var to_t := float(cfg.get("to", 2.75))
	var duration := float(cfg.get("duration", 0.6))
	var clip := str(cfg.get("clip", "SwordSlash"))
	check(clip == "SwordSlash", "knight attack clip is SwordSlash")
	check(is_equal_approx(from_t, 1.25) and is_equal_approx(to_t, 2.75), "knight section 1.25-2.75")
	check(is_equal_approx(duration, 0.6), "knight attack duration 0.6")

	var player = load("res://scripts/game/entity_view.gd").new()
	root.add_child(player)
	player.entity_id = 1
	player._class_id = 1
	player.position = Vector3(50, 0, 55)
	var anim := AnimationPlayer.new()
	player.add_child(anim)
	player._anim = anim
	var lib := AnimationLibrary.new()
	var attack := Animation.new()
	attack.length = 6.58 # warrior.glb SwordSlash
	lib.add_animation("SwordSlash", attack)
	var idle := Animation.new()
	idle.length = 2.0
	lib.add_animation("Idle", idle)
	anim.add_animation_library("", lib)

	var expected_scale := (to_t - from_t) / duration
	var rhythm := 0.65
	# Drain startup hitch frames so the first swing is not eaten by a huge delta.
	for _i in range(20):
		await process_frame

	# Keep entity _process on so the section-end clamp runs.
	for swing in range(3):
		var target: Vector3 = player.position + Vector3(1.0, 0.0, 0.0)
		player.play_attack_towards(target)
		# Pin the lock above the sample window so a hitch cannot idle mid-swing.
		player._attack_remaining = maxf(player._attack_remaining, duration + 0.5)
		# A2: short blend must not delay clip switch — attack is current on the first frame.
		check(anim.current_animation == clip, "swing %d current_animation is %s" % [swing + 1, clip])
		check(anim.is_playing(), "swing %d is playing" % [swing + 1])
		var start_pos := anim.current_animation_position
		check(absf(start_pos - from_t) < 0.05, "swing %d starts near from (got %.3f, want %.3f)" % [swing + 1, start_pos, from_t])
		check(absf(anim.speed_scale - expected_scale) < 0.01, "swing %d speed_scale=%.3f (want %.3f)" % [swing + 1, anim.speed_scale, expected_scale])
		check(is_equal_approx(player._attack_duration, duration), "swing %d _attack_duration=%.3f" % [swing + 1, player._attack_duration])
		check(player._attack_duration <= player.MAX_SWING_LOCK, "swing %d within MAX_SWING_LOCK" % [swing + 1])
		var sample_t := duration * 0.95
		var marked := Time.get_ticks_usec()
		while (Time.get_ticks_usec() - marked) / 1000000.0 < sample_t:
			# Keep lock alive across occasional long frames under xvfb load.
			player._attack_remaining = maxf(player._attack_remaining, 0.25)
			await process_frame
		check(anim.current_animation == clip, "swing %d still on attack clip near end" % [swing + 1])
		var end_pos := anim.current_animation_position
		check(absf(end_pos - to_t) < 0.15, "swing %d ends near to (got %.3f, want %.3f)" % [swing + 1, end_pos, to_t])
		var leftover := rhythm - sample_t
		if leftover > 0.0:
			await wait_real(leftover)
		player._attack_remaining = 0.0

	# Leaving attack for idle must restore normal playback rate.
	player._attack_remaining = 0.0
	player._play_idle()
	check(is_equal_approx(anim.speed_scale, 1.0), "idle restores speed_scale to 1")

	# Configured clip missing on this model → legacy candidate path.
	var bare = load("res://scripts/game/entity_view.gd").new()
	root.add_child(bare)
	bare.entity_id = 99
	bare._class_id = 1
	var bare_anim := AnimationPlayer.new()
	bare.add_child(bare_anim)
	bare._anim = bare_anim
	var bare_lib := AnimationLibrary.new()
	var punch := Animation.new()
	punch.length = 1.0
	bare_lib.add_animation("Punch", punch)
	bare_anim.add_animation_library("", bare_lib)
	bare.play_attack_towards(bare.position + Vector3(0, 0, 1))
	check(bare_anim.current_animation == "Punch", "missing section clip falls back to candidate Punch")
	check(is_equal_approx(bare_anim.speed_scale, 1.0), "legacy fallback keeps speed_scale 1")
	check(bare._attack_duration <= bare.MAX_SWING_LOCK, "legacy fallback still caps swing lock")

	player.queue_free()
	bare.queue_free()
	await process_frame
	print("ATTACK_CLIP ", "PASS" if failures == 0 else "FAIL")
	quit(1 if failures else 0)
