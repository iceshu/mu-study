extends SceneTree
## B1: damage packets from a monster attacker play that monster's attack clip.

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
	app.map_id = "lorencia"
	app.my_pos = Vector2i(50, 55)

	var world = load("res://scenes/map.tscn").instantiate()
	world.hide()
	root.add_child(world)
	await wait_real(0.6)
	for _frame in range(8):
		await process_frame

	check(world._me != null and is_instance_valid(world._me), "local player spawned")

	var monster = load("res://scripts/game/entity_view.gd").new()
	world.entities_root.add_child(monster)
	monster.setup_logical(90001, "B1 attacker", 52, 55, 1, 1)
	monster.position = Vector3(52, 0, 55)
	world._entities[90001] = monster

	var anim := AnimationPlayer.new()
	monster.add_child(anim)
	monster._anim = anim
	var lib := AnimationLibrary.new()
	var attack := Animation.new()
	attack.length = 1.2
	lib.add_animation("Bite_Front", attack)
	var idle := Animation.new()
	idle.length = 2.0
	lib.add_animation("Idle", idle)
	anim.add_animation_library("", lib)
	monster._play_idle()
	for _i in range(10):
		await process_frame
	check(anim.current_animation == "Idle", "monster starts on Idle")

	# Monster hits the local player: attacker should swing toward _me.
	world._on_damage({
		"attackerId": 90001,
		"targetId": 1,
		"amount": 8,
		"targetHp": 92,
		"targetMaxHp": 100,
		"exc": false,
		"skillId": 0,
	})
	check(anim.current_animation == "Bite_Front",
		"monster attack clip after damaging self (got %s)" % anim.current_animation)
	check(monster._attack_remaining > 0.0, "monster swing lock armed")
	var remaining_after_first: float = monster._attack_remaining
	var pos_after_first: float = anim.current_animation_position

	# AOE second packet while still swinging: must not re-trigger play_attack_towards.
	await process_frame
	await process_frame
	world._on_damage({
		"attackerId": 90001,
		"targetId": 1,
		"amount": 5,
		"targetHp": 87,
		"targetMaxHp": 100,
		"exc": false,
		"skillId": 0,
	})
	check(anim.current_animation == "Bite_Front", "AOE second packet still on Bite_Front")
	check(monster._attack_remaining <= remaining_after_first + 0.001,
		"AOE second packet did not re-arm full swing lock")
	check(anim.current_animation_position >= pos_after_first - 0.001,
		"AOE second packet did not seek attack clip back to start")

	# Self as attacker must not go through the B1 remote-attacker path.
	world._me._attack_remaining = 0.0
	world._on_damage({
		"attackerId": 1,
		"targetId": 90001,
		"amount": 3,
		"targetHp": 50,
		"targetMaxHp": 100,
		"exc": false,
		"skillId": 0,
	})
	check(world._me._attack_remaining == 0.0,
		"local player attackerId does not auto-play via B1 damage path")

	world.queue_free()
	await process_frame
	print("ATTACKER_ANIM failures=%d" % failures)
	quit(0 if failures == 0 else 1)
