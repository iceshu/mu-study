extends SceneTree

## G11: GuildUI renders sync/chat payloads; mu_hud.open_guild() opens panel.

var failures := 0

func check(ok: bool, message: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", message])
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var app := root.get_node("GameApp")
	app.offline = true
	var ui = load("res://scripts/ui/guild_ui.gd").new()
	root.add_child(ui)
	await process_frame
	check(ui.status.text == "未连接服务器", "offline request shows not-connected")
	ui._on_guild_sync({
		"guildId": 0,
		"name": "",
		"leaderId": 0,
		"members": [],
	})
	check(ui.status.text == "未加入战盟", "empty guild status")
	ui._show_tab("donate")
	check(ui.offers.get_child(0).text.contains("先加入战盟"), "no guild donation hint")
	ui._show_tab("members")
	check(ui.member_rows.get_child_count() == 1, "empty guild placeholder row")
	ui._on_guild_sync({
		"guildId": 9,
		"name": "苍穹",
		"leaderId": 1,
		"members": [
			{"accountId": 1, "name": "盟主甲", "class": 1, "level": 120, "role": "leader", "online": true},
			{"accountId": 2, "name": "成员乙", "class": 2, "level": 80, "role": "member", "online": false},
		],
	})
	check(ui.status.text.contains("苍穹") and ui.status.text.contains("2 人"), "status shows guild name and count")
	check(ui.member_rows.get_child_count() == 2, "two member rows")
	var offline_line = ui.member_rows.get_child(1)
	var has_offline := false
	for c in offline_line.get_children():
		if c is Label and str(c.text).contains("离线"):
			has_offline = true
	check(has_offline, "offline member labeled 离线")
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(844, 390)
	for i in 4:
		await process_frame
	var leader_row = ui.member_rows.get_child(0)
	check(leader_row.find_child("LeaderCrown", true, false) != null, "guild leader marked")
	check(leader_row.get_child(1).global_position.x == offline_line.get_child(1).global_position.x, "member names align across ranks")
	check(leader_row.get_child(1).get_theme_color("font_color") != offline_line.get_child(1).get_theme_color("font_color"), "offline name dimmed")
	ui._show_tab("chat")
	check(ui.chat_box.visible, "chat tab visible")
	ui._on_chat_msg({"channel": "world", "fromName": "x", "text": "ignore"})
	check(ui.chat_log.get_child_count() == 0, "non-guild chat ignored")
	ui._on_chat_msg({"channel": "guild", "fromName": "盟主甲", "text": "大家好"})
	check(ui.chat_log.get_child_count() == 1, "guild chat appended")
	check(ui.chat_log.get_child(0).text.contains("大家好"), "guild chat text shown")
	ui._on_guild_result({"ok": false, "msg": "guild full"})
	check(ui.status.text == "guild full", "result failure shown")
	app.my_account_id = 2
	app.inventory.gold = 75000
	var data := {"guildId": 9, "name": "苍穹", "level": 4, "exp": 650, "expNext": 1000,
		"donateOptions": [10000, 50000, 200000], "donateDailyMax": 3, "donateExpPerGold": 1000,
		"memberCap": 65, "expBonusPct": 4, "members": []}
	for i in 11:
		data.members.append({"accountId": i + 1, "name": ["落星", "云舟", "凌风", "夜雨", "白羽", "逐月", "晨曦", "流火", "寒川", "听雪", "苍狼"][i], "contribution": (i * 7 % 11) * 30, "donateLeft": 2})
	app._social_handler.handle_guild_sync(1095, 0, data)
	ui._show_tab("donate")
	check(ui.status.text.contains("Lv.4") and ui.offers.get_child(0).text.contains("650 / 1000"), "level and exp")
	check(ui.offers.get_child(1).value == 650 and ui.offers.get_child(2).text.contains("+4%"), "progress and benefits")
	check(ui.offers.get_child(3).text.contains("2 / 3"), "daily donations remaining")
	check(ui.offers.get_child_count() == 7 and not ui.offers.get_child(4).disabled and ui.offers.get_child(4).text.contains("10,000 金币  (+10"), "tier buttons")
	check(ui.ranking.get_child_count() == 11 and ui.ranking.get_child(1).get_child(2).text == "300", "top ten by contribution")
	check(ui.offers.get_child(4).text.contains("余 65,000") and ui.offers.get_child(4).text.contains("贡献至 220"), "wallet and contribution preview")
	check(ui.offers.get_child(6).disabled and ui.offers.get_child(6).text.contains("还差 125,000"), "unaffordable tier")
	var out := OS.get_environment("GUILD_SHOTS")
	for resolution in [Vector2i(1280, 720), Vector2i(844, 390)]:
		root.size = resolution
		for frame in 6:
			await process_frame
		check(ui.offers.get_parent().get_global_rect().encloses(ui.offers.get_child(6).get_global_rect()), "last tier fits %s" % resolution)
		if not out.is_empty():
			await RenderingServer.frame_post_draw
			var shot := root.get_texture().get_image()
			check(shot.get_size() == resolution and shot.save_png(out.path_join("guild_%dx%d.png" % [resolution.x, resolution.y])) == OK, "donation screenshot %s" % resolution)
	app._social_handler.handle_guild_result(1096, 0, {"ok":true,"msg":"donated","gold":25000})
	check(app.inventory.gold == 25000 and ui.offers.get_child(5).disabled, "authoritative donation balance")
	app._social_handler.handle_guild_result(1096, 0, {"ok":true,"msg":"ok"})
	check(app.inventory.gold == 25000, "other guild results leave wallet alone")
	app._social_handler.handle_guild_result(1096, 0, {"ok":true,"msg":"donated"})
	check(app.inventory.gold == 0 and ui.offers.get_child(4).disabled, "omitted zero balance")
	data.expNext = 700
	ui._on_guild_sync(data)
	check(ui.offers.get_child(5).text.contains("可升级") and not ui.offers.get_child(4).text.contains("可升级"), "exact threshold")
	data.members[1].donateLeft = 0
	data.expNext = 0
	ui._on_guild_sync(data)
	check(ui.offers.get_child(0).text.contains("满级") and ui.offers.get_child(4).disabled, "max level and daily cap")
	app._social_handler.handle_guild_result(1096, 0, {"ok": false, "msg": "donate limit"})
	check(ui.status.text == "今日捐献次数已用完", "localized limit")
	ui.queue_free()
	var hud = load("res://scripts/ui/mu_hud.gd").new()
	root.add_child(hud)
	await process_frame
	hud.open_guild()
	check(hud.get_node_or_null("GuildUI") != null, "open_guild adds GuildUI panel")
	await process_frame
	var bounds: Rect2 = hud.get_node("GuildUI").panel.get_global_rect()
	check(hud._safe_rect().encloses(bounds) and not hud._skill_cluster_rect(hud._vp()).intersects(bounds), "844 guild clears skill fan")
	var found_guild := false
	for b in hud._fn_buttons:
		if b.text == "战盟":
			found_guild = true
	check(found_guild, "menu has 战盟 button")
	hud.queue_free()
	await process_frame
	print("guild_ui_verify: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)
