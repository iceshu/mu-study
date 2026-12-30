extends SceneTree

var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ",label)
	if not ok:
		failures += 1

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app = root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_name = "Preview"
	var data := {"keys":0,"best":2,"tier":0,"seconds":120,"count":6,"gold":1500,"exp":500,"tiers":[
		{"name":"坚壁","hp":50,"attack":0,"loot":20,"gems":1},
		{"name":"狂怒","hp":100,"attack":50,"loot":80,"gems":2},
		{"name":"灾厄","hp":250,"attack":100,"loot":200,"gems":3}]}
	for mode in ["panel","hud"]:
		app.map_id = "lorencia" if mode == "panel" else "devilsquare"
		app.my_pos = Vector2i(50,55) if mode == "panel" else Vector2i(20,7)
		var world = load("res://scenes/map.tscn").instantiate()
		root.add_child(world)
		await process_frame
		var hud = world._hud
		hud._ensure_hud_phase2()
		var ui
		if mode == "panel":
			var tower = hud.open_tower()
			tower.panel.get_node("SecretEntry").pressed.emit()
			ui = hud.get_node("SecretUI")
			app._on_frame(1189,0,data)
			check(ui.primary.disabled,"no keys")
			data.keys = 4
			ui.cards[1].pressed.emit()
		else:
			ui = hud.get_node("SecretBanner")
			data.tier = 2
			data.left = 3
			data.seconds = 83
			for i in 3:
				world._on_aoi_spawn([{"id":92000+i,"name":"蜘蛛","tplId":1,"x":19+i,"y":10,"kind":"monster","hp":60,"maxHp":60}])
		app._on_frame(1189,0,data)
		for dims in [Vector2i(1280,720),Vector2i(844,390)]:
			root.size = dims
			await process_frame
			await process_frame
			await RenderingServer.frame_post_draw
			check(ui.visible and Rect2(Vector2.ZERO,Vector2(dims)).encloses(ui.panel.get_global_rect()),"fits %s" % dims)
			check(not ui.primary.disabled and ui.primary.size.y >= 44,"touch target")
			var out := OS.get_environment("REALM_OUT")
			if out:
				var path := out.path_join("%s-%dx%d.png" % [mode,dims.x,dims.y])
				check(root.get_texture().get_image().save_png(path)==OK,path)
		if mode == "panel":
			check(ui.selected == 2,"tier selection")
		else:
			check(hud._map_title.text == "秘境" and ui.state.seconds == 83,"active timer and map")
			app._on_frame(1189,0,{})
			check(not ui.visible,"hide on exit")
		world.queue_free()
		await process_frame
	print("realm_verify: ","PASS" if failures == 0 else "FAIL")
	quit(1 if failures else 0)
