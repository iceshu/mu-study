extends SceneTree
## D1: same skillId within 100ms only hit-stops once; excellent upgrades tier without a second stop.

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

	var feel = world._feel()
	feel.hit_stop_calls = 0

	# Three monsters hit by the same skill in one swing window.
	var targets: Array = []
	for i in range(3):
		var monster = load("res://scripts/game/entity_view.gd").new()
		world.entities_root.add_child(monster)
		var eid := 91000 + i
		monster.setup_logical(eid, "D1 target %d" % i, 52 + i, 55, 1, 1)
		monster.position = Vector3(52 + i, 0, 55)
		world._entities[eid] = monster
		targets.append(eid)

	var skill_id := 101
	for i in range(3):
		world._on_damage({
			"attackerId": 1,
			"targetId": targets[i],
			"amount": 10,
			"targetHp": 90 - i,
			"targetMaxHp": 100,
			"exc": false,
			"skillId": skill_id,
		})
	check(feel.hit_stop_calls == 1,
		"three same-skill packets call hit_stop once (got %d)" % feel.hit_stop_calls)
	check(Engine.time_scale == 0.0, "first packet freezes simulation")

	# Different skillId in the same window must still land its own stop.
	feel.hit_stop_calls = 0
	world._on_damage({
		"attackerId": 1,
		"targetId": targets[0],
		"amount": 4,
		"targetHp": 80,
		"targetMaxHp": 100,
		"exc": false,
		"skillId": skill_id + 1,
	})
	check(feel.hit_stop_calls == 1,
		"different skillId is not suppressed (got %d)" % feel.hit_stop_calls)

	# Wait out any active stop, then prove window expiry allows another stop.
	while Engine.time_scale == 0.0:
		await process_frame
	await wait_real(0.120)
	feel.hit_stop_calls = 0
	world._on_damage({
		"attackerId": 1,
		"targetId": targets[1],
		"amount": 6,
		"targetHp": 70,
		"targetMaxHp": 100,
		"exc": false,
		"skillId": skill_id,
	})
	check(feel.hit_stop_calls == 1,
		"same skillId after 100ms window hit-stops again (got %d)" % feel.hit_stop_calls)

	# Excellent upgrades tier without a second hit_stop.
	while Engine.time_scale == 0.0:
		await process_frame
	await wait_real(0.120)
	feel.hit_stop_calls = 0
	var rig = world.camera_rig
	rig._shake_trauma = 0.0
	world._on_damage({
		"attackerId": 1,
		"targetId": targets[0],
		"amount": 5,
		"targetHp": 60,
		"targetMaxHp": 100,
		"exc": false,
		"skillId": 202,
	})
	check(feel.hit_stop_calls == 1, "skill packet opens medium hit-stop")
	var trauma_after_first: float = rig._shake_trauma
	world._on_damage({
		"attackerId": 1,
		"targetId": targets[1],
		"amount": 12,
		"targetHp": 48,
		"targetMaxHp": 100,
		"exc": true,
		"skillId": 202,
	})
	check(feel.hit_stop_calls == 1,
		"excellent upgrade does not call hit_stop again (got %d)" % feel.hit_stop_calls)
	check(rig._shake_trauma > trauma_after_first,
		"excellent upgrade raises trauma without extra stop")
	check(_has_excellent_pop(world._entities[targets[1]], 12),
		"suppressed packet still spawns damage pop")

	while Engine.time_scale == 0.0:
		await process_frame
	check(Engine.time_scale == 1.0, "sequence leaves normal time scale")

	world.queue_free()
	await process_frame
	print("HIT_STOP_DEDUP failures=%d" % failures)
	quit(0 if failures == 0 else 1)

func _has_excellent_pop(node: Node, amount: int) -> bool:
	# X3 puts the 卓越 badge on a separate child, not a numeric prefix.
	for child in node.get_children():
		if child is Label3D and child.text == "%d!" % amount and child.get_meta("damage_pop_type", -1) == node.DamagePopType.EXCELLENT:
			return true
	return false
