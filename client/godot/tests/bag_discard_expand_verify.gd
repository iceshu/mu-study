extends SceneTree

const OUT := "/home/hatch/workspace/verification/bag-discard-expand"
var failures := 0
var commands: Array = []
func check(ok: bool, message: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", message])
	if not ok: failures += 1
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	var app = root.get_node("GameApp")
	app.offline = true
	app.inventory_command_requested.connect(func(cmd: int, payload: Dictionary) -> void: commands.append([cmd, payload]))
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var hud = load("res://scripts/ui/mu_hud.gd").new()
	root.add_child(hud)
	await process_frame
	for vp in [Vector2i(1280, 720), Vector2i(844, 390)]:
		root.size = vp
		app.inventory.apply_sync({"gold": 200000, "capacity": 40, "maximum": 80, "expandStep": 8, "expandCost": 50000, "slots": [{"slot":0,"tplId":101,"count":9}]})
		hud._bag_panel.page = 0
		hud.open_panel("bag")
		await process_frame
		check(hud._bag_panel.expand_button.visible and not hud._bag_panel.expand_button.disabled, "expand available %s" % vp)
		var expansion: Button = hud._bag_panel.expand_button
		print("EXPANSION_RECT ", expansion.get_global_rect(), " panel ", hud._panel_rect(hud._vp()))
		check(Rect2(Vector2.ZERO, Vector2(vp)).encloses(expansion.get_global_rect()), "expansion button within viewport")
		check(expansion.size.y >= expansion.get_combined_minimum_size().y, "expansion text fits button")
		hud.item_detail.show_item(0)
		await process_frame
		hud.item_detail.request_discard()
		await process_frame
		var row: HBoxContainer = hud.item_detail.buttons_row
		check(Rect2(Vector2.ZERO, Vector2(vp)).encloses(row.get_global_rect()), "detail actions within viewport")
		var dialog = hud.item_detail.discard_confirm
		check(Rect2(Vector2.ZERO, Vector2(vp)).encloses(Rect2(Vector2(dialog.position), Vector2(dialog.size))), "discard dialog in viewport %s" % vp)
		check(dialog.dialog_text.contains("不可撤销") and dialog.dialog_text.contains("不会掉到地面"), "destruction warning")
		await shot("discard_%dx%d.png" % [vp.x, vp.y])
		dialog.hide()
		dialog.confirmed.emit()
		check(commands.back() == [Proto.C2S_DISCARD_ITEM, {"slot":0,"count":9}], "discard exact command")
		check(app.inventory.bag[0].count == 9 and app.inventory.gold == 200000, "discard waits for authoritative sync")
		hud._bag_panel.request_expand()
		await process_frame
		check(Rect2(Vector2.ZERO, Vector2(vp)).encloses(Rect2(Vector2(hud._bag_panel.confirm.position), Vector2(hud._bag_panel.confirm.size))), "expansion dialog within viewport")
		await shot("expand_confirm_%dx%d.png" % [vp.x, vp.y])
		hud._bag_panel.confirm.hide()
		hud._bag_panel.confirm.confirmed.emit()
		check(commands.back() == [Proto.C2S_EXPAND_BAG, {}], "expansion command")
		check(app.inventory.capacity == 40 and app.inventory.gold == 200000, "expansion waits for sync")
		app.inventory.apply_sync({"gold":150000,"capacity":48,"maximum":80,"expandStep":8,"expandCost":50000,"slots":[{"slot":47,"tplId":101,"count":2}]})
		hud.open_panel("bag")
		hud._bag_panel.page = 1
		hud._refresh_inventory()
		await process_frame
		var count := 0
		for i in range(80):
			if hud._item_buttons[i].visible: count += 1
		check(count == 8 and hud._item_buttons[47].visible, "48 slots: second page has eight visible cells")
		check(hud._item_buttons[47].size.x >= 44, "expanded slots retain tap target")
		check(hud._bag_panel.expand_button.text.contains("48/80"), "capacity label updates")
		check(hud._bag_panel.page_button.visible, "pagination visible")
		await shot("expanded_%dx%d.png" % [vp.x, vp.y])
		app.inventory.apply_sync({"capacity":80,"slots":[]})
		hud._refresh_inventory()
		check(hud._bag_panel.expand_button.disabled, "max capacity disables expansion")
		hud.close_panel()
	hud.queue_free()
	await process_frame
	print("bag_discard_expand_verify: %d failures" % failures)
	quit(1 if failures else 0)
func shot(filename: String) -> void:
	await process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(OUT.path_join(filename))
