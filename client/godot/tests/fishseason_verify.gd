extends SceneTree

const OUT := "/home/hatch/workspace/mu-game-work/fishing2-g271/after/"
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
	daily.panel.get_node("Fishing").pressed.emit()
	var ui = daily.get_node("FishingUI")
	var data := {"msg":"","near":true,"spot":"勇者大陆·喷泉  (52, 55)","left":13,"level":5,"rod":2,"progress":2,"goal":4,"cost":3000,"elapsed":0,"open":0,"end":0,"bonus":10,"seconds":600,"food":0,"best":[780,2248,5010,12170],"stock":[4,2,0,1],"species":[{"Name":"银鳞鲫","Price":150},{"Name":"蓝尾鳟","Price":320},{"Name":"赤金鲤","Price":600},{"Name":"星辉鲟","Price":1200}],"board":[{"rank":1,"name":"霜月","best":13270}]}
	var top := [{"rank":1,"name":"霜月","grams":13270},{"rank":2,"name":"星河","grams":12170},{"rank":3,"name":"风之旅人","grams":9370}]
	for dims in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = dims
		for active in [true,false]:
			data.contest = {"active":false,"minutes":15,"remaining":542,"gold":[12000,8000,5000],"me":{"rank":0},"top":[]}
			data.season = {"month":"2027-01","gold":[100000,60000,30000],"me":top[1] if active else {"rank":0},"top":top if active else []}
			app._dispatch_frame(1172,1,data.duplicate(true))
			if not ui.showing_season:
				ui.switch_tab.pressed.emit()
				ui.season_tab.pressed.emit()
			await process_frame
			await RenderingServer.frame_post_draw
			var rect: Rect2 = ui.panel.get_global_rect()
			check(ui.panel.is_visible_in_tree() and rect.size.x >= 780 and Rect2(Vector2.ZERO,Vector2(dims)).encloses(rect),"fits viewport")
			check(ui.personal.visible and not ui.food.visible and not ui.cast.disabled,"season alongside fishing")
			check(ui.rules.text.contains("本月") and ui.rules.text.contains("最重单尾"),"season scoring after contest switch")
			check(ui.personal.text.contains("12170" if active else "上榜") and ui.countdown.text.contains("2027-01"),"month and personal score")
			check(ui.contest_rows[0].text.contains("霜月" if active else "虚位") and ui.prizes[2].text.contains("30000"),"rank and mail tiers")
			var img := root.get_texture().get_image()
			check(img.get_size()==dims and img.save_png(OUT+"%s_%dx%d.png" % ["season" if active else "empty",dims.x,dims.y])==OK,"capture")
		data.season = null
		app._dispatch_frame(1172,1,data)
		check(not ui.season_tab.visible and ui.switch_tab.visible and ui.food.visible,"disabled fallback")
	print("fishseason_verify: %s (%d failures)" % ["PASS" if failures==0 else "FAIL",failures])
	quit(0 if failures==0 else 1)
