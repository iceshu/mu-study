extends SceneTree

var failures := 0

func check(ok: bool, label: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + label)
	if not ok: failures += 1

func shows(panel: Control, text: String) -> bool:
	for c in panel.get_children():
		if c is Label and text in c.text: return true
	return false

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var out := OS.get_environment("RUNEWORD_OUT")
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
	var entry: Button = daily.panel.get_node("Runeword")
	check(not entry.get_rect().intersects(daily.panel.get_node("Artifact").get_rect()), "daily entry spacing")
	entry.pressed.emit()
	var ui = daily.get_node("RunewordUI")
	check(not daily.panel.visible and not ui.panel.has_node("Socket0"), "offline")
	var s := {"gear":[],"cost":12,"balance":6,"runes":"炎岩风","msg":"","recipes":[
		{"name":"烈阳","sequence":"炎风炎","attack":15,"defense":0},
		{"name":"磐城","sequence":"岩炎岩","attack":0,"defense":12},
		{"name":"星岚","sequence":"风岩炎","attack":8,"defense":6}]}
	app._dispatch_frame(1252,1,s)
	check(not ui.panel.has_node("Remove"), "empty gear")
	s.gear = [{"slot":"weapon","level":9,"name":"破坏之剑","sequence":"风岩","token":"a","active":""},{"slot":"armor","level":7,"name":"龙王铠甲","sequence":"","token":"b","active":""}]
	app._dispatch_frame(1252,2,s)
	check(ui.panel.get_node("Socket0").disabled and not ui.panel.get_node("Remove").disabled, "insufficient essence")
	check(shows(ui.panel, "2/3") and shows(ui.panel, "星岚 · 还缺 炎 · 下一枚 炎") and shows(ui.panel, "差 6 精华"), "ordered progress and deficit")
	check(shows(ui.panel, "预览   物攻/魔攻 +8   物防 +6"), "mixed bonus preview")
	ui.panel.get_node("Next").pressed.emit()
	check(ui.slot == "armor" and ui.panel.get_node("Remove").disabled, "switch gear")
	check(shows(ui.panel, "差 30 精华") and not shows(ui.panel, "2/3"), "gear resets progress")
	ui.panel.get_node("Recipe0").pressed.emit()
	check(shows(ui.panel, "还缺 炎→风→炎") and ui.sequence == "", "preview repeated runes without engraving")
	ui.panel.get_node("Recipe0").pressed.emit()
	s.gear[1].sequence = "炎岩炎"
	ui.refresh(s)
	check(shows(ui.panel, "烈阳 · 先移除末 2 枚，再刻 风→炎"), "recover longest prefix")
	s.gear[1].sequence = "岩"
	ui.refresh(s)
	check(shows(ui.panel, "磐城 · 还缺 炎→岩") and shows(ui.panel, "差 18 精华"), "ordered suffix and total deficit")
	ui.panel.get_node("Recipe2").pressed.emit()
	check(shows(ui.panel, "先移除末 1 枚，再刻 风→岩→炎") and shows(ui.panel, "差 30 精华"), "replacement costs all new runes")
	ui.refresh(s)
	check(ui.goal == "风岩炎", "preserve preview across refresh")
	ui.panel.get_node("Prev").pressed.emit()
	check(ui.pinned == "", "switch clears preview")
	s.balance = 126
	app._dispatch_frame(1252,3,s)
	check(not ui.panel.get_node("Socket0").disabled, "can socket")
	check(shows(ui.panel, "完成需 12 精华") and ui.panel.get_node("Socket0").text == "刻炎★", "affordable final rune")
	for dims in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = dims
		if dims.x == 844:
			s.gear[0].merge({"sequence":"风岩炎","active":"星岚","token":"c"},true)
			s.balance -= 12
			app._dispatch_frame(1252,4,s)
			check(ui.panel.get_node("Socket0").disabled and ui.sequence == "风岩炎", "full word")
			check(shows(ui.panel, "3/3") and shows(ui.panel, "生效   物攻/魔攻 +8   物防 +6"), "applied bonus")
		for frame in 4: await process_frame
		await RenderingServer.frame_post_draw
		check(Rect2(Vector2.ZERO,Vector2(dims)).encloses(ui.panel.get_global_rect()), "fits " + str(dims))
		for c in ui.panel.get_children():
			check(ui.panel.get_global_rect().encloses(c.get_global_rect()) and (not c is Button or c.get_global_rect().size.y >= 44), c.text)
		var img := root.get_texture().get_image()
		check(img.get_size() == dims and img.save_png(out.path_join("runeword_%dx%d.png" % [dims.x,dims.y])) == OK, "saved " + str(dims))
	ui.panel.get_node("Recipe1").pressed.emit()
	check(shows(ui.panel, "失去「星岚」") and shows(ui.panel, "再刻 岩→炎→岩") and shows(ui.panel, "完成需 36 精华"), "active replacement warning and cost")
	ui.panel.get_node("Close").pressed.emit()
	await process_frame
	check(daily.panel.visible, "returns to daily")
	print("runeword_verify: ", "PASS" if failures==0 else "FAIL")
	quit(0 if failures==0 else 1)
