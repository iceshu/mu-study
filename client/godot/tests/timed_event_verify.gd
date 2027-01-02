extends SceneTree

var failures := 0

func check(ok: bool, message: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", message])
	if not ok: failures += 1

func _initialize() -> void:
	run.call_deferred()

func shot(tag: String) -> void:
	for i in 4: await process_frame
	if DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	var dir := OS.get_environment("EVENT_SHOTS")
	if dir.is_empty(): dir = "user://"
	var path := dir.path_join("%s_%dx%d.png" % [tag, root.size.x, root.size.y])
	var image := root.get_texture().get_image()
	check(image.get_size() == root.size and image.save_png(path) == OK, path)

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app := root.get_node("GameApp")
	app.offline = true
	app.map_id = "lorencia"
	app.my_entity_id = 1
	app.my_pos = Vector2i(50, 55)
	app.hp = 100
	app.static_data.start()
	while not StaticGameData.is_ready: await process_frame
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	for i in 8: await process_frame
	var button = world._hud._timed
	check(not button.visible, "hidden without schedule")
	var now := 1700000000000
	var rows := [
		{"name":"双倍经验", "schedule":"每日  12:00-13:00  19:00-21:00", "endMs":now+5100000, "nextMs":now+59100000},
		{"name":"双倍掉落与金币", "schedule":"北京时间  周六 00:00 — 周一 00:00", "endMs":0, "nextMs":now+15900000},
		{"name":"首领突袭", "schedule":"每日  12:30-12:50  20:00-20:20", "endMs":0, "nextMs":now+1500000},
		{"name":"黄金哥布林追猎", "schedule":"每日  12:10-12:25  19:30-19:45  20:30-20:45", "endMs":now+600000, "nextMs":now+3300000, "location":"勇者大陆 (50,68)"},
	]
	app._on_frame(1142, 0, {"serverMs":now, "rows":rows})
	var initial: String = button.text
	await create_timer(1.4).timeout
	check(initial.contains("00:10:00") and initial != button.text, "nearest countdown ticks from server time")
	for size in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = size
		await shot("hud")
		check(button.is_visible_in_tree() and Rect2(Vector2.ZERO, Vector2(size)).encloses(button.get_global_rect()), "event button fits")
		for item in [world._hud.quest_tracker, world._hud._tracker_toggle_btn, world._hud._portrait_button]:
			check(not button.get_global_rect().intersects(item.get_global_rect()), "clear of " + item.name)
		button.pressed.emit()
		await shot("panel")
		check(Rect2(Vector2.ZERO, Vector2(size)).encloses(button.panel.get_global_rect()), "panel fits")
		check(button.clocks.size() == 4 and button.clocks[0].text.contains("进行中") and button.clocks[1].text.contains("下次"), "active and next")
		check(world._hud.dismiss_front(), "dismiss panel")
		await process_frame
	app._on_frame(1051, 0, {"kind":"event", "text":"黄金哥布林追猎已结束"})
	check(world.tip.text == app.chat_messages.back().text and app.chat_messages.back().channel == "system", "banner and system chat")
	var goblin = load("res://scripts/game/entity_view.gd").new()
	goblin.kind = 1
	goblin.display_name = "哥布林"
	var base: Dictionary = goblin.monster_spec()
	goblin.display_name = "黄金哥布林"
	var gold: Dictionary = goblin.monster_spec()
	check(ResourceLoader.exists(gold.model) and base.model == gold.model and gold.scale > base.scale, "shared goblin model")
	goblin.free()
	world.queue_free()
	await process_frame
	print("timed_event_verify: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)
