extends SceneTree

var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	print("PASS " if ok else "FAIL ", message)
	if not ok:
		failures += 1

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app = root.get_node("GameApp")
	app.offline = true
	app.level = 18
	app.my_entity_id = 1
	app.map_id = "lorencia"
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await process_frame
	app.my_pos = Vector2i(57, 54)
	var now := int(Time.get_unix_time_from_system() * 1000)
	app._dispatch_frame(1142, 0, {"serverMs":now, "rows":[
		{"name":"双倍经验", "schedule":"每日  12:00-13:00  19:00-21:00", "endMs":now+2500000, "nextMs":now+59100000},
		{"name":"黄金哥布林追猎", "schedule":"每日  12:10-12:25  19:30-19:45  20:30-20:45", "endMs":0, "nextMs":now+3300000, "location":"勇者大陆 (50,68)"}]})
	app._dispatch_frame(1055, 0, {"events":[
		{"id":"bloodcastle","name":"血色城堡","minLevel":15,"state":"open","opensAt":now-60000,"startsAt":now+120000,"endsAt":now+720000,"npcId":6,"map":"lorencia","x":57,"y":54,"range":3,"preview":"通关 3000 金币 · 3000 经验 · 祝福宝石｜破晶加灵魂、玛雅"},
		{"id":"devilsquare","name":"恶魔广场","minLevel":20,"state":"closed","opensAt":now+360000,"startsAt":now+540000,"endsAt":now+1020000,"npcId":7,"map":"lorencia","x":43,"y":56,"range":3,"preview":"每分 30 金币 · 60 经验｜前三名另获宝石"}]})
	world._hud.open_events()
	var ui = world._hud.get_node("EventUI")
	var first: Label = ui.rows.get_child(0)
	var second: Label = ui.rows.get_child(1)
	var timer := first.get_node("Countdown") as Label
	var enter := first.get_node("Enter") as Button
	check(ui._beijing(0) == "08:00:00" and first.text.contains("开始 ") and first.text.contains("祝福宝石"), "Beijing time and reward preview")
	check(not enter.disabled and timer.text.contains("距关门") and second.text.contains("还差 2 级"), "entry readiness and level gap")
	check(ui.world_heading.text.contains("1 项") and second.get_node("Countdown").text.contains("距开门"), "world summary and closed countdown")
	check(first.text.contains("关门并开始 ") and first.text.contains("\n额外奖励    破晶") and second.text.contains("额外奖励    前三名"), "entry cutoff and bonus conditions")
	check(second.text.contains("相距 14 格，靠近至 3 格内"), "distance and level hints coexist")
	check(ui._window({"opensAt":57600000}, 57599000).contains("明日00:00:00"), "Beijing midnight rollover")
	check(ui._rewards({"preview":" "}).contains("暂无预览"), "empty preview fallback")
	var before := timer.text
	await create_timer(1.2).timeout
	ui.refresh()
	check(before != timer.text, "countdown ticks")
	for dims in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = dims
		for i in 5: await process_frame
		check(Rect2(Vector2.ZERO, Vector2(dims)).encloses(ui.panel.get_global_rect()) and ui.panel.get_global_rect().encloses(second.get_global_rect()), "both entrances visible " + str(dims))
		check(not timer.get_global_rect().intersects(enter.get_global_rect()), "timer clears action")
		var out := OS.get_environment("EVENT_SHOTS")
		if not out.is_empty():
			await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			check(image.get_size() == dims and image.save_png(out.path_join("calendar_%dx%d.png" % [dims.x,dims.y])) == OK, "capture")
	app.map_id = "devias"
	ui.refresh()
	check(enter.disabled and first.text.contains("请先前往该地图") and not first.text.contains("相距"), "no distance across maps")
	app.map_id = "lorencia"
	app.my_pos = Vector2i(60,57)
	ui.refresh()
	check(not enter.disabled and first.text.contains("已到达"), "diagonal range boundary")
	app.my_pos = Vector2i.ZERO
	ui.refresh()
	check(enter.disabled and enter.text == "靠近使者", "distance gate")
	app.my_pos = Vector2i(57,54)
	app.event_schedule[0].startsAt = now - 1
	ui.refresh()
	check(enter.disabled and timer.text == "等待更新", "expired entrance locked until new schedule")
	app.event_schedule[0].state = "running"
	ui.refresh()
	check(enter.disabled and timer.text.contains("距结束"), "running countdown")
	world.queue_free()
	await process_frame
	print("event_calendar_verify: ", "PASS" if not failures else "FAIL")
	quit(1 if failures else 0)
