extends SceneTree

var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ", message)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var app := root.get_node("GameApp")
	app.offline = true
	app.my_account_id = 7
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var ui = load("res://scripts/ui/guild_ui.gd").new()
	root.add_child(ui)
	await process_frame
	var data := {"guildId":9,"name":"苍穹","level":3,"leaderId":7,"members":[
		{"accountId":7,"name":"长风","role":"leader"},
		{"accountId":8,"name":"云舟","role":"officer"},
		{"accountId":9,"name":"微澜","role":"member"}],
		"pin":{"limit":100,"hours":48,"id":42,"author":"云舟","remaining":83100,"readers":[8,9],
		"text":"今晚 20:30 在勇者大陆喷泉集合，一起远征深渊魔龙。请提前备好药水，抵达后在战盟频道报到。"}}
	var pin = ui.pin
	var requests := []
	pin.request.connect(func(a,id,text,target): requests.append([a,id,text,target]))
	app._social_handler.handle_guild_sync(1095, 0, JSON.parse_string(JSON.stringify(data)))
	ui.tabs.get_node("pin").pressed.emit()
	var path := OS.get_environment("GUILD_SHOTS")
	for res in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = res
		for i in 8:
			await process_frame
		check(ui.panel.get_global_rect().encloses(ui.tabs.get_global_rect()), "tabs fit")
		check(ui.body.get_global_rect().encloses(pin.get_global_rect()), "pin fits")
		check(pin.visible and pin.editor.visible and not pin.read.disabled and pin.receipts.text.contains("2 / 3"), "leader, receipts")
		if not path.is_empty():
			await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			check(image.get_size() == res and image.save_png(path.path_join("pin_%dx%d.png" % [res.x,res.y])) == OK, "screenshot")
	pin.read.pressed.emit()
	pin.draft.text = "集合"
	pin.publish.pressed.emit()
	check(requests == [["read",42,"",0],["publish",0,"集合",0]], "requests")
	app.my_account_id = 8
	ui._on_guild_sync(data)
	check(pin.editor.visible and pin.read.disabled, "officer")
	app.my_account_id = 9
	ui._on_guild_sync(data)
	check(not pin.editor.visible and pin.read.disabled, "member")
	data.pin.remaining = 0
	ui._on_guild_sync(data)
	check(not pin.read.visible and pin.notice.text == "公告已过期", "expiry")
	ui._on_guild_sync({"guildId":0})
	check(pin.draft.text.is_empty() and not pin.editor.visible, "leave")
	print("pin_verify: ", "PASS" if failures == 0 else "FAIL")
	quit(int(failures > 0))
