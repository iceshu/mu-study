extends SceneTree

const OUT := "/home/hatch/workspace/mu-game-work/fashion2-g146/after/"
var failures := 0

func check(ok: bool, label: String) -> void:
	print("PASS: " if ok else "FAIL: ", label)
	if not ok: failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1280,720)
	var app := root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 12
	app.my_class = 1
	var rows := [
		{"id":1,"name":"霜月骑士","tint":"65bbff","aura":"54ebff","frame":"95deff","owned":true},
		{"id":2,"name":"曙光圣卫","tint":"ffbf58","aura":"ff9138","frame":"ffe393","owned":false},
		{"id":3,"name":"绯夜领主","tint":"ff4770","aura":"ff244b","frame":"ff9baf","owned":false},
		{"id":4,"name":"星界幻影","tint":"be73ff","aura":"a15bff","frame":"eac1ff","owned":true}]
	for row in rows: row.merge({"ready":true,"source":"成就","gold":0})
	app._world_handler.handle_wardrobe(1179,0,{"rows":rows,"appearance":rows[0],"gold":42000,"defense":2,"cap":3})
	var book = load("res://scripts/ui/achievement_ui.gd").new()
	root.add_child(book)
	book.panel.get_node("WardrobeButton").pressed.emit()
	var show_ui = book.get_node("Wardrobe")
	var board := {"week":"2026-12-28","entered":0,"voted":0,"page":0,"more":false,"gold":[30000,18000,10000],"rows":[
		{"entry":23,"name":"长夜星河","costume":4,"votes":38,"mine":false},
		{"entry":12,"name":"流火","costume":3,"votes":26,"mine":false},
		{"entry":17,"name":"圣光旅人","costume":2,"votes":19,"mine":false}]}
	show_ui.toggle.pressed.emit()
	app._dispatch_frame(1239, 0, board)
	show_ui.rows.get_child(1).pressed.emit()
	var state := {}
	var top := [{"rank":1,"name":"霜月","count":96},{"rank":2,"name":"星河","count":85},{"rank":3,"name":"风之旅人","count":74}]
	for dims in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = dims
		await process_frame
		var entry: Button = show_ui.season
		check(entry.is_visible_in_tree() and show_ui.panel.get_global_rect().encloses(entry.get_global_rect()) and entry.get_global_rect().size.y >= 44, "fashion entry fits")
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png(OUT + "fashion_%dx%d.png" % [dims.x,dims.y]) == OK, "capture entry")
		entry.pressed.emit()
		var ui = show_ui.get_node("FashionBoard")
		check(not show_ui.panel.visible and ui.personal.text.contains("连接服务器"), "offline season only")
		for mode in ["season", "empty"]:
			state.season = {"month":"2027-01","gold":[100000,60000,30000],"top":[] if mode=="empty" else top,"me":{"rank":0} if mode=="empty" else top[1]}
			app._dispatch_frame(1239, 1, JSON.parse_string(JSON.stringify(state)))
			await process_frame
			await process_frame
			await RenderingServer.frame_post_draw
			check(ui.is_visible_in_tree() and Rect2(Vector2.ZERO,Vector2(dims)).encloses(ui.get_global_rect()), "fits " + mode)
			for child in ui.get_children():
				if not ui.get_global_rect().encloses(child.get_global_rect()) or (child is Button and child.size.y < 44):
					check(false, child.name + " bounds")
			if mode == "season":
				check(ui.month.text.contains("时装赛季") and ui.personal.text.contains("第 2 名") and ui.rows[2].text == "96" and ui.rows[11].text == "30000", "personal rank, votes and gold")
				app._dispatch_frame(1239, 0, board)
				check(ui.rows[2].text == "96", "weekly response preserves board")
			else:
				check(ui.personal.text.contains("未上榜") and ui.rows[1].text == "虚位以待", "empty refresh")
			var img := root.get_texture().get_image()
			check(img.get_size() == dims and img.save_png(OUT + "%s_%dx%d.png" % [mode,dims.x,dims.y]) == OK, "capture " + mode)
		ui.reload_board.pressed.emit()
		state.season = {"msg":"赛季榜查询失败，请刷新"}
		app._dispatch_frame(1239, 1, state)
		check(ui.personal.text == state.season.msg and ui.reload_board.is_visible_in_tree(), "retry")
		state.season = null
		app._dispatch_frame(1239, 1, state)
		check(ui.personal.text.contains("暂未开放"), "disabled")
		for child in ui.get_children():
			if child is Button and child.text == "返回时装秀":
				child.pressed.emit()
		await process_frame
		check(show_ui.panel.visible and show_ui.show_mode and show_ui.board == board, "returns to weekly show")
	book.queue_free()
	await process_frame
	print("fashionseason_verify: ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
