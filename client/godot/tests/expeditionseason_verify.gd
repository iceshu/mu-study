extends SceneTree

const OUT := "/home/hatch/workspace/mu-game-work/expedition2-g152/after/"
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
	var pets := {"collection":{"active":0,"levels":[10,5,3,1],"eggs":2},"bonus":10,
		"rules":{"names":["焰羽","霜翎","暮星","曦光"],"cap":10,"defense":2,"step":3,"feed":800}}
	var routes := [{"name":"林海巡查","seconds":900,"gold":350,"essence":1,"fee":0},
		{"name":"雪原寻踪","seconds":3600,"gold":1200,"essence":3,"fee":6000},
		{"name":"龙巢探宝","seconds":10800,"gold":3200,"essence":8,"fee":18000}]
	var trips := [{"agent":1,"ready":9999,"serial":1,"seconds":900,"gold":350,"essence":1,"unlocked":false},
		{"agent":5,"ready":11324,"serial":2,"seconds":3600,"gold":1200,"essence":3,"unlocked":true},
		{"agent":0,"ready":0,"serial":0,"unlocked":false}]
	var ex := {"now":10000,"available":[2,3,4],"routes":routes,"trips":trips,"gold":23800}
	var run_state := {"active":0,"stages":[],"rows":[],"pets":pets,"expedition":ex}
	app._dispatch_frame(1130, 0, run_state)
	world._hud._sprite_button.pressed.emit()
	var sprite = world._hud.get_node("SpriteUI")
	sprite.tabs[6].pressed.emit()
	await process_frame
	var state := {}
	var top := [{"rank":1,"name":"霜月","count":96},{"rank":2,"name":"星河","count":85},{"rank":3,"name":"风之旅人","count":74}]
	for dims in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = dims
		await process_frame
		var entry: Button = sprite.buttons.back()
		check(entry.is_visible_in_tree() and entry.text == "赛季榜" and sprite.panel.get_global_rect().encloses(entry.get_global_rect()) and entry.get_global_rect().size.y >= 44, "expedition entry fits")
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png(OUT + "expedition_%dx%d.png" % [dims.x,dims.y]) == OK, "capture entry")
		entry.pressed.emit()
		var ui = sprite.get_node("ExpeditionBoard")
		check(not sprite.panel.visible and ui.personal.text.contains("连接服务器"), "offline season only")
		for mode in ["season", "empty"]:
			state.expedition_season = {"month":"2027-01","gold":[100000,60000,30000],"top":[] if mode=="empty" else top,"me":{"rank":0} if mode=="empty" else top[1]}
			app._dispatch_frame(1130, 1, JSON.parse_string(JSON.stringify(state)))
			await process_frame
			await process_frame
			await RenderingServer.frame_post_draw
			check(ui.is_visible_in_tree() and Rect2(Vector2.ZERO,Vector2(dims)).encloses(ui.get_global_rect()), "fits " + mode)
			for child in ui.get_children():
				if not ui.get_global_rect().encloses(child.get_global_rect()) or (child is Button and child.size.y < 44):
					check(false, child.name + " bounds")
			if mode == "season":
				check(ui.month.text.contains("远征赛季") and ui.personal.text.contains("第 2 名") and ui.rows[2].text == "96" and ui.rows[11].text == "30000", "personal rank, claims and gold")
				app._dispatch_frame(1130, 0, run_state)
				app._dispatch_frame(1130, 0, {"season":null})
				check(ui.rows[2].text == "96", "sprite response preserves board")
			else:
				check(ui.personal.text.contains("未上榜") and ui.rows[1].text == "虚位以待", "empty refresh")
			var img := root.get_texture().get_image()
			check(img.get_size() == dims and img.save_png(OUT + "%s_%dx%d.png" % [mode,dims.x,dims.y]) == OK, "capture " + mode)
		ui.reload_board.pressed.emit()
		state.expedition_season = {"msg":"赛季榜查询失败，请刷新"}
		app._dispatch_frame(1130, 1, state)
		check(ui.personal.text == state.expedition_season.msg and ui.reload_board.is_visible_in_tree(), "retry")
		state.expedition_season = null
		app._dispatch_frame(1130, 1, state)
		check(ui.personal.text.contains("暂未开放"), "disabled")
		for child in ui.get_children():
			if child is Button and child.text == "返回远征":
				child.pressed.emit()
		await process_frame
		check(sprite.panel.visible and app.sprites == run_state and sprite.tab == 6 and not sprite.buttons[3].disabled, "returns to active expedition")
	print("expeditionseason_verify: ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
