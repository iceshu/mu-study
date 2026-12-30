extends SceneTree

var failures := 0

func check(ok: bool, label: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + label)
	if not ok:
		failures += 1

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app = root.get_node("GameApp")
	app.offline = true
	app.my_account_id = 2
	app.my_entity_id = 22
	app.my_name = "星河"
	app.map_id = "lorencia"
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await process_frame
	var roster = world._hud.get_node("PartyRoster")
	var members := [{"accountId":1,"name":"夜风","class":1,"level":58,"hp":930,"maxHp":980,"mapId":"lorencia"},
		{"accountId":2,"name":"星河","class":2,"level":54,"hp":675,"maxHp":720,"mapId":"lorencia"}]
	app._dispatch_frame(1061, 0, {"leaderId":1,"members":members})
	await process_frame
	var btn = roster.find_child("FollowLeaderButton", true, false)
	check(btn != null and btn.text == "跟随队长", "member toggle")
	btn.pressed.emit()
	check(not app.following, "no optimistic toggle without server")
	var tile: Vector2i = world._me.tile
	var anchor := {"x":tile.x,"y":tile.y}
	var move := {"entityId":22,"tile":anchor,"position":anchor,"path":[{"x":tile.x+1,"y":tile.y}],"speed":4.0}
	app._dispatch_frame(1226, 0, {"enabled":true,"move":move})
	check(app.following and not world._me.walk_recovering and app.my_pos.x == tile.x+1, "server route applied and interruptible")
	var dir := OS.get_environment("FOLLOW_SHOTS")
	for dims in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = dims
		for i in 5: await process_frame
		await RenderingServer.frame_post_draw
		btn = roster.find_child("FollowLeaderButton", true, false)
		check(btn.is_visible_in_tree() and btn.text == "停止跟随" and btn.size.y >= 44 and roster.get_global_rect().encloses(btn.get_global_rect()) and root.get_visible_rect().encloses(roster.get_global_rect()), "active toggle fits %s" % dims)
		if not dir.is_empty():
			check(root.get_texture().get_image().save_png(dir + "/follow-%dx%d.png" % [dims.x,dims.y]) == OK, "saved screenshot")
	move.erase("path")
	app._dispatch_frame(1226, 0, {"enabled":false,"move":move})
	check(not app.following and app.my_pos == tile, "stop reconciles position")
	app._dispatch_frame(1061, 0, {"leaderId":2,"members":members})
	check(roster.find_child("FollowLeaderButton",true,false) == null, "no self-follow for leader")
	app._dispatch_frame(1061, 0, {"members":[]})
	check(not roster.visible, "leave hides roster")
	print("follow_verify failures=", failures)
	quit(1 if failures else 0)
