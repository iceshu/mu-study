extends SceneTree

var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, title: String) -> void:
	print("PASS: " if ok else "FAIL: ", title)
	if not ok: failures += 1

func capture(ui, name: String) -> void:
	for i in 6: await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_visible_rect().encloses(ui.panel.get_global_rect()), "panel fits %s" % name)
	check(ui.confirm.size.y >= 44 and ui.source_btn.size.y >= 44, "touch targets")
	var out := OS.get_environment("GROWTH_SHOTS")
	if out.is_empty(): out = "user://"
	check(root.get_texture().get_image().save_png(out.path_join(name+".png")) == OK, name)

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app := root.get_node("GameApp")
	app.offline = true
	app.latest_attrs = {"power":8200}
	var gear := {"slot":0,"tplId":14,"count":1,"lvl":9,"pity":2,"powerDelta":120,"enhanceGain":39,"exc":["hpPct"],
		"reforge":{"gold":6000,"jewel":202,"count":1,"pity":3,"pityCap":8,"lockMultiplier":2,"token":"test"}}
	var sync := {"gold":32000,"pityRules":{"cap":4,"step":10,"charm":210,"boost":15},
		"slots":[gear,{"slot":1,"tplId":202,"count":4},{"slot":2,"tplId":204,"count":3},{"slot":3,"tplId":210,"count":1}],
		"equip":[{"slot":"helmet","tplId":13},{"slot":"pants","tplId":15}]}
	app.inventory.apply_sync(sync)
	var ui = load("res://scripts/ui/enhance_ui.gd").new()
	root.add_child(ui)
	ui.open_item(0)
	check(ui.confirm.disabled and ui.growth.get_child(2).text.contains("10000"), "preview before selecting jewel")
	ui.select_jewel(1)
	check(ui.growth.get_child(0).text.contains("3 / 8") and ui.growth.get_child(1).text.contains("再穿 2 件"), "reforge and worn set progress")
	check(ui.growth.get_child(2).text.contains("65%") and ui.growth.get_child(3).text.contains("8320 → 8359"), "pity and equipped power delta")
	for resolution in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = resolution
		await capture(ui,"growth_%d" % resolution.x)
		ui.source_btn.pressed.emit()
		check(ui.growth.get_child(1).text.contains("暗黑魔王"), "farm link")
		await capture(ui,"sources_%d" % resolution.x)
		ui.source_btn.pressed.emit()
	sync.slots.remove_at(1)
	gear.erase("enhanceGain")
	app.inventory.apply_sync(sync)
	check(ui.confirm.disabled and ui.growth.get_child(3).text.contains("补充"), "missing material and legacy power fallback")
	print("equip_growth_verify: ", "FAIL" if failures else "PASS")
	quit(1 if failures else 0)
