extends SceneTree

var failures := 0

func check(ok: bool, label: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + label)
	if not ok:
		failures += 1

func row_text(ui: Control, index: int) -> String:
	var labels := PackedStringArray()
	for label in ui.rows.get_child(index).find_children("*", "Label", true, false):
		labels.append(label.text)
	return "\n".join(labels)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var app = root.get_node("GameApp")
	var build = load("res://scripts/ui/skill_build.gd")
	app.offline = true
	app._clear_skill_levels()
	for job in ServerRules.class_ids():
		var kit: Array = ServerRules.CLASS_SKILL_ORDER[job].duplicate()
		while kit.size() < 4:
			kit.append(0)
		check(build.order(job, -1) == kit, "default kit %d" % job)
		kit.sort()
		for path in 3:
			var bar: Array = build.order(job, path)
			bar.sort()
			check(bar == kit, "class %d path %d keeps every slot" % [job, path])
	app.my_class = 2
	app.level = 18
	app.inventory.gold = 4200
	app.latest_attrs = {"atk": 90, "matk": 150}
	app.skill_levels[201] = 2
	check(build.order(2, 0) == [201,202,203,0], "learned first")
	app.skill_levels[202] = 1
	check(build.order(2, 0) == [202,201,203,0] and build.order(2, 1)[0] == 201, "mob vs burst")
	check(build.order(3, 2)[0] == 303, "elf sustain opener")
	check(build.preview(201, 2, app.latest_attrs) == "DPS 135.0", "level-scaled magic (351 damage / 2.6s)")
	check(build.preview(101, 0, app.latest_attrs) == "DPS 22.5", "locked physical at level one")
	check(build.rune(303, 0).is_empty() and build.rune(203, 1).is_empty() and build.rune(202, 2).contains("凝神"), "legal sockets only")
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var ui = load("res://scripts/ui/skills_panel.gd").new()
	root.add_child(ui)
	ui.path_buttons[1].pressed.emit()
	check(ui.route.text.find("雷电") < ui.route.text.find("冰咆哮"), "select burst")
	ui.path_buttons[0].pressed.emit()
	check(row_text(ui, 0).contains("栏位 2 → 推荐 1") and row_text(ui, 1).contains("栏位 1 → 推荐 2"), "recommendation does not replace current slots")
	check(row_text(ui, 0).contains("DPS 30.0") and row_text(ui, 0).contains("升至 Lv2  →  DPS 39.0"), "next rank at current magic attack")
	check(row_text(ui, 1).contains("升至 Lv3  →  DPS 166.2"), "last upgrade preview")
	check(row_text(ui, 2).contains("未学习") and row_text(ui, 2).contains("角色等级 18 / 20"), "locked requirements")
	var dash := row_text(ui, -2) # last skill before the footer
	check(dash.contains("天生技能") and dash.contains("（不变）") and not dash.contains("自动升级"), "dash bypasses proficiency")
	var dir := OS.get_environment("G181_OUT")
	for dims in [Vector2i(1280,844), Vector2i(1280,720), Vector2i(844,390)]:
		root.size = dims
		for i in 6: await process_frame
		var bounds: Rect2 = ui.panel.get_global_rect()
		check(Rect2(Vector2.ZERO, Vector2(dims)).encloses(bounds) and bounds.encloses(ui.reset_btn.get_global_rect()) and bounds.encloses(ui.rows.get_child(0).get_global_rect()), "visible first skill and controls %s" % dims)
		var viewport: Rect2 = ui.rows.get_parent().get_global_rect()
		check(viewport.encloses(ui.rows.get_child(0).get_global_rect()), "first upgrade fits without scrolling %s" % dims)
		if not dir.is_empty():
			await RenderingServer.frame_post_draw
			var img := root.get_texture().get_image()
			check(img.get_size() == dims and img.save_png(dir + "/build-%dx%d.png" % [dims.x,dims.y]) == OK, "capture")
	var scroll := ui.rows.get_parent() as ScrollContainer
	for dims in [Vector2i(844,390), Vector2i(1280,720)]:
		root.size = dims
		for i in 5: await process_frame
		scroll.scroll_vertical = int(ui.rows.get_child(2).position.y)
		await RenderingServer.frame_post_draw
		if not dir.is_empty():
			check(root.get_texture().get_image().save_png(dir + "/cost-%dx%d.png" % [dims.x,dims.y]) == OK, "capture costs")
	var actions = ui.rows.get_child(2).get_child(0).get_child(-1)
	check(actions.get_child(0).disabled and actions.get_child(1).text == "差2级 · 缺800金", "both learning gates visible")
	app.level = 20
	app.exp_gain.emit({"level":20})
	actions = ui.rows.get_child(2).get_child(0).get_child(-1)
	check(actions.get_child(1).text == "缺800金", "level gate refreshed")
	app.inventory.gold = 5000
	app.inventory.changed.emit()
	actions = ui.rows.get_child(2).get_child(0).get_child(-1)
	check(not actions.get_child(0).disabled and actions.get_child(1).text == "支付后余 0 金", "exact balance enables learning")
	check(row_text(ui, 2).contains("可学习"), "ready at both exact thresholds")
	ui.apply_btn.pressed.emit()
	check(not ui.changing and ui.status.text.contains("连接") and ServerRules.slot_skill_id(2, 1) == 201, "offline rejection keeps bar")
	app._dispatch_frame(1042, 0, {"bar":[202,201,203,0], "skills":[{"skillId":202,"level":1,"mp":10,"cdMs":2000}]})
	check(ui.status.text.find("冰咆哮") < ui.status.text.find("雷电") and build.mana_rate(202) == 5.0, "synced bar and adjusted costs")
	check(row_text(ui, 0).contains("栏位 1") and not row_text(ui, 0).contains("推荐 1") and row_text(ui, 0).contains("DPS 117.0"), "live bar and cooldown refresh the preview")
	ui.changing = true
	app._dispatch_frame(1224, 0, {"ok":true, "bar":[202,201,203,0]})
	check(not ui.changing and ui.status.text.contains("已应用") and ui.status.text.contains("冰咆哮"), "success shows current order")
	ui.reset_btn.pressed.emit()
	check(not ui.reset_btn.disabled and ServerRules.slot_skill_id(2, 1) == 202, "no optimistic reset")
	app._dispatch_frame(1042, 0, {"bar":[202,201,203,0], "skills":[{"skillId":202,"level":3},{"skillId":203,"level":1}]})
	check(row_text(ui, 0).contains("已满级") and not row_text(ui, 0).contains("升至"), "no level four preview")
	check(row_text(ui, 2).contains("减伤") and row_text(ui, 2).contains("（不变）"), "no fictitious shield increase")
	print("skill_build_verify: %d failures" % failures)
	quit(1 if failures else 0)
