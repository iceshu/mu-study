extends SceneTree
## C1: idle skips the still head of the clip (seek to configured `from`).
## Godot 4.2 has no play_section; loop wrap is re-seeked in _process.

var failures := 0

func check(ok: bool, message: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", message])
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func _make_player(class_id: int, idle_name: String, idle_length: float) -> Node:
	var player = load("res://scripts/game/entity_view.gd").new()
	root.add_child(player)
	player.entity_id = class_id
	player._class_id = class_id
	player.position = Vector3(50, 0, 55)
	var anim := AnimationPlayer.new()
	player.add_child(anim)
	player._anim = anim
	var lib := AnimationLibrary.new()
	var idle := Animation.new()
	idle.length = idle_length
	lib.add_animation(idle_name, idle)
	anim.add_animation_library("", lib)
	return player

func run() -> void:
	RenderingServer.render_loop_enabled = false
	root.disable_3d = true
	Engine.max_fps = 120
	var app = root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_class = 1

	# Drain startup hitch frames.
	for _i in range(20):
		await process_frame

	var knight_cfg: Dictionary = ClassVisuals.idle(1)
	check(not knight_cfg.is_empty(), "knight idle config present")
	var from_t := float(knight_cfg.get("from", 0.0))
	check(is_equal_approx(from_t, 4.5), "knight idle from=4.5 (got %.3f)" % from_t)

	var elf_cfg: Dictionary = ClassVisuals.idle(3)
	check(not elf_cfg.is_empty(), "elf idle config present")
	check(is_equal_approx(float(elf_cfg.get("from", 0.0)), 4.5), "elf idle from=4.5")

	var mage_cfg: Dictionary = ClassVisuals.idle(2)
	check(mage_cfg.is_empty(), "mage idle config empty (no still-head skip)")

	# Knight: long idle like warrior.glb — must start at/after `from`.
	var player = _make_player(1, "Idle", 15.33)
	var anim: AnimationPlayer = player._anim
	player._play_idle()
	check(anim.current_animation == "Idle", "knight current_animation is Idle")
	check(anim.is_playing(), "knight idle is playing")
	check(anim.current_animation_position >= from_t - 0.001, "knight idle position >= from (got %.3f)" % anim.current_animation_position)
	check(is_equal_approx(anim.speed_scale, 1.0), "knight idle speed_scale is 1")
	check(is_equal_approx(player._idle_from, from_t), "knight _idle_from stored")

	# Simulate LOOP_LINEAR wrap to 0; _process must re-seek to `from`.
	anim.seek(0.0, true)
	check(anim.current_animation_position < from_t, "simulated wrap is below from")
	player._process(0.016)
	check(anim.current_animation_position >= from_t - 0.001, "wrap re-seeks to from (got %.3f)" % anim.current_animation_position)

	# Leaving idle for walk clears the idle-from marker; C2 sets walk speed_scale.
	var walk := Animation.new()
	walk.length = 2.33
	anim.get_animation_library("").add_animation("Walk", walk)
	player._play_walk()
	check(anim.current_animation == "Walk", "walk clip selected")
	check(player._idle_from < 0.0, "walk clears _idle_from")
	var walk_scale := clampf(GameConfig.MOVE_SPEED * 2.33 / ClassVisuals.walk_stride(1), 0.5, 3.0)
	check(absf(anim.speed_scale - walk_scale) < 0.01, "walk speed_scale=%.3f (want %.3f)" % [anim.speed_scale, walk_scale])

	# Attack → idle restores speed_scale and still seeks past the still head.
	var attack := Animation.new()
	attack.length = 6.58
	anim.get_animation_library("").add_animation("SwordSlash", attack)
	player.play_attack_towards(player.position + Vector3(1, 0, 0))
	check(anim.speed_scale > 1.0, "attack raises speed_scale")
	player._attack_remaining = 0.0
	player._play_idle()
	check(is_equal_approx(anim.speed_scale, 1.0), "idle after attack restores speed_scale to 1")
	check(anim.current_animation_position >= from_t - 0.001, "idle after attack starts at/after from")

	# Mage: empty idle config → legacy start at 0.
	var mage = _make_player(2, "Idle", 4.17)
	var mage_anim: AnimationPlayer = mage._anim
	mage._play_idle()
	check(mage_anim.current_animation == "Idle", "mage current_animation is Idle")
	check(mage_anim.current_animation_position < 0.05, "mage idle starts near 0 (got %.3f)" % mage_anim.current_animation_position)
	check(mage._idle_from < 0.0, "mage has no _idle_from")

	player.queue_free()
	mage.queue_free()
	await process_frame
	print("IDLE_FROM ", "PASS" if failures == 0 else "FAIL")
	quit(1 if failures else 0)
