extends SceneTree

var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, text: String) -> void:
	print(("PASS " if ok else "FAIL ") + text)
	if not ok:
		failures += 1

func shot(tag: String) -> void:
	await create_timer(0.35).timeout
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var out := OS.get_environment("ECONOMY_SHOTS")
	if out.is_empty():
		out = "user://"
	check(image.get_size() == Vector2i(1280, 844) and image.save_png(out.path_join(tag + ".png")) == OK, tag)

func run() -> void:
	root.size = Vector2i(1280, 844)
	var app := root.get_node("GameApp")
	app.offline = true
	app.map_id = "lorencia"
	app.inventory.apply_sync({"gold": 270000, "slots": [{"slot": 0, "tplId": 201, "count": 6}, {"slot": 1, "tplId": 208, "count": 10}]})
	var hud = load("res://scripts/ui/mu_hud.gd").new()
	root.add_child(hud)
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await process_frame
	hud._ensure_hud_phase2()
	hud._layout_touch_ui()
	hud.show_npc_dialog(5, "混沌哥布林")
	hud._npc_pending_id = 5
	hud._npc_pending_seq = 10
	hud._on_npc_frame(1033, 10, {"ok": true, "npcId": 5, "kind": "chaos", "conversions": [
		{"id": 1, "input": 201, "need": 2, "output": 202, "yield": 1},
		{"id": 2, "input": 202, "need": 2, "output": 203, "yield": 1},
		{"id": 3, "input": 208, "need": 5, "output": 209, "yield": 1}]})
	await create_timer(0.3).timeout
	var entry = hud.dialog_actions.get_node("ConvertButton")
	check(entry.is_visible_in_tree() and entry.size.y >= 44, "conversion reachable from dialog")
	entry.pressed.emit()
	await process_frame
	var ui = hud.get_node("ConversionUI")
	ui.quantity.value = 2
	check(ui.rows[0].cost.text.contains("×4") and ui.rows[0].product.text.contains("×2") and ui.rows[1].action.disabled and not ui.rows[0].action.disabled, "stock and batch costs")
	ui.pending = 15
	ui._reply(1282, 14, {"msg": "stale"})
	check(ui.pending == 15, "ignores old response")
	ui._reply(1282, 15, {"ok": true, "msg": "转换成功 · 灵魂宝石 ×2"})
	check(ui.message.text.contains("成功") and app.inventory.bag[0].count == 6, "reply does not predict inventory")
	app.inventory.apply_sync({"gold": 270000, "slots": [{"slot": 0, "tplId": 201, "count": 2}, {"slot": 1, "tplId": 208, "count": 10}, {"slot": 2, "tplId": 202, "count": 2}]})
	check(ui.rows[0].action.disabled, "refresh on authoritative inventory")
	check(ui.size.x >= 740 and ui.size.y >= 360, "overlay fills HUD")
	await shot("conversion")
	check(Rect2(Vector2.ZERO, ui.size).encloses(ui.panel.get_rect()) and ui.panel.size.y <= 482, "desktop frame and result visible")
	ui.set_anchors_preset(Control.PRESET_TOP_LEFT)
	ui.size = Vector2(740, 360)
	await process_frame
	await process_frame
	check(Rect2(Vector2.ZERO, ui.size).encloses(ui.panel.get_rect()) and ui.rows[0].action.size.y >= 44, "mobile panel and touch target")
	ui.queue_free()
	await process_frame
	var shop = load("res://scripts/ui/shop_ui.gd").new()
	hud.add_child(shop)
	shop.open_shop(2, [{"tplId": 201, "base": 50000, "buy": 52500, "sell": 26250}])
	shop.select_item(201)
	check(shop._unit_price() == 52500 and shop.compare.text.contains("50000"), "dynamic buy vs base")
	await shot("shop_market")
	shop.set_tab(true)
	shop.select_item(0)
	check(shop._unit_price() == 26250 and shop.action.text.contains("52500"), "dynamic sale total")
	shop.pending = true
	shop._result({"ok": false, "quotes": [{"tplId": 201, "base": 50000, "buy": 55000, "sell": 27500}]})
	check(shop._unit_price() == 27500, "requote on conflict")
	hud.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)
