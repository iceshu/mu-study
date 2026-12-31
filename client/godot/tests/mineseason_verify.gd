extends SceneTree

const OUT := "/home/hatch/workspace/mu-game-work/mining2-g129/after/"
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
	daily.panel.get_node("Mining").pressed.emit()
	var ui = daily.get_node("MiningUI")
	app.my_pos = Vector2i(46,57)
	var data := {"map":"lorencia","msg":"","level":2,"pick":1,"cost":2500,"left":13,"cap":20,"progress":3,"goal":4,"chance":6,"stock":[12,3,0,1],
		"recipes":[{"name":"赤铜矿","need":6,"reward":"祝福宝石"},{"name":"秘银矿","need":8,"reward":"灵魂宝石"},{"name":"星金矿","need":10,"reward":"玛雅之石"},{"name":"幻彩晶核","need":1,"reward":"灵魂宝石"}],
		"nodes":[{"id":1,"x":46,"y":57,"tier":1,"wait":0},{"id":2,"x":56,"y":60,"tier":1,"wait":39},{"id":3,"x":52,"y":65,"tier":2,"wait":0}]}
	var top := [{"rank":1,"name":"霜月","ore":13270},{"rank":2,"name":"星河","ore":12170},{"rank":3,"name":"风之旅人","ore":9370}]
	for dims in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = dims
		for active in [true,false]:
			data.season = {"month":"2027-01","gold":[100000,60000,30000],"me":top[1] if active else {"rank":0},"top":top if active else []}
			app._dispatch_frame(1174,1,data.duplicate(true))
			if not ui.season_open:
				ui.season_tab.pressed.emit()
			await process_frame
			await RenderingServer.frame_post_draw
			var rect: Rect2 = ui.panel.get_global_rect()
			check(ui.panel.is_visible_in_tree() and rect.size.x >= 780 and Rect2(Vector2.ZERO,Vector2(dims)).encloses(rect),"fits viewport")
			check(ui.personal.visible and not ui.refine[0].visible and not ui.mines[0].disabled,"season alongside mining")
			check(ui.personal.text.contains("12170" if active else "上榜") and ui.month.text.contains("2027-01"),"month and personal score")
			check(ui.places[0].text.contains("霜月" if active else "虚位") and ui.prizes[2].text.contains("30000"),"rank and mail tiers")
			var img := root.get_texture().get_image()
			check(img.get_size()==dims and img.save_png(OUT+"%s_%dx%d.png" % ["season" if active else "empty",dims.x,dims.y])==OK,"capture")
		data.season = null
		app._dispatch_frame(1174,1,data)
		check(not ui.season_tab.visible and ui.refine[0].visible and not ui.season_open,"disabled fallback")
	print("mineseason_verify: %s (%d failures)" % ["PASS" if failures==0 else "FAIL",failures])
	quit(0 if failures==0 else 1)
