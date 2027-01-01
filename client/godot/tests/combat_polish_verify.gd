extends SceneTree

# Offline 1016/1017 presentation fixture. Run under GL with --fixed-fps 15.
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)

func snap(tag: String) -> void:
	var out := OS.get_environment("MU_VERIFY_OUT")
	if out.is_empty(): return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	check(image.get_size() == Vector2i(1280, 844) and image.save_png(out.path_join(tag + ".png")) == OK, tag)

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1280, 844)
	var app = root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_name = "暮星"
	app.my_class = 7
	app.map_id = "lorencia"
	app.level = 45
	app.hp = 225
	app.max_hp = 225
	app.mp = 130
	app.max_mp = 130
	app.skill_levels = {101: 1, 201: 1, 102: 1, 203: 1}
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	while not world._me or not world._hud:
		await process_frame
	var me = world._me
	var start: Vector2i = me.tile
	world._attack_cooldown = 100.0
	var enemy = load("res://scripts/game/entity_view.gd").new()
	world.entities_root.add_child(enemy)
	world._wire_entity(enemy)
	enemy.setup(777, "骷髅战士", start.x + 1, start.y, 1, 1)
	world._entities[777] = enemy
	enemy.set_server_hp(100, 100)
	enemy.set_meta("level", 44)
	world.camera_rig.set_process(false)
	var camera: Camera3D = world.camera_rig.get_node("Camera3D")
	var focus: Vector3 = me.position.lerp(enemy.position, 0.5) + Vector3.UP * 0.85
	camera.global_position = focus + Vector3(2.4, 3.6, 6.4)
	camera.look_at(focus)
	me._target_yaw = PI / 2
	world._selected_target = enemy
	enemy.set_selected(true)
	for i in 5: await process_frame
	var frame = world._hud.get_node("TargetFrame")
	world.set_meta("skill_vfx_target", enemy.position)
	world._controller.trigger_mu_skill(2)
	var resolved := false
	for child in world.get_children():
		if child is CombatEffect and child.get_meta("skill_id", 0) == 201: resolved = true
	check(resolved and enemy.hp == 100, "MG slot 2 casts lightning without predicting damage")
	await create_timer(0.14).timeout
	await snap("mg-lightning")
	var body: Node3D = enemy._model if enemy._model else enemy._mesh
	var rest := body.position
	var anchor: Vector3 = enemy.position
	var tile: Vector2i = enemy.tile
	var packet := {"attackerId": 1, "targetId": 777, "amount": 39, "targetHp": 56, "targetMaxHp": 100, "crit": true, "skillId": 201}
	world._combat._apply_damage_now(packet)
	# Step the render tween directly: real-time hit-stop and software GL frame
	# times are independent of the fixed simulation clock.
	var recoil: Tween = enemy._recoil
	if recoil:
		recoil.pause()
		recoil.custom_step(0.055)
	check(body.position.x > rest.x and enemy.position == anchor and enemy.tile == tile, "only the visual recoils")
	if recoil: recoil.play()
	await process_frame
	await process_frame
	check(frame.hp_label.text == "56/100" and frame._loss_edge > frame.hp_ratio, "confirmed HP snaps ahead of the loss trail")
	await snap("mg-impact")
	await create_timer(0.3).timeout
	check(is_equal_approx(body.position.x, rest.x), "recoil returns to rest")
	packet.merge({"miss": true, "amount": 0}, true)
	world._combat._apply_damage_now(packet)
	check(recoil != null and not recoil.is_valid() and enemy._flash_meshes.is_empty(), "miss does not restart hit feedback")
	var ui = world._hud.open_settings()
	ui.show_tab(3)
	await create_timer(0.25).timeout
	await snap("potion-thresholds")
	world.set_process(false)
	for other in world._entities.values():
		if other.kind == 1 and other != enemy: other.hp = 0
	world._adventure.enabled = true
	world._adventure.radius = 4
	world._adventure.origin = start + Vector2i(4, 0)
	world._add_entity(778, "猎犬怪", start.x + 8, start.y, 1, 1)
	var next = world._entities[778]
	next.set_server_hp(28, 100)
	world._add_entity(779, "野马", start.x + 2, start.y, 1, 1)
	var wild = world._entities[779]
	wild.set_meta("wild", true)
	wild.set_server_hp(1, 100)
	world._combat._apply_entity_die_now(777, 1, true)
	frame._sync_from_world()
	check(world._selected_target == next and is_equal_approx(frame._loss_edge, 0.28), "instant patrol-edge switch skips wild and resets HP trail")
	wild.remove_meta("wild")
	world._combat._apply_entity_die_now(777, 1, true)
	check(world._selected_target == next, "late death cannot steal a newer lock")
	print("combat_polish_verify: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)
