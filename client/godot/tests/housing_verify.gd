extends SceneTree

var failures := 0

func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok: failures += 1

func _initialize() -> void:
	call_deferred("run")

func capture(ui: Control, tag: String) -> void:
	for dims in [Vector2i(1280, 720), Vector2i(844, 390)]:
		root.size = dims
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		var box: Rect2 = ui.panel.get_global_rect()
		check(ui.is_visible_in_tree() and Rect2(Vector2.ZERO, Vector2(dims)).encloses(box), "%s fits %s" % [tag, dims])
		for item in ui.panel.get_children():
			if item.visible:
				check(box.encloses(item.get_global_rect()) and item.get_global_rect().size.y >= 44, item.text)
		var out := OS.get_environment("HOUSING_OUT")
		if not out.is_empty():
			var path := out.path_join("%s-%dx%d.png" % [tag, dims.x, dims.y])
			var image := root.get_texture().get_image()
			check(image.get_size() == dims and image.save_png(path) == OK, path)

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app = root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_name = "破晓剑士"
	app.map_id = "lorencia"
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await process_frame
	await process_frame
	world._hud._ensure_hud_phase2()
	var daily = world._hud.open_daily()
	daily.panel.get_node("Farm").pressed.emit()
	var farm = daily.get_node("FarmUI")
	farm.panel.get_node("Housing").pressed.emit()
	var ui = farm.get_node("HousingUI")
	var data := {"gold":25480,"peer":"","friends":["月影游侠"],"house":{"tier":0,"owned":0,"placed":0},"tiers":[{"name":"林间木屋","price":3000,"slots":2,"bonus":2},{"name":"月影别院","price":9000,"slots":4,"bonus":4},{"name":"星辉庄园","price":20000,"slots":6,"bonus":6}],"furniture":[],"seconds":900,"left":0,"bonus":0}
	for title in ["橡木床","琥珀灯","天鹅绒椅","白银镜","星象仪","皇家壁炉"]:
		data.furniture.append({"name":title,"price":1200})
	app._on_frame(1237,0,data.duplicate(true))
	check(not ui.buy.disabled and ui.rest.disabled and ui.items[0].disabled,"purchase first")
	check(ui.rest.text.contains("入住"), "explain rest prerequisite")
	data.gold = 500
	app._on_frame(1237,0,data.duplicate(true))
	check(ui.buy.disabled and ui.buy.text.contains("2500"), "purchase shortfall")
	data.gold = 25480
	data.house = {"tier":2,"owned":15,"placed":7}
	app._on_frame(1237,0,data.duplicate(true))
	check(ui.items[0].text == "收起" and ui.items[3].text == "摆放" and not ui.rest.disabled,"placed and stored")
	await capture(ui,"housing")
	data.house.placed = 15
	data.left = 850
	data.bonus = 8
	app._on_frame(1237,0,data.duplicate(true))
	check(ui.items[4].disabled and ui.rest.disabled,"capacity and rest")
	check(ui.items[4].text.contains("收起"), "explain capacity limit")
	data.house.placed = 7
	app._on_frame(1237,0,data.duplicate(true))
	check(ui.rest.text.contains("+8%") and ui._count() == 3, "current bonus stays locked after removal")
	await capture(ui,"rest")
	data.peer = "月影游侠"
	data.house = {"tier":3,"owned":63,"placed":63}
	app._on_frame(1237,0,data)
	check(not ui.buy.visible and not ui.items[1].visible and not ui.rest.visible,"read-only visit")
	await capture(ui,"visit")
	data.greetings = ["愿你四季丰收", "新居真漂亮", "下次一起冒险吧"]
	data.signed = false
	data.house.level = 2
	data.house.placed = 23
	data.house.book = [{"name":"晨曦","day":"2026-12-28","text":data.greetings[1]}, {"name":"霜月骑士","day":"2026-12-26","text":data.greetings[0]}]
	app._on_frame(1237,0,data.duplicate(true))
	ui.journal.pressed.emit()
	check(ui.reading and ui.wishes[1].visible and not ui.wishes[1].disabled, "friend can sign")
	await capture(ui,"guestbook")
	data.signed = true
	app._on_frame(1237,0,data.duplicate(true))
	check(ui.wishes[0].disabled, "daily sign cap")
	data.peer = ""
	data.house.level = 3
	data.house.placed = 63
	app._on_frame(1237,0,data.duplicate(true))
	check(not ui.wishes[0].visible and not ui.items[0].visible, "owner journal")
	await capture(ui,"rooms")
	data.merge({"drank":false,"herbs":28,"pollen":2,"setBonus":4})
	data.house.merge({"tea":2,"tips":1,"lastGuest":"月影游侠"})
	app._on_frame(1237,0,data.duplicate(true))
	ui.tea.pressed.emit()
	check(ui.tea_open and ui.serve.disabled and not ui.collect.disabled and not ui.reading,"owner collects outstanding pollen")
	await capture(ui,"tea-host")
	data.peer = "月影游侠"
	data.house.placed = 23
	data.setBonus = 2
	app._on_frame(1237,0,data.duplicate(true))
	check(not ui.collect.visible and not ui.serve.disabled,"visitor may drink only")
	await capture(ui,"tea-guest")
	data.drank = true
	app._on_frame(1237,0,data.duplicate(true))
	check(ui.serve.disabled,"daily tea limit")
	ui.queue_free()
	await process_frame
	check(farm.panel.visible,"back to farm")
	world.queue_free()
	await process_frame
	print("housing_verify: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(1 if failures else 0)
