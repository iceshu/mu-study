extends SceneTree
# GL compatibility, --fixed-fps 30. MU_VERIFY_OUT enables screenshot capture.
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func run() -> void:
	var app = root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_name = "暮星"
	app.my_class = 2
	app.map_id = "lorencia"
	app.level = 45
	app.hp = 225
	app.max_hp = 225
	app.mp = 130
	app.max_mp = 130
	app.skill_levels = {201: 1, 202: 1}
	ServerRules.synced_bars[2] = [201, 202]
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	while not world._me or not world._hud: await process_frame
	world.set_process(false)
	world._controller.set_physics_process(false)
	world.camera_rig.set_process(false)
	for mob in world._entities.values():
		if mob.kind == 1: mob.hp = 0
	# Keep the impact clear of the spawn fountain and portal.
	world._me.set_tile_instant(47, 64)
	var start: Vector2i = world._me.tile
	var offsets := [Vector2i(3, 0), Vector2i(4, -1), Vector2i(5, 1)]
	for i in offsets.size():
		var p: Vector2i = start + offsets[i]
		var enemy = load("res://scripts/game/entity_view.gd").new()
		world.entities_root.add_child(enemy)
		world._wire_entity(enemy)
		enemy.setup(99001 + i, "骷髅战士", p.x, p.y, 1, 1)
		world._entities[99001 + i] = enemy
		enemy.set_server_hp(100, 100)
	var target = world._entities[99001]
	world._selected_target = target
	target.set_selected(true)
	var auto = world._adventure
	check(auto.rotation_slot(3) == 2, "three monsters around target prefer blizzard")
	world._skill_cd[202] = 1.0
	check(auto.rotation_slot(3) == 1, "cooldown falls back to lightning")
	world._skill_cd.clear()
	app.skill_levels.erase(202)
	check(auto.rotation_slot(3) == 1, "unlearned AOE excluded")
	app.skill_levels[202] = 1
	var sk := ServerRules.skill(202)
	var original := int(sk.aoeRadius)
	sk.aoeRadius = 1
	check(auto.rotation_slot(3) == 1, "two monsters inside smaller radius retain single target")
	check(world._controller.skill_vfx_spec(202).radius == GameConfig.TILE, "FX uses independent radius")
	sk.aoeRadius = original
	world._me._target_yaw = PI / 2
	var camera: Camera3D = world.camera_rig.get_node("Camera3D")
	var focus: Vector3 = target.position + Vector3(-0.5, 0.35, 0)
	camera.global_position = focus + Vector3(2, 8, 7)
	camera.look_at(focus)
	var out := OS.get_environment("MU_VERIFY_OUT")
	for size in [Vector2i(1280, 720), Vector2i(844, 390)]:
		root.size = size
		for i in 2: await process_frame
		world._skill_cd.clear()
		world._controller._skill_cd = 0.0
		world._controller.trigger_mu_skill(2)
		for i in 4: await process_frame
		var found := false
		for child in world.get_children():
			if child is CombatEffect and child.get_meta("skill_id", 0) == 202:
				found = child.position.distance_to(target.position) < 0.2
		check(found, "cast ring centered on resolved monster")
		if not out.is_empty():
			await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			check(image.get_size() == size and image.save_png(out.path_join("ice-%d.png" % size.x)) == OK, "capture")
		for tween in get_processed_tweens():
			if tween.is_valid(): tween.custom_step(0.65)
	world.queue_free()
	await process_frame
	print("aoe_verify: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)
