extends SceneTree
## C2: walk speed_scale = clamp(MOVE_SPEED * cycle_length / walkStride, 0.5, 3.0).
## Leaving walk for idle/attack must restore the non-walk rate (1 or attack scale).

var failures := 0

func check(ok: bool, message: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", message])
	if not ok:
		failures += 1

func expected_walk_scale(class_id: int, cycle_length: float) -> float:
	var stride := ClassVisuals.walk_stride(class_id)
	return clampf(GameConfig.MOVE_SPEED * cycle_length / stride, 0.5, 3.0)

func _initialize() -> void:
	call_deferred("run")

func _make_player(class_id: int, walk_name: String, walk_length: float) -> Node:
	var player = load("res://scripts/game/entity_view.gd").new()
	root.add_child(player)
	player.entity_id = class_id
	player._class_id = class_id
	player.position = Vector3(50, 0, 55)
	var anim := AnimationPlayer.new()
	player.add_child(anim)
	player._anim = anim
	var lib := AnimationLibrary.new()
	var walk := Animation.new()
	walk.length = walk_length
	lib.add_animation(walk_name, walk)
	var idle := Animation.new()
	idle.length = 2.0
	lib.add_animation("Idle", idle)
	var attack := Animation.new()
	attack.length = 6.58
	lib.add_animation("SwordSlash", attack)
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

	for _i in range(20):
		await process_frame

	check(is_equal_approx(ClassVisuals.walk_stride(1), 3.7), "knight walkStride=3.7")
	check(is_equal_approx(ClassVisuals.walk_stride(3), 3.8), "elf walkStride=3.8")
	check(is_equal_approx(ClassVisuals.walk_stride(2), 3.2), "mage walkStride=3.2")

	# Knight / warrior.glb walk is 2.33 s — formula clamps to 3.0.
	var knight_len := 2.33
	var knight = _make_player(1, "Walk", knight_len)
	var knight_anim: AnimationPlayer = knight._anim
	var want_knight := expected_walk_scale(1, knight_len)
	check(is_equal_approx(want_knight, 3.0), "knight expected scale clamps to 3.0 (got %.3f)" % want_knight)
	knight._play_walk()
	check(knight_anim.current_animation == "Walk", "knight walk clip selected")
	check(absf(knight_anim.speed_scale - want_knight) < 0.01, "knight walk speed_scale=%.3f (want %.3f)" % [knight_anim.speed_scale, want_knight])

	# Walk → idle restores 1.0 (must not leave walk scale behind).
	knight._play_idle()
	check(is_equal_approx(knight_anim.speed_scale, 1.0), "idle after walk restores speed_scale to 1")

	# Walk → attack uses attack scale, not walk scale.
	knight._play_walk()
	check(absf(knight_anim.speed_scale - want_knight) < 0.01, "walk scale reapplied")
	knight.play_attack_towards(knight.position + Vector3(1, 0, 0))
	var atk := ClassVisuals.attack(1)
	var atk_scale := (float(atk.to) - float(atk.from)) / float(atk.duration)
	check(absf(knight_anim.speed_scale - atk_scale) < 0.01, "attack after walk uses attack scale=%.3f (got %.3f)" % [atk_scale, knight_anim.speed_scale])

	# Attack → walk reapplies walk scale (A1 restore via _play_clip then C2 override).
	knight._attack_remaining = 0.0
	knight._play_walk()
	check(absf(knight_anim.speed_scale - want_knight) < 0.01, "walk after attack restores walk scale")

	# Elf uses its own stride.
	var elf_len := 2.33
	var elf = _make_player(3, "Walk", elf_len)
	var elf_anim: AnimationPlayer = elf._anim
	var want_elf := expected_walk_scale(3, elf_len)
	elf._play_walk()
	check(absf(elf_anim.speed_scale - want_elf) < 0.01, "elf walk speed_scale=%.3f (want %.3f)" % [elf_anim.speed_scale, want_elf])

	# Mage prefers Run (0.88 s) over Walk — non-clamped scale with walkStride 3.2.
	var mage = _make_player(2, "Run", 0.88)
	var mage_anim: AnimationPlayer = mage._anim
	var mage_walk := Animation.new()
	mage_walk.length = 1.25
	mage_anim.get_animation_library("").add_animation("Walk", mage_walk)
	var want_mage := expected_walk_scale(2, 0.88)
	check(want_mage < 3.0 and want_mage > 0.5, "mage expected scale in band (got %.3f)" % want_mage)
	mage._play_walk()
	check(mage_anim.current_animation == "Run", "mage picks Run before Walk")
	check(absf(mage_anim.speed_scale - want_mage) < 0.01, "mage walk speed_scale=%.3f (want %.3f)" % [mage_anim.speed_scale, want_mage])

	knight.queue_free()
	elf.queue_free()
	mage.queue_free()
	await process_frame
	print("WALK_SPEED ", "PASS" if failures == 0 else "FAIL")
	quit(1 if failures else 0)
