extends SceneTree

var failures := 0

func check(ok: bool, label: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + label)
	if not ok: failures += 1

func has_label(panel: Control, text: String) -> bool:
	for child in panel.get_children():
		if child is Label and child.text.contains(text): return true
	return false

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var out := OS.get_environment("TOTEM_OUT")
	if out.is_empty(): out = OS.get_user_data_dir()
	DirAccess.make_dir_recursive_absolute(out)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app := root.get_node("GameApp")
	app.offline = true
	app.map_id = "lorencia"
	app.my_entity_id = 1
	app.my_name = "Preview"
	app.my_pos = Vector2i(50,55)
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await process_frame
	await process_frame
	world._hud._ensure_hud_phase2()
	var daily = world._hud.open_daily()
	await process_frame
	var entry: Button = daily.panel.get_node("Totem")
	check(not entry.get_rect().intersects(daily.panel.get_node("Runeword").get_rect()), "daily entry spacing")
	entry.pressed.emit()
	var ui = daily.get_node("TotemUI")
	check(not daily.panel.visible and not ui.panel.has_node("Pole0"), "offline")
	var s := {"levels":[3,5,0],"costs":[1000,2500,5000,10000,20000],"steps":[3,4,3],"range":10,"gold":800,"msg":""}
	app._dispatch_frame(1254,1,s)
	check(ui.panel.get_node("Pole0").disabled and ui.panel.get_node("Pole2").disabled, "insufficient gold")
	check(has_label(ui.panel, "还差 9200 金币") and has_label(ui.panel, "还差 200 金币"), "per-pole shortfalls")
	check(has_label(ui.panel, "任务链") and has_label(ui.panel, "押镖"), "gold sources")
	s.gold = 1000
	s.msg = "金币不足"
	app._dispatch_frame(1254,2,s)
	check(not ui.panel.get_node("Pole2").disabled and has_label(ui.panel, "消耗后剩余 0 金币"), "exact funds")
	check(has_label(ui.panel, s.msg) and has_label(ui.panel, "同柱取最高级"), "feedback keeps party rules visible")
	s.msg = ""
	s.gold = 26500
	app._dispatch_frame(1254,3,s)
	check(not ui.panel.get_node("Pole0").disabled and ui.panel.get_node("Pole0").text.contains("升级至 4 级 · 10000 金币"), "upgrade target and cost")
	check(has_label(ui.panel, "消耗后剩余 16500 金币"), "post-upgrade balance")
	check(has_label(ui.panel, "队伍经验  +9%  →  +12%") and has_label(ui.panel, "每人回血  +20") and has_label(ui.panel, "每人回蓝  +0  →  +3"), "party bonus previews")
	check(ui.panel.get_node("Pole1").disabled and ui.panel.get_node("Pole1").text == "已满级", "max level")
	check(not ui.panel.get_node("Pole2").disabled and ui.panel.get_node("Pole2").text.contains("收集"), "collect")
	for dims in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = dims
		for frame in 4: await process_frame
		await RenderingServer.frame_post_draw
		check(Rect2(Vector2.ZERO,Vector2(dims)).encloses(ui.panel.get_global_rect()), "fits " + str(dims))
		for c in ui.panel.get_children():
			check(ui.panel.get_global_rect().encloses(c.get_global_rect()) and (not c is Button or c.get_global_rect().size.y >= 44), c.text)
		var img := root.get_texture().get_image()
		check(img.get_size() == dims and img.save_png(out.path_join("totem_%dx%d.png" % [dims.x,dims.y])) == OK, "saved " + str(dims))
	ui.panel.get_node("Close").pressed.emit()
	await process_frame
	check(daily.panel.visible, "returns to daily")
	print("totem_verify: ", "PASS" if failures==0 else "FAIL")
	quit(0 if failures==0 else 1)
