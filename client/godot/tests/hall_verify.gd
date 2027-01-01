extends SceneTree

var failures := 0

func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app := root.get_node("GameApp")
	app.offline = true
	var ui = load("res://scripts/ui/rank_ui.gd").new()
	root.add_child(ui)
	await process_frame
	ui.hall_tab.pressed.emit()
	app.rank_result.emit({"ok": true})
	check(ui.rows.get_child(0).text == "暂无名人堂记录", "legacy empty state")
	var champs := []
	for data in [["等级", "星辰剑圣", "3 转 · Lv.380", "巅峰王者"], ["战力", "雪域风暴", "187650 战力", "无双战神"], ["竞技场", "暗夜行者", "2310 分", "竞技之王"], ["万魔塔", "月光精灵", "第 96 层", "通天霸主"], ["战盟", "永恒之翼", "28600 盟经验", "荣耀盟主"]]:
		champs.append({"board": data[0], "name": data[1], "score": data[2], "title": data[3]})
	app.rank_result.emit({"ok": true, "serverNow":1798761600, "hallGold":100000, "hall": [{"week":"2026-12-28", "until":1798992000, "baseline":false, "champions":champs}, {"week":"2026-12-21", "baseline":true, "champions":champs.slice(0, 2)}]})
	check(ui.rows.get_child_count() == 5, "five champions")
	ui.headings.get_child(0).get_child(0).pressed.emit()
	check(ui.week == 1 and ui.rows.get_child_count() == 2 and ui.rows.get_child(0).get_child(0).get_child(3).text == "—", "history baseline without titles")
	ui.headings.get_child(0).get_child(2).pressed.emit()
	check(ui.week == 0, "return to current week")
	for size in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = size
		for i in 6:
			await process_frame
		await RenderingServer.frame_post_draw
		check(root.get_visible_rect().encloses(ui.panel.get_global_rect()) and ui.scroll.get_global_rect().encloses(ui.rows.get_global_rect()), "all rows fit %s" % size)
		var dir := OS.get_environment("HALL_SHOTS")
		if dir != "":
			check(root.get_texture().get_image().save_png(dir + "/hall_%dx%d.png" % [size.x,size.y]) == OK, "screenshot")
	ui.level_tab.pressed.emit()
	check(not ui.hall and ui.headings.get_child_count() == 1, "return to rank")
	print("hall_verify: ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
