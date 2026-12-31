extends SceneTree

const OUT := "/home/hatch/workspace/mu-game-work/farm2-g131/after/"
var failures := 0

func check(ok: bool, text: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + text)
	if not ok: failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app := root.get_node("GameApp")
	app.offline = true
	app.map_id = "lorencia"
	app.my_entity_id = 1
	app.my_name = "星河"
	var hud = load("res://scripts/ui/mu_hud.gd").new()
	root.add_child(hud)
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await process_frame
	hud._ensure_hud_phase2()
	var daily = hud.open_daily()
	daily.panel.get_node("Farm").pressed.emit()
	var ui = daily.get_node("FarmUI")
	var plots := []
	for i in 8:
		plots.append({"seed":i % 4,"ready":850+i*40,"watered":false,"helper":"","thief":""})
	var data := {"plots":plots,"now":1000,"level":3,"xp":2,"goal":6,"peer":"","friends":["星辰"],
		"gold":25480,"herbs":17,"seeds":[5,3,2],"expand":2000,"food":8,"potion":2,"drop":20,"bonus":10,"seconds":600,"until":0,"notice":"","left":3,
		"friendship":12,"exchangeCost":6,"exchangeHerbs":5,
		"crops":[{"name":"月露草","price":30,"grow":180,"yield":3},{"name":"星辉花","price":65,"grow":600,"yield":8},{"name":"赤焰果","price":120,"grow":1800,"yield":18}]}
	var top := [{"rank":1,"name":"霜月","count":328},{"rank":2,"name":"星河","count":275},{"rank":3,"name":"风之旅人","count":182}]
	for dims in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = dims
		for mode in ["farm","season","empty"]:
			data.season = {"month":"2027-01","gold":[100000,60000,30000],"top":[] if mode=="empty" else top,"me":{"rank":0} if mode=="empty" else top[1]}
			app._dispatch_frame(1158,1,JSON.parse_string(JSON.stringify(data)))
			if mode=="season": ui.season_tab.pressed.emit()
			await process_frame
			await RenderingServer.frame_post_draw
			var rect: Rect2 = ui.panel.get_global_rect()
			check(ui.panel.is_visible_in_tree() and rect.size.x>=780 and Rect2(Vector2.ZERO,Vector2(dims)).encloses(rect),"fits viewport")
			for child in ui.panel.get_children():
				if child.visible and (not rect.encloses(child.get_global_rect()) or child.get_global_rect().size.y<44): check(false,child.name+" bounds")
			check(ui.tiles[0].visible==(mode=="farm") and ui.refresh_board.visible==(mode!="farm"),"tab visibility")
			check(ui.state.season.me.rank==(0 if mode=="empty" else 2) and ui.state.season.gold[2]==30000,"rank and rewards")
			var img := root.get_texture().get_image()
			check(img.get_size()==dims and img.save_png(OUT+"%s_%dx%d.png" % [mode,dims.x,dims.y])==OK,"capture")
		data.season = {"msg":"赛季榜查询失败，请刷新"}
		app._dispatch_frame(1158,1,data)
		await RenderingServer.frame_post_draw
		check(ui.refresh_board.visible and not ui.refresh_board.disabled,"error refresh")
		data.season = null
		app._dispatch_frame(1158,1,data)
		check(not ui.season_tab.visible and ui.tiles[0].visible,"disabled fallback")
	print("farmseason_verify: %s (%d failures)" % ["PASS" if failures==0 else "FAIL",failures])
	quit(0 if failures==0 else 1)
