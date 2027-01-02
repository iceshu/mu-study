extends SceneTree
## Offline login → level jump → learn. Set MU_VERIFY_OUT for GL screenshots.
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)

func snap(tag: String, width: int) -> void:
	root.size = Vector2i(844, 390) if width == 844 else Vector2i(1280, 720)
	for i in 3: await process_frame
	var dir := OS.get_environment("MU_VERIFY_OUT")
	if not dir.is_empty():
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		check(img.get_size() == root.size and img.save_png(dir.path_join("%s-%d.png" % [tag, width])) == OK, "save " + tag)

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1280, 720)
	var app = root.get_node("GameApp")
	app.offline = true
	app.my_class = 2
	app.my_name = "暮星"
	app.my_entity_id = 1
	app.map_id = "lorencia"
	app.level = 10
	app.hp = 210
	app.max_hp = 210
	app.mp = 320
	app.max_mp = 320
	app.inventory.gold = 0
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	while not world._me or not world._hud: await process_frame
	for i in 3: await process_frame
	var hud = world._hud
	check(not hud._level_banner, "wait for authoritative skills")
	app.offline = false
	app._dispatch_frame(1042, 0, {"skills":[]})
	check(not hud._level_banner, "wait for login level")
	app._dispatch_frame(1024, 0, {"level":10})
	app.offline = true
	check(hud._level_banner.visible and hud._level_banner_sub.text.contains(ServerRules.skill_name(201)), "login despite insufficient gold")
	hud._level_banner.find_child("Dismiss", true, false).pressed.emit()
	app._dispatch_frame(1042, 0, {"skills":[]})
	check(not hud._level_banner.visible, "dismiss persists through sync")
	app._dispatch_frame(1101, 0, {"ok":true,"skillId":201,"level":1,"gold":4600})
	check(not hud.get_node("QuickBtn_skills/LearnBadge").visible, "learn clears badge")
	app._dispatch_frame(1018, 0, {"leveledUp":true,"level":16})
	await create_timer(1.6).timeout
	check(hud._level_banner.visible and hud._level_banner_sub.text.contains("冰咆哮") and not hud._level_banner_sub.text.contains(ServerRules.skill_name(201)), "jump past unlock")
	await snap("prompt", 1280)
	check(hud.get_node("QuickBtn_skills/LearnBadge").is_visible_in_tree(), "quick skill badge")
	await snap("prompt", 844)
	check(hud.get_node("MenuButton/LearnBadge").is_visible_in_tree(), "compact menu badge")
	check(hud._level_banner.size.y < 100, "compact prompt after text wraps")
	hud._level_banner_btn.pressed.emit()
	await snap("panel", 844)
	var ui = hud.get_node("SkillsPanel")
	check(ui.rows.find_child("LearnBadge", true, false) != null, "learnable row badge")
	await snap("panel", 1280)
	ui.queue_free()
	await process_frame
	hud.show_level_up_banner(17)
	check(hud._level_banner_action == "equip", "no repeated prompt")
	app._dispatch_frame(1101, 0, {"ok":true,"skillId":202,"level":1})
	check(not hud.get_node("MenuButton/LearnBadge").visible, "learn clears compact badge")
	app._clear_skill_levels()
	check(app.skill_notices_seen.is_empty() and not app.skills_synced, "session reset")
	world.queue_free()
	await process_frame
	print("learn_guide_verify: %d failures" % failures)
	quit(1 if failures else 0)
