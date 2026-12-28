extends SceneTree

var failures := 0
func check(ok: bool, message: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", message])
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var app = root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_name = "Walk test"
	app.map_id = "lorencia"
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	world._controller.set_process_unhandled_input(false)
	# Real controller, virtual held input, no terrain/portal interference.
	var empty_world := Node.new()
	root.add_child(empty_world)
	world._controller.map_world = empty_world
	world.set_process(false)
	world._me.set_height_sampler(Callable())
	world._me.set_tile_instant(200, 200)
	var player = world._me
	var anim: AnimationPlayer = player._anim
	check(anim != null, "real warrior AnimationPlayer available")
	var idle := String(anim.current_animation)
	world._controller.set_stick(Vector2(1, 0))
	# Idle-frame animation can advance several physics ticks at once on slow GPUs.
	# Drive the real player once per controller tick, at its actual playback speed.
	anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var tick := 1.0 / Engine.physics_ticks_per_second
	var expected := -1.0
	var wraps := 0
	var previous_tile: Vector2i = player.tile
	var steps := 0
	var samples := 0
	var trace: Array = []
	var elapsed := 0.0
	while steps < 8 and elapsed < 5.0:
		await physics_frame
		elapsed += tick
		if samples == 0 and not player._moving:
			continue
		var pos := anim.current_animation_position
		var length := anim.current_animation_length
		check(anim.current_animation != idle and "walk" in anim.current_animation.to_lower(), "held input stays walk")
		# Compare across controller renewals, including steps that straddle a wrap.
		if expected >= 0.0:
			check(absf(pos - expected) < 0.0001, "only natural loop wrap, no step reset")
		var advance := tick * anim.get_playing_speed()
		anim.advance(tick)
		expected = anim.current_animation_position
		var wrapped := expected < pos
		var travelled := expected - pos + (length if wrapped else 0.0)
		check(absf(travelled - advance) < 0.0001, "phase advances at playback speed")
		if wrapped:
			wraps += 1
			check(pos > length - 0.12 and expected < 0.12, "natural loop boundary")
			print("WALK_WRAP length=%.6f speed=%.3f before=%.6f after=%.6f" % [length, anim.get_playing_speed(), pos, anim.current_animation_position])
		samples += 1
		trace.append(snappedf(pos, 0.001))
		if player.tile != previous_tile:
			steps += 1
			previous_tile = player.tile
			print("WALK_STEP %d position=%.4f clip=%s" % [steps, pos, anim.current_animation])
	check(steps >= 6 and samples > 20, "at least six consecutive real controller steps")
	check(wraps > 0, "observed a full walk loop")
	print("WALK_POSITION_TRACE ", JSON.stringify(trace))
	anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE
	world._controller.set_stick(Vector2.ZERO)
	await create_timer(0.5).timeout
	check(anim.current_animation == idle, "idle within 0.5s after release")
	print("walk_cycle_verify: %s" % ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
