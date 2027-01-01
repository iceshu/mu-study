extends SceneTree
## Offline GL fixture. Use --fixed-fps 20; set MU_VERIFY_OUT to save both sizes.
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)

func snap(tag: String) -> void:
	var out := OS.get_environment("MU_VERIFY_OUT")
	if out.is_empty() or DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var path := out.path_join("%s_%dx%d.png" % [tag, root.size.x, root.size.y])
	check(image.get_size() == root.size and image.save_png(path) == OK, path)
	if tag == "level_up":
		var gold := 0
		for y in range(root.size.y / 2):
			for x in range(root.size.x / 2 - 128, root.size.x / 2 + 128):
				if image.get_pixel(x, y).to_html(false) == "ffe467": gold += 1
		check(gold > 100, "title visible above player: " + path)

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1280, 720)
	var app = root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_name = "暮星"
	app.my_class = 7
	app.map_id = "lorencia"
	app.level = 45
	app.hp = 225
	app.max_hp = 225
	app.skill_levels = {201: 1}
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	while not world._me or not world._hud: await process_frame
	var me = world._me
	var voices: Dictionary = world._combat_audio._voices
	var enemy = load("res://scripts/game/entity_view.gd").new()
	world.entities_root.add_child(enemy)
	world._wire_entity(enemy)
	enemy.setup(777, "骷髅战士", me.tile.x + 2, me.tile.y, 1, 1)
	world._entities[777] = enemy
	enemy.set_server_hp(100, 100)
	world._attack_cooldown = 100.0
	world.camera_rig.set_process(false)
	var cam: Camera3D = world.camera_rig.get_node("Camera3D")
	var focus: Vector3 = me.position.lerp(enemy.position, 0.25) + Vector3.UP * 0.85
	cam.global_position = focus + Vector3(2.4, 4.1, 6.9)
	cam.look_at(focus)
	for i in 6: await process_frame
	world._on_pick_up_result({"ok": true, "tplId": 1, "count": 1})
	check(voices.loot.playing, "successful pickup")
	world.set_meta("skill_vfx_target", enemy.position)
	world._controller.trigger_mu_skill(2)
	await create_timer(0.12).timeout
	world._combat._apply_damage_now({"attackerId":1, "targetId":777, "amount":39, "targetHp":61, "targetMaxHp":100, "crit":true, "skillId":201})
	check(voices.crit.playing and voices.spell_hit.playing, "confirmed skill crit layers")
	await process_frame
	for size in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = size
		await process_frame
		await snap("combat")
	await create_timer(1.25).timeout
	world._on_exp_gain({"leveledUp":true, "level":46})
	check(voices.level_up.playing, "dedicated level up sound")
	await create_timer(0.32).timeout
	var fx = me.get_node("LevelUpFX")
	check(fx.glow.light_energy > 0 and fx.canvas.visible, "glow and burst active")
	for size in [Vector2i(844,390), Vector2i(1280,720)]:
		root.size = size
		await process_frame
		await snap("level_up")
	await create_timer(1.4).timeout
	check(not me.has_node("LevelUpFX"), "burst and light cleaned up")
	check(world._hud.get_node("LevelUpBanner").visible, "guidance follows title")
	print("LEVEL_UP_VERIFY failures=", failures)
	quit(1 if failures else 0)
