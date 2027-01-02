extends SceneTree
# Offline mage cast + authoritative packet replay. GL, --fixed-fps 15 or 30.
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func snap(tag: String) -> void:
	var out := OS.get_environment("MU_VERIFY_OUT")
	if out.is_empty(): return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	check(image.get_size() == root.size and image.save_png(out.path_join("%s-%dx%d.png" % [tag, root.size.x, root.size.y])) == OK, tag)

func run() -> void:
	root.size = Vector2i(844, 390) if "--mobile" in OS.get_cmdline_user_args() else Vector2i(1280, 720)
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
	app.skill_levels = {202: 1}
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	while not world._me or not world._hud: await process_frame
	# Isolate packet playback from the asynchronous town preview queue.
	world.set_process(false)
	for extra in world._entities.values():
		if extra != world._me: extra.hide()
	var combat = world._combat
	var start: Vector2i = world._me.tile
	for i in 3:
		var mob = load("res://scripts/game/entity_view.gd").new()
		world.entities_root.add_child(mob)
		world._wire_entity(mob)
		mob.setup(770 + i, "骷髅战士", start.x + (i - 1) * 2, start.y - 2, 1, 1)
		world._entities[770 + i] = mob
		mob.set_server_hp(100, 100)
	var enemy = world._entities[771]
	world.camera_rig.set_process(false)
	var camera: Camera3D = world.camera_rig.get_node("Camera3D")
	var focus: Vector3 = enemy.position + Vector3.UP * 1.25
	camera.global_position = focus + Vector3(1, 6, 8)
	camera.look_at(focus)
	world._selected_target = enemy
	for i in 4: await process_frame
	check(GameFeel.impact(101).stop > GameFeel.impact(301).stop and GameFeel.impact(202).trauma > GameFeel.impact(201).trauma, "distinct impact profiles")
	world._controller.trigger_mu_skill(2)
	var rim := world.get_child(-1) as MeshInstance3D
	check(rim != null and rim.mesh is TorusMesh and rim.mesh.outer_radius == 3 and rim.position.is_equal_approx(enemy.position + Vector3.UP * 0.12), "target-centered warning before impact")
	await create_timer(0.075).timeout
	await snap("g328-cast")
	await create_timer(0.14).timeout
	check(not is_instance_valid(rim) and enemy.hp == 100, "warning expires without predicting damage")
	var stops: int = world._feel().hit_stop_calls
	for i in 3:
		combat._apply_damage_now({"attackerId":1, "targetId":770+i, "skillId":202, "amount":40+i, "targetHp":60-i, "targetMaxHp":100, "crit":i==1})
		check(world._entities[770+i]._pops._active[0].font_size == 26, "compact victim pop")
	check(world._feel().hit_stop_calls == stops + 1, "one freeze")
	check(is_instance_valid(combat._total) and combat._total.text == "合计 123", "one confirmed total")
	await create_timer(0.32).timeout
	await snap("g328-total")
	combat._apply_entity_die_now(770, 1)
	combat._apply_entity_die_now(772, 9)
	check(combat._souls.size() == 1 and world._combat_audio._voices.heal_chime.playing, "only local kill adds soul and chime")
	await create_timer(0.26).timeout
	await snap("g328-soul")
	await create_timer(1.2).timeout
	check(combat._souls.is_empty() and not is_instance_valid(combat._total), "burst and total released")
	print("combat_feel_verify: ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
