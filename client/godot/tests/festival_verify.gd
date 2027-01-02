extends SceneTree

var failed := false

func check(ok: bool, message: String) -> void:
	print("PASS " if ok else "FAIL ", message)
	if not ok: failed = true

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1280, 844)
	var app := root.get_node("GameApp")
	var daily = load("res://scripts/ui/daily_ui.gd").new()
	root.add_child(daily)
	var s := {"date":"2027-01-02", "points":0, "tasks":[], "chests":[], "signin":[1,2,3,4,5,6,7], "signed":true, "day":1}
	app._dispatch_frame(1110, 1, s)
	daily.panel.get_node("Activities").pressed.emit()
	check(not daily.panel.has_node("Festival"), "legacy server")
	s.festival = {"name":"新春灯会", "start":"2026-12-25", "end":"2027-02-22", "open":true, "balance":5, "day":3, "days":10, "claimed":false, "gold":[500,800,1000,1300,1600,2000,3000], "lanterns":[3,3,4,4,5,5,8], "boostSeconds":3601, "expPct":50, "offlineDays":3, "cooldownDays":30, "offers":[
		{"id":1,"name":"祝福宝石","count":1,"cost":3,"left":4,"bought":2},
		{"id":2,"name":"灵魂宝石","count":2,"cost":6,"left":3,"bought":0},
		{"id":3,"name":"玛雅之石","count":1,"cost":10,"left":0,"bought":2}]}
	app._dispatch_frame(1110, 2, s)
	await process_frame
	var entry = daily.panel.get_node("Festival")
	for b in daily.panel.get_children():
		if b is Button and b != entry and b.visible:
			check(not entry.get_rect().intersects(b.get_rect()), "shortcut clears " + b.name)
	entry.pressed.emit()
	var p = daily.get_node("FestivalUI").panel
	check(not p.get_node("Login").disabled and not p.get_node("Offer1").disabled, "available")
	check(p.get_node("Offer2").disabled and p.get_node("Offer3").disabled, "short funds / sold out")
	check("50%" in p.get_node("Boost").text, "boost active")
	for size in [Vector2i(1280,844),Vector2i(844,390)]:
		root.size = size
		await process_frame
		await process_frame
		check(Rect2(Vector2.ZERO, size).encloses(p.get_global_rect()), "panel fits " + str(size))
		for b in p.get_children():
			if b is Button:
				check(p.get_global_rect().encloses(b.get_global_rect()) and b.get_global_rect().size.y >= 44, b.name)
		if size.x == 1280 and DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			check(image.get_size() == size and image.save_png("user://festival.png") == OK, ProjectSettings.globalize_path("user://festival.png"))
	var requests: Array = []
	app.inventory_command_requested.connect(func(cmd, payload): requests.append([cmd, payload]))
	p.get_node("Offer1").pressed.emit()
	p.get_node("Login").pressed.emit()
	check(requests == [[1111, {"date":s.date,"kind":"festival","id":1,"bought":2}], [1111, {"date":s.date,"kind":"login","id":3}]], "server date, slot and replay count")
	check(not app.daily_state.festival.claimed and app.daily_state.festival.balance == 5, "no optimistic grant")
	s.festival.claimed = true
	s.festival.open = false
	s.festival.boostSeconds = 0
	app._dispatch_frame(1110, 3, s)
	check(p.get_node("Login").disabled and p.get_node("Offer1").disabled and "未激活" in p.get_node("Boost").text, "claim refresh / closed / expired")
	p.get_node("Close").pressed.emit()
	await process_frame
	check(daily.panel.visible, "back to hall")
	quit(1 if failed else 0)
