extends SceneTree

var output := OS.get_environment("ENHANCE_SHOTS")
var failures := 0

func check(ok: bool, title: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + title)
	if not ok: failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	if output.is_empty(): output = "/home/hatch/workspace/mu-game-work/pity-g62/after/"
	DirAccess.make_dir_recursive_absolute(output)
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
	check(ui.pity_meter.value == 2 and ui.pity_meter.max_value == 4, "meter reflects server cap")
	check(ui.batch_btn.text.contains("17.5%"), "three successes use pity once: 70% × 50% × 50%")
	check(ui.charm_btn.text.contains("70% → 85%"), "compare before spending charm")
	ui.charm_btn.pressed.emit()
	check(ui.confirm.text.contains("幸运符 ×1") and ui.confirm.text.contains("免金币") and not ui.batch_btn.visible, "single attempt price with charm")
	check(ui.use_charm and ui.pity_label.text.contains("85%") and app.enhance_payload(0,1,true).useCharm, "charm opt-in and preview")
	var retry: String = ui.failure_preview(app.inventory.bag[0], ui.enhance_rule(6))
	check(retry.contains("3/4") and retry.contains("无符 80%"), "retry increments pity without reusing charm")
	for resolution in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = resolution
		for i in 6: await process_frame
		await RenderingServer.frame_post_draw
		var viewport := Rect2(Vector2.ZERO, Vector2(resolution))
		check(viewport.encloses(ui.panel.get_global_rect()) and ui.charm_btn.size.y >= 44 and ui.confirm.size.y >= 44, "panel and touch targets %s" % resolution)
		var image := root.get_texture().get_image()
		check(image.get_size() == resolution and image.save_png(output.path_join("pity_%dx%d.png" % [resolution.x,resolution.y])) == OK, "capture %s" % resolution)
	app._on_frame(1026, 0, sync)
	check(not ui.use_charm, "inventory changes clear opt-in")
	ui.select_item(3)
	check(not ui.use_charm and ui.charm_btn.disabled and ui.pity_label.text.contains("本次必成"), "guarantee disallows waste")
	var guaranteed := ""
	for entry in ui.growth.get_children(): guaranteed += entry.text
	check(not guaranteed.contains("下次用") and guaranteed.contains("失败回"), "guarantee covers first roll only, not later batch steps")
	ui.select_jewel(4)
	check(not ui.pity_row.visible, "addition excluded")
	ui.select_jewel(1)
	sync.slots[3].erase("pity")
	sync.slots[3].lvl = 7
	sync.slots[2].count = 0
	app._on_frame(1026, 0, sync)
	check(ui.charm_btn.disabled and ui.pity_label.text.contains("0 / 4") and ui.pity_label.text.contains("50%"), "reset and inventory refresh")
	sync.slots[3].lvl = 9
	sync.gold = 500
	sync.slots[1].count = 0
	app._on_frame(1026, 0, sync)
	var preview := ""
	for entry in ui.growth.get_children(): preview += entry.text
	check(ui.confirm.disabled and preview.contains("补充 1 颗灵魂宝石") and preview.contains("还差 9500 金币"), "both material gaps before selection")
	check(preview.contains("失败回 +0") and preview.contains("祝福宝石冲 +1（无符 100%）"), "downgrade changes jewel and base odds")
	sync.slots[1].count = 2
	sync.slots[2].count = 1
	sync.gold = 15000
	app._on_frame(1026, 0, sync)
	check(ui.confirm.text.contains("10000 金币") and not ui.confirm.disabled, "paid attempt price")
	preview = ""
	for entry in ui.growth.get_children(): preview += entry.text
	check(preview.contains("15000 → 5000") and preview.contains("灵魂宝石 2 → 1"), "balances after paid attempt")
	sync.pityRules.boost = 60
	app._on_frame(1026, 0, sync)
	check(ui.charm_btn.text.contains("45% → 100%"), "charm comparison capped at 100%")
	sync.erase("pityRules")
	app._on_frame(1026, 0, sync)
	check(not ui.pity_row.visible, "old server fallback")
	print("pity_verify: %s (%d failures)" % ["PASS" if not failures else "FAIL", failures])
	quit(1 if failures else 0)
