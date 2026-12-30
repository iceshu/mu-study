extends SceneTree

const OUT := "/home/hatch/workspace/mu-game-work/social2-g117/after"
var failures := 0

func check(ok: bool, label: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + label)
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
	app.my_name = "Preview"
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await process_frame
	await process_frame
	world._hud._ensure_hud_phase2()
	var daily = world._hud.open_daily()
	daily.panel.get_node("Farm").pressed.emit()
	var ui = daily.get_node("FarmUI")
	var plots := []
	for i in 10:
		plots.append({"seed":[1,2,0,3,2,3,1,0,1,2][i], "ready":[950,1400,0,1900,1100,900,1090,0,990,1250][i], "watered":i == 1, "helper":"星月" if i == 4 else "", "thief":""})
	var data := {"plots":plots,"now":1000,"level":3,"xp":2,"goal":6,"peer":"星辰","friends":["星辰"],
		"gold":25480,"herbs":17,"seeds":[5,3,2],"expand":2000,"food":8,"potion":2,"drop":20,"bonus":10,"seconds":600,"until":0,"notice":"","left":3,
		"friendship":12,"helpLeft":5,"helpLimit":8,"helpPoints":2,"helpWater":15,"exchangeCost":6,"exchangeHerbs":5,
		"crops":[{"name":"月露草","price":30,"grow":180,"yield":3},{"name":"星辉花","price":65,"grow":600,"yield":8},{"name":"赤焰果","price":120,"grow":1800,"yield":18}]}
	for peer in ["星辰", ""]:
		data.peer = peer
		app._dispatch_frame(1158, 1, data)
		if peer != "":
			check(ui.actions.slice(0, 5) == ["steal","help","","help",""] and not ui.buy.visible, "friend actions")
		else:
			check(ui.actions[3] == "water" and ui.buy.visible, "owner actions")
		check(ui.exchange.visible and not ui.exchange.disabled, "exchange available")
		for dims in [Vector2i(1280,720), Vector2i(844,390)]:
			root.size = dims
			await process_frame
			await process_frame
			await RenderingServer.frame_post_draw
			var bounds := Rect2(Vector2.ZERO, Vector2(dims))
			check(bounds.encloses(ui.panel.get_global_rect()), "panel fits " + str(dims))
			for b in ui.panel.get_children():
				if b.visible:
					check(ui.panel.get_global_rect().encloses(b.get_global_rect()) and b.get_global_rect().size.y >= 44, "touch target " + b.text)
			var img := root.get_texture().get_image()
			var path := OUT + "/%s_%dx%d.png" % ["home" if peer == "" else "farmhelp", dims.x, dims.y]
			check(img.get_size() == dims and img.save_png(path) == OK, path)
	data.peer = "星辰"
	data.helpLeft = 0
	data.friendship = 4
	app._dispatch_frame(1158, 2, data)
	check(ui.tiles[1].disabled and ui.exchange.disabled and not ui.tiles[0].disabled, "independent daily cap and balance")
	print("farmhelp_verify: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)
