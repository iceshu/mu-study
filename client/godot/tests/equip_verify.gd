extends SceneTree

var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	print("PASS: " if ok else "FAIL: ", message)
	if not ok: failures += 1

func shot(tag: String) -> void:
	for i in 4: await process_frame
	await RenderingServer.frame_post_draw
	var out := OS.get_environment("EQUIP_SHOTS")
	if out.is_empty(): out = "user://"
	check(root.get_texture().get_image().save_png(out.path_join(tag + ".png")) == OK, tag)

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1280, 720)
	var app := root.get_node("GameApp")
	app.offline = true
	app.my_class = 1
	app.latest_attrs = {"power":2450}
	app.free_points = 3
	var sync := {"gearScore":true, "equip":[{"slot":"weapon","tplId":1,"score":65},
		{"slot":"helmet","tplId":18,"score":40}, {"slot":"armor","tplId":31,"score":75}], "slots":[
		{"slot":0,"tplId":2,"count":1,"score":120,"scoreDelta":55,"powerDelta":-10,"enhanceGain":28},
		{"slot":1,"tplId":5,"count":1,"score":100,"scoreDelta":35,"powerDelta":60,"enhanceGain":25,"lvl":2},
		{"slot":2,"tplId":32,"count":1,"score":85,"scoreDelta":85,"powerDelta":34},
		{"slot":3,"tplId":101,"count":2}, {"slot":4,"tplId":4,"count":1,"powerDelta":-55}]}
	sync.slots[1].setChanges = [{"name":"坚革套装","before":2,"after":1,"stats":{"hp":10}},{"name":"青铜套装","before":1,"after":2,"stats":{"atk":4,"def":4}}]
	app.inventory.apply_sync(sync)
	var hud = load("res://scripts/ui/mu_hud.gd").new()
	root.add_child(hud)
	await process_frame
	hud._ensure_hud_phase2()
	hud.open_equip()
	await create_timer(0.35).timeout
	for vp in [Vector2i(1280, 720), Vector2i(844, 390)]:
		root.size = vp
		await process_frame
		hud._layout_touch_ui()
		await shot("equip_%d" % vp.x)
		var entry = hud.get_node("PanelHost/GearCompare")
		check(entry.is_visible_in_tree(), "comparison accessible")
		check(hud._equip_panel.free_points_label().text.contains("穿戴总评分 180"), "sum only worn scores")
		entry.pressed.emit()
		var ui = hud.get_node("EquipCompare")
		await shot("compare_%d" % vp.x)
		check(root.get_visible_rect().encloses(ui.panel.get_global_rect()) and ui.actions[0].get_global_rect().size.y >= 44, "mobile fit and targets")
		check(ui.rows.size() == 4 and ui.rows[0].slot == 1 and ui.rows[2].slot == 0, "power over score; potions excluded")
		check(ui._hint(ui.rows[2]).contains("+18") and ui._hint(ui.rows[2]).contains("先强化"), "upgrade crosses break-even")
		var font: Font = ui.actions[0].get_theme_font("font")
		check(font.get_string_size(ui._hint(ui.rows[2]), HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x <= 312, "break-even preview fits before inspect button")
		var change: String = ui._set_preview(ui.rows[0])
		check(font.get_string_size("套装预览   " + change, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x <= 600, "both set changes fit")
		check(change.contains("坚革 2→1件 失去2件档") and change.contains("青铜 1→2件 激活2件档"), "independent tier changes: " + change)
		check(change.contains("生命-10") and change.contains("攻击+4") and hud.item_detail.delta_text(ui.rows[0]).contains("防御+4"), "signed server tiers in both views")
		check(ui._set_preview({"tplId":5,"equipBlocked":true}).contains("未满足"),"no false activation")
		check(ui._set_preview({"tplId":1}).contains("还差2件激活4件档"), "same set replacement does not add a piece")
		check(ui._power(ui.rows[0]) == "战力 2450 → 2510 (+60)" and ui._score(ui.rows[2]) == "单件评分 65 → 120 (+55)", "swap power separate from item score")
		check(ui._hint({"powerDelta":0}).contains("穿戴要求"), "zero may indicate unmet requirements")
		ui.next.pressed.emit()
		check(ui.page == 1 and not ui.actions[1].visible, "last page")
		app.inventory.apply_sync({"slots":[{"slot":6,"tplId":2,"count":1}]})
		check(ui.page == 0 and ui._hint(ui.rows[0]).contains("未同步"), "sync clamps page, legacy fallback")
		check(ui._score(ui.rows[0]).contains("未同步") and hud._equip_panel._score_total() == "—", "missing scores are not zero")
		app.inventory.apply_sync({"equip":sync.equip + [{"slot":"boots","tplId":22}]})
		check(ui._set_preview({"tplId":2}).contains("加成不变"), "3 to 2 retains tier")
		app.inventory.apply_sync({})
		check(ui.rows.is_empty() and not ui.actions[0].visible, "empty inventory")
		app.inventory.apply_sync(sync)
		ui.actions[0].pressed.emit()
		await process_frame
		check(hud.item_detail.selected == 1 and not hud.has_node("EquipCompare"), "inspect real bag slot without equipping")
		hud.item_detail.close()
	print("equip_verify: ", "FAIL" if failures else "PASS")
	quit(1 if failures else 0)
