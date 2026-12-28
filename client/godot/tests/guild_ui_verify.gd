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
