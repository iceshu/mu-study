extends SceneTree

const OUT := "/home/hatch/workspace/mu-game-work/realm2-g140/after/"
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
	hud._ensure_hud_phase2()
	hud.open_menu()
	hud._tower_button.pressed.emit()
	hud.get_node("TowerUI").panel.get_node("SecretEntry").pressed.emit()
	var realm = hud.get_node("SecretUI")
	var run_state := {"keys":4,"best":2,"tier":0,"seconds":120,"count":6,"gold":1500,"exp":500,"tiers":[
		{"name":"坚壁","hp":50,"attack":0,"loot":20,"gems":1},
		{"name":"狂怒","hp":100,"attack":50,"loot":80,"gems":2},
		{"name":"灾厄","hp":250,"attack":100,"loot":200,"gems":3}]}
	app._dispatch_frame(1189, 0, run_state)
	var state := {}
	var top := [{"rank":1,"name":"霜月","tier":3},{"rank":2,"name":"星河","tier":2},{"rank":3,"name":"风之旅人","tier":1}]
	for dims in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = dims
		await process_frame
		var entry: Button = realm.panel.get_node("RealmSeason")
		check(entry.is_visible_in_tree() and entry.size.y >= 44 and entry.position.x + entry.size.x <= realm.primary.position.x, "realm entry fits")
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png(OUT + "realm_%dx%d.png" % [dims.x,dims.y]) == OK, "capture entry")
		entry.pressed.emit()
		var ui: Panel = realm.get_node("RealmBoard")
		for mode in ["season", "empty"]:
			state.season = {"month":"2027-01","gold":[100000,60000,30000],"top":[] if mode=="empty" else top,"me":{"rank":0} if mode=="empty" else top[1]}
			app._dispatch_frame(1189, 1, JSON.parse_string(JSON.stringify(state)))
			await process_frame
			await process_frame
			await RenderingServer.frame_post_draw
			check(ui.is_visible_in_tree() and Rect2(Vector2.ZERO,Vector2(dims)).encloses(ui.get_global_rect()), "fits " + mode)
			for child in ui.get_children():
				if not ui.get_global_rect().encloses(child.get_global_rect()) or (child is Button and child.size.y < 44):
					check(false, child.name + " bounds")
			if mode == "season":
				check(ui.personal.text.contains("第 2 名") and ui.rows[2].text == "3" and ui.rows[11].text == "30000", "personal rank, clears and gold")
				app._dispatch_frame(1189, 0, run_state)
				check(ui.rows[2].text == "3", "realm response preserves board")
			else:
				check(ui.personal.text.contains("未上榜") and ui.rows[1].text == "虚位以待", "empty refresh")
			var img := root.get_texture().get_image()
			check(img.get_size() == dims and img.save_png(OUT + "%s_%dx%d.png" % [mode,dims.x,dims.y]) == OK, "capture " + mode)
		ui.reload_board.pressed.emit()
		state.season = {"msg":"赛季榜查询失败，请刷新"}
		app._dispatch_frame(1189, 1, state)
		check(ui.personal.text == state.season.msg and ui.reload_board.is_visible_in_tree(), "retry")
		state.season = null
		app._dispatch_frame(1189, 1, state)
		check(ui.personal.text.contains("暂未开放"), "disabled")
		for child in ui.get_children():
			if child is Button and child.text == "返回秘境":
				child.pressed.emit()
		await process_frame
		check(realm.panel.visible and realm.state == run_state and app.secret_state == run_state, "returns to active realm")
	print("realmseason_verify: ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
