extends SceneTree

const OUT := "/home/hatch/workspace/mu-game-work/escort2-g132/after/"
var failures := 0

func check(ok: bool, message: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + message)
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1280, 720)
	var app := root.get_node("GameApp")
	app.offline = true
	app.map_id = "lorencia"
	app.my_name = "星河"
	app.my_entity_id = 1
	app.hp = 100
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await process_frame
	await process_frame
	var hud = world._hud
	var ui = hud.get_node("Escort")
	hud.show_npc_dialog(3, "酒吧老板")
	check(hud.dialog_actions.has_node("EscortButton"), "tavern entry")
	hud.dialog_actions.get_node("EscortButton").pressed.emit()
	var offer := {"tier":2,"left":3,"gold":3500,"exp":500,"radius":6,"destX":50,"destY":92,"fee":1500,"seconds":180,"waves":3,"active":false,"msg":""}
	var top := [{"rank":1,"name":"霜月","count":81},{"rank":2,"name":"星河","count":75},{"rank":3,"name":"风之旅人","count":62}]
	for dims in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = dims
		for mode in ["offer", "season", "empty"]:
			offer.season = {"month":"2027-01","gold":[100000,60000,30000],"top":[] if mode=="empty" else top,"me":{"rank":0} if mode=="empty" else top[1]}
			app._dispatch_frame(1166, 1, JSON.parse_string(JSON.stringify(offer)))
			if mode == "season": ui.season_tab.pressed.emit()
			await process_frame
			await process_frame
			await RenderingServer.frame_post_draw
			var box: Panel = ui.panel if mode == "offer" else ui.board
			var bounds := Rect2(Vector2.ZERO, Vector2(dims))
			check(box.is_visible_in_tree() and bounds.encloses(box.get_global_rect()), "fits " + mode)
			for child in box.get_children():
				if child.visible and (not box.get_global_rect().encloses(child.get_global_rect()) or (child is Button and child.size.y < 44)):
					check(false, child.name + " bounds")
			if mode == "season":
				check(ui.personal.text.contains("第 2 名") and ui.rows[2].text == "81" and ui.rows[11].text == "30000", "personal rank, count and gold")
				ui.reload_board.pressed.emit()
			if mode == "empty": check(ui.personal.text.contains("未上榜") and ui.rows[1].text == "虚位以待", "empty refresh")
			var img := root.get_texture().get_image()
			check(img.get_size() == dims and img.save_png(OUT + "%s_%dx%d.png" % [mode,dims.x,dims.y]) == OK, "capture " + mode)
		offer.season = {"msg":"赛季榜查询失败，请刷新"}
		app._dispatch_frame(1166, 1, offer)
		check(ui.personal.text == offer.season.msg and ui.reload_board.is_visible_in_tree(), "retry")
		offer.season = null
		app._dispatch_frame(1166, 1, offer)
		check(ui.panel.visible and not ui.board.visible and not ui.season_tab.visible, "disabled fallback")
	print("escortseason_verify: ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
