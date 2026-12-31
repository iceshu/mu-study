extends SceneTree

const OUT := "/home/hatch/workspace/mu-game-work/wall2-g147/after/"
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
	var show_ui = load("res://scripts/ui/wall_ui.gd").new()
	root.add_child(show_ui)
	var board := {"rules":{"postGold":1000,"likeGold":100,"dailyPosts":3,"dailyLikes":10,"maxChars":20},"posts":1,"likes":2,"rows":[]}
	var names := ["霜月", "星河", "风之旅人", "长夜"]
	var notes := ["冰风谷组队，缺一位弓箭手！", "今晚八点，广场喷泉见。", "祝大家都能捡到祝福宝石！", "谁来一起挑战地下城？"]
	for i in 4:
		board.rows.append({"id":i+1,"name":names[i],"stamp":"01-03 18:2%d" % (8-i),"text":notes[i],"likes":21-i*4,"mine":i==1,"liked":i==2})
	app._dispatch_frame(1228, 0, board)
	show_ui.field.text = "一起出发！"
	var state := {}
	var top := [{"rank":1,"name":"霜月","count":96},{"rank":2,"name":"星河","count":85},{"rank":3,"name":"风之旅人","count":74}]
	for dims in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = dims
		await process_frame
		var entry: Button = show_ui.season
		check(entry.is_visible_in_tree() and show_ui.panel.get_global_rect().encloses(entry.get_global_rect()) and entry.get_global_rect().size.y >= 44, "wall entry fits")
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png(OUT + "wall_%dx%d.png" % [dims.x,dims.y]) == OK, "capture entry")
		entry.pressed.emit()
		var ui = show_ui.get_node("WallBoard")
		check(not show_ui.panel.visible and ui.personal.text.contains("连接服务器"), "offline season only")
		for mode in ["season", "empty"]:
			state.season = {"month":"2027-01","gold":[100000,60000,30000],"top":[] if mode=="empty" else top,"me":{"rank":0} if mode=="empty" else top[1]}
			app._dispatch_frame(1228, 1, JSON.parse_string(JSON.stringify(state)))
			await process_frame
			await process_frame
			await RenderingServer.frame_post_draw
			check(ui.is_visible_in_tree() and Rect2(Vector2.ZERO,Vector2(dims)).encloses(ui.get_global_rect()), "fits " + mode)
			for child in ui.get_children():
				if not ui.get_global_rect().encloses(child.get_global_rect()) or (child is Button and child.size.y < 44):
					check(false, child.name + " bounds")
			if mode == "season":
				check(ui.month.text.contains("留言赛季") and ui.personal.text.contains("第 2 名") and ui.rows[2].text == "96" and ui.rows[11].text == "30000", "personal rank, likes and gold")
				app._dispatch_frame(1228, 0, board)
				check(ui.rows[2].text == "96", "wall response preserves board")
			else:
				check(ui.personal.text.contains("未上榜") and ui.rows[1].text == "虚位以待", "empty refresh")
			var img := root.get_texture().get_image()
			check(img.get_size() == dims and img.save_png(OUT + "%s_%dx%d.png" % [mode,dims.x,dims.y]) == OK, "capture " + mode)
		ui.reload_board.pressed.emit()
		state.season = {"msg":"赛季榜查询失败，请刷新"}
		app._dispatch_frame(1228, 1, state)
		check(ui.personal.text == state.season.msg and ui.reload_board.is_visible_in_tree(), "retry")
		state.season = null
		app._dispatch_frame(1228, 1, state)
		check(ui.personal.text.contains("暂未开放"), "disabled")
		for child in ui.get_children():
			if child is Button and child.text == "返回留言墙":
				child.pressed.emit()
		await process_frame
		check(show_ui.panel.visible and show_ui.rows == board.rows and show_ui.field.text == "一起出发！", "returns to wall with draft")
	show_ui.queue_free()
	await process_frame
	print("wallseason_verify: ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
