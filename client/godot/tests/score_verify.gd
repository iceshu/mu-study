extends SceneTree

var errors := 0
var commands: Array = []

func check(ok: bool, label: String) -> void:
	print("PASS: " if ok else "FAIL: ", label)
	if not ok:
		errors += 1

func _initialize() -> void:
	call_deferred("run")

func capture(tag: String) -> void:
	await create_timer(0.3).timeout
	await RenderingServer.frame_post_draw
	var out := OS.get_environment("SCORE_OUT")
	if not out.is_empty():
		var image := root.get_texture().get_image()
		check(image.get_size() == root.size and image.save_png(out.path_join("%s_%dx%d.png" % [tag, root.size.x, root.size.y])) == OK, tag + " screenshot")

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app := root.get_node("GameApp")
	app.offline = true
	app.inventory_command_requested.connect(func(cmd: int, data: Dictionary) -> void: commands.append([cmd, data]))
	var hud = load("res://scripts/ui/mu_hud.gd").new()
	root.add_child(hud)
	await process_frame
	hud._ensure_hud_phase2()
	var panel = hud._bag_panel
	for vp in [Vector2i(1280, 720), Vector2i(844, 390)]:
		root.size = vp
		await process_frame
		app._on_frame(1026, 0, {"gearScore": true, "capacity": 48, "gold": 36850, "slots": [
			{"slot":0,"tplId":1,"count":1,"lvl":7,"score":280,"scoreDelta":175},
			{"slot":1,"tplId":19,"count":1,"score":72,"scoreDelta":-35},
			{"slot":2,"tplId":1,"count":1,"lvl":2,"score":105,"scoreDelta":0},
			{"slot":3,"tplId":101,"count":9}, {"slot":4,"tplId":204,"count":3}],
			"equip":[{"slot":"weapon","tplId":1,"lvl":2,"score":105},{"slot":"armor","tplId":19,"lvl":1,"score":107}]})
		hud.open_panel("bag")
		await capture("bag")
		var buttons := [panel.sort_button, panel.best_button, panel.salvage_button, panel.page_button, hud._close_button]
		for a in buttons:
			check(a.visible and Rect2(Vector2.ZERO, Vector2(vp)).encloses(a.get_global_rect()), a.text + " fits")
			for b in buttons:
				if a != b and a.get_global_rect().intersects(b.get_global_rect()):
					check(false, a.text + " overlaps " + b.text)
		panel.sort_button.pressed.emit()
		panel.best_button.pressed.emit()
		check(commands.slice(-2) == [[1210,{"action":"sort"}],[1210,{"action":"best"}]], "score actions")
		check(app.inventory.bag[0].lvl == 7 and app.inventory.equip.weapon.score == 105, "no speculative swap")
		for i in [1, 2, 3, 0]:
			hud._on_item_pressed(i)
			var text: String = hud.item_detail.subtitle.text
			check(text.is_empty() if i == 3 else text.contains(["当前 105  ↑ +175", "↓ -35", "持平"][i]), "score comparison %d" % i)
		await capture("compare")
		var detail: Rect2 = hud.item_detail.panel.get_global_rect()
		check(Rect2(Vector2.ZERO, Vector2(vp)).encloses(detail), "detail fits")
		check(detail.encloses(hud.item_detail.subtitle.get_global_rect()), "score inside detail")
		check(hud._item_buttons[0].get_node("Score").text == "↑280", "grid score")
		hud.item_detail.close()
		app.inventory.apply_sync({})
		await process_frame
		check(not panel.best_button.visible and not panel.sort_button.visible, "legacy sync")
		hud.close_panel()
		await create_timer(0.2).timeout
	print("score_verify: ", "PASS" if errors == 0 else "FAIL")
	quit(int(errors > 0))
