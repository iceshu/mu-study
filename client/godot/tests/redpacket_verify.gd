extends SceneTree
const OUT := "/home/hatch/workspace/mu-game-work/redpacket-g36/after/"
var failures := 0
var sent := []

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	print("PASS: " if ok else "FAIL: ", label)
	if not ok: failures += 1

func capture(control: Control, tag: String) -> void:
	for i in 3: await process_frame
	await RenderingServer.frame_post_draw
	check(control.is_visible_in_tree() and Rect2(Vector2.ZERO,Vector2(root.size)).encloses(control.get_global_rect()), tag + " bounds")
	check(root.get_texture().get_image().save_png(OUT + "%dx%d_%s.png" % [root.size.x,root.size.y,tag]) == OK, tag + " screenshot")

func run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app = root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_name = "星夜"
	app.map_id = "lorencia"
	app.inventory_command_requested.connect(func(cmd, payload): sent.append([cmd, payload]))
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	for i in 6: await process_frame
	world._hud._ensure_hud_phase2()
	var chat = world._hud.get_node("ChatBox")
	var ui = chat.packets
	chat._banner.set_process(false)
	app._dispatch_frame(1014,0,{"channel":"guild","packetId":10,"fromName":"月影","text":"战盟红包"})
	check(chat._banner.current == "", "guild stays private")
	app._dispatch_frame(1014,0,{"channel":"world","packetId":11,"fromName":"月影","text":"月影 发出拼手气红包 · 1000 金币 / 3 份"})
	check(chat._banner.current == "announcement", "world banner")
	for size in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = size
		chat.set_expanded(true)
		chat.set_channel("world")
		await capture(chat._panel,"chat")
		chat._gift.pressed.emit()
		app._dispatch_frame(1162,1,{"action":"rules","rules":{"MinLevel":10,"MaxCount":50,"DailySend":10,"DailyClaim":30,"Minutes":60}})
		ui.scope.pressed.emit()
		await capture(ui.frame,"send")
		ui.action.pressed.emit()
		check(sent.back() == [1161,{"action":"send","channel":"guild","total":1000,"count":5}], "guild send")
		ui.hide()
		var cards: Array = chat._list.get_children().filter(func(item): return item is Button)
		check(cards.size() == 1, "world packet card")
		cards[0].pressed.emit()
		check(sent.back() == [1161,{"action":"info","id":11}], "card opens details")
		var packet := {"id":11,"sender":"月影","total":1000,"count":3,"closed":false,"king":0,"claims":[{"name":"天际","gold":265,"mine":false},{"name":"白鹿","gold":234,"mine":false}]}
		app._dispatch_frame(1162,2,{"action":"info","id":11,"packet":packet})
		await capture(ui.frame,"claim")
		ui.action.pressed.emit()
		check(sent.back() == [1161,{"action":"claim","id":11}], "claim only sends id")
		packet.claims.append({"name":"星夜","gold":501,"mine":true})
		packet.king = 3
		packet.closed = true
		app._dispatch_frame(1162,3,{"action":"claim","id":11,"packet":packet})
		check(ui.notice.text.contains("501") and ui.action.text == "刷新记录", "claimed once")
		await capture(ui.frame,"king")
		ui.hide()
	world.queue_free()
	await process_frame
	print("redpacket failures: ", failures)
	quit(1 if failures else 0)
