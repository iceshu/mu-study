extends SceneTree

const OUT := "/home/hatch/workspace/mu-game-work/craft2-g130/after/"
var failures := 0

func check(ok: bool, text: String) -> void:
	print(("PASS: " if ok else "FAIL: ")+text)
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
	daily.panel.get_node("Craft").pressed.emit()
	var ui = daily.get_node("CraftUI")
	var data := {"level":3,"progress":2,"goal":4,"msg":"","quality":"","recipes":[]}
	var names := ["铜戒指","治疗药水","鲜鱼药膳","生命宝石","银戒指"]
	for i in 5:
		data.recipes.append({"id":i+1,"item":[35,101,0,204,36][i],"name":names[i],"level":[1,1,2,3,4][i],"success":92,"crit":14,"desc":"随机卓越属性 ×1 · 暴击 ×2","costs":[{"name":"赤铜矿","have":8,"need":5},{"name":"药草","have":9,"need":2}]})
	var top := [{"rank":1,"name":"霜月","count":328},{"rank":2,"name":"星河","count":275},{"rank":3,"name":"风之旅人","count":182}]
	for dims in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = dims
		for mode in ["forge","season","empty"]:
			data.season = {"month":"2027-01","gold":[100000,60000,30000],"top":[] if mode=="empty" else top,"me":{"rank":0} if mode=="empty" else top[1]}
			app._dispatch_frame(1176,1,JSON.parse_string(JSON.stringify(data)))
			if mode=="season": ui.season_tab.pressed.emit()
			await process_frame
			await RenderingServer.frame_post_draw
			var rect: Rect2 = ui.panel.get_global_rect()
			check(ui.panel.is_visible_in_tree() and rect.size.x>=780 and Rect2(Vector2.ZERO,Vector2(dims)).encloses(rect),"fits viewport")
			for child in ui.panel.get_children():
				if child.visible and not rect.encloses(child.get_global_rect()): check(false,child.name+" overflow")
			check(ui.make.visible==(mode=="forge") and ui.personal.visible==(mode!="forge"),"tab visibility")
			check(ui.personal.text.contains("上榜" if mode=="empty" else "275") and ui.month.text.contains("2027-01"),"my rank and month")
			check(ui.places[0].text.contains("虚位" if mode=="empty" else "霜月") and ui.totals[0].text.contains("—" if mode=="empty" else "328") and ui.prizes[2].text.contains("30000"),"rank and rewards")
			var img := root.get_texture().get_image()
			check(img.get_size()==dims and img.save_png(OUT+"%s_%dx%d.png" % [mode,dims.x,dims.y])==OK,"capture")
		data.season = {"msg":"赛季榜查询失败，请刷新"}
		app._dispatch_frame(1176,1,data)
		check(ui.personal.text.contains("失败"),"error refresh")
		data.season = null
		app._dispatch_frame(1176,1,data)
		check(not ui.season_tab.visible and ui.make.visible and not ui.make.disabled,"disabled fallback")
	print("craftseason_verify: %s (%d failures)" % ["PASS" if failures==0 else "FAIL",failures])
	quit(0 if failures==0 else 1)
