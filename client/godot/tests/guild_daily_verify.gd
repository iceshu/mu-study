extends SceneTree

var failed := false

func check(ok: bool, text: String) -> void:
	print("PASS " if ok else "FAIL ", text)
	failed = failed or not ok

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var app := root.get_node("GameApp")
	app.offline = true
	app.my_account_id = 7
	app.inventory.gold = 32000
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var ui = load("res://scripts/ui/guild_ui.gd").new()
	root.add_child(ui)
	await process_frame
	var social = app._social_handler
	social.handle_guild_sync(1095, 0, {"guildId":0})
	var payload := {"guildId":9,"name":"苍穹之翼","level":4,"leaderId":8,"dailyResetIn":3920,"raidResetIn":176720,
		"donateExpPerGold":1000,"donateOptions":[50000,10000],"donateDailyMax":3,"members":[
		{"accountId":9,"name":"霜月","class":2,"level":78,"donateLeft":2,"raidHits":2},
		{"accountId":7,"name":"长风","class":1,"level":90,"online":true,"donateLeft":3,"raidHits":1},
		{"accountId":8,"name":"云舟","class":2,"level":115,"online":true,"role":"leader","donateLeft":1,"raidHits":3,"feasted":true,"captures":1},
		{"accountId":10,"name":"清浅","class":1,"level":68,"online":true,"donateLeft":3}],
		"raid":{"boss":"深渊魔龙","hp":60000,"damage":24000,"daily":3},
		"guildMap":{"daily":2},"feast":{"open":true}}
	social.handle_guild_sync(1095, 0, payload)
	check(ui.daily.visible and social.guild_clock.welcome, "join opens welcome")
	check(ui.daily.summary.text.contains("1 / 4") and ui.daily.rows.get_child(2).get_child(1).text.contains("已参与  1/3"), "partial quota counts once")
	check(ui.daily.rows.get_child(1).get_child(1).text.contains("+10"), "quick donation gain")
	app.inventory.gold = 9000
	app.inventory.changed.emit()
	check(ui.daily.quick.disabled and ui.daily.quick.text.contains("1000"), "live quick shortfall")
	app.inventory.gold = 32000
	app.inventory.changed.emit()
	check(not ui.daily.quick.disabled, "quick unlocked after wallet sync")
	var sent := []
	ui.daily.donate.connect(func(amount): sent.append(amount))
	ui.daily.quick.pressed.emit()
	check(sent == [10000] and ui.status.text == "未连接服务器", "lowest tier, offline does not spend")
	social.handle_guild_sync(1095, 0, payload)
	var path := OS.get_environment("GUILD_SHOTS")
	for tab in ["daily", "members"]:
		ui._show_tab(tab)
		for res in [Vector2i(1280,720),Vector2i(844,390)]:
			root.size = res
			for i in 8:
				await process_frame
			check(ui.panel.get_global_rect().encloses(ui.body.get_global_rect()), "body fits " + str(res))
			if not path.is_empty():
				await RenderingServer.frame_post_draw
				var image := root.get_texture().get_image()
				check(image.get_size() == res and image.save_png(path.path_join("guild_%s_%d.png" % [tab,res.x])) == OK, "screenshot")
	check(ui.member_rows.get_child(0).get_child(1).text == "云舟" and ui.member_rows.get_child(3).get_child(1).text == "霜月", "online then daily participation")
	check(ui.activity.text.contains("今日参与 3 人") and ui.member_rows.get_child(0).get_child(5).text.contains("捐2  征3  图1  宴1"), "per-member counts and unique participants")
	check(ui.daily.countdown.text.contains("首领重置"), "weekly clock")
	ui.daily.rows.get_child(0).get_child(2).pressed.emit()
	check(ui.chat_box.visible and ui.chat_input.text.contains("大家好") and not social.guild_clock.welcome, "editable greeting")
	ui.daily.rows.get_child(4).get_child(2).pressed.emit()
	check(ui.donate_box.visible, "compare tiers shortcut")
	payload.members[1].donateLeft = 0
	social.handle_guild_sync(1095, 0, payload)
	check(ui.daily.quick.disabled and not social.guild_clock.welcome, "quota and welcome persist on push")
	ui.queue_free()
	await process_frame
	var events := []
	var clock = social.guild_clock
	var notify := func(text): events.append(text)
	var refresh := func(): events.append("refresh")
	payload.raidResetIn = 299
	payload.lots = [{"left":299}]
	clock.sync(payload, 0, notify)
	clock.tick(1000, notify, refresh)
	clock.sync(payload, 1000, notify)
	clock.tick(2000, notify, refresh)
	check(events.size() == 1 and events[0].contains("拍卖") and events[0].contains("首领"), "closed-panel reminders once")
	clock.tick(301000, notify, refresh)
	check(events.size() == 2 and events.back() == "refresh", "one query after simultaneous deadlines")
	print("guild_daily_verify: ", "FAIL" if failed else "PASS")
	quit(int(failed))
