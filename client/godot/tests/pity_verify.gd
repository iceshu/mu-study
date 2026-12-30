extends SceneTree

const OUT := "/home/hatch/workspace/mu-game-work/pity-g62/after/"
var failures := 0

func check(ok: bool, title: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + title)
	if not ok: failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app := root.get_node("GameApp")
	app.offline = true
	var sync := {"gold": 90000, "pityRules": {"cap":4, "step":10, "charm":210, "boost":15}, "slots":[
		{"slot":0,"tplId":1,"count":1,"lvl":6,"pity":2}, {"slot":1,"tplId":202,"count":8},
		{"slot":2,"tplId":210,"count":3}, {"slot":3,"tplId":2,"count":1,"lvl":6,"pity":4},
		{"slot":4,"tplId":204,"count":2}]}
	app._on_frame(1026, 0, sync)
	var ui = load("res://scripts/ui/enhance_ui.gd").new()
	root.add_child(ui)
	ui.open_item(0)
	check(ui.pity_label.text.contains("2 / 4") and not ui.charm_btn.visible, "progress without a jewel")
	ui.select_jewel(1)
	check(ui.pity_row.visible and ui.pity_label.text.contains("2 / 4") and ui.pity_label.text.contains("70%"), "server item progress and bonus")
	ui.charm_btn.pressed.emit()
	check(ui.use_charm and ui.pity_label.text.contains("85%") and app.enhance_payload(0,1,true).useCharm, "charm opt-in and preview")
	for resolution in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = resolution
		for i in 6: await process_frame
		await RenderingServer.frame_post_draw
		var viewport := Rect2(Vector2.ZERO, Vector2(resolution))
		check(viewport.encloses(ui.panel.get_global_rect()) and ui.charm_btn.size.y >= 44 and ui.confirm.size.y >= 44, "panel and touch targets %s" % resolution)
		var image := root.get_texture().get_image()
		check(image.get_size() == resolution and image.save_png(OUT + "pity_%dx%d.png" % [resolution.x,resolution.y]) == OK, "capture %s" % resolution)
	app._on_frame(1026, 0, sync)
	check(not ui.use_charm, "inventory changes clear opt-in")
	ui.select_item(3)
	check(not ui.use_charm and ui.charm_btn.disabled and ui.pity_label.text.contains("本次必成"), "guarantee disallows waste")
	ui.select_jewel(4)
	check(not ui.pity_row.visible, "addition excluded")
	ui.select_jewel(1)
	sync.slots[3].erase("pity")
	sync.slots[3].lvl = 7
	sync.slots[2].count = 0
	app._on_frame(1026, 0, sync)
	check(ui.charm_btn.disabled and ui.pity_label.text.contains("0 / 4") and ui.pity_label.text.contains("50%"), "reset and inventory refresh")
	sync.erase("pityRules")
	app._on_frame(1026, 0, sync)
	check(not ui.pity_row.visible, "old server fallback")
	print("pity_verify: %s (%d failures)" % ["PASS" if not failures else "FAIL", failures])
	quit(1 if failures else 0)
