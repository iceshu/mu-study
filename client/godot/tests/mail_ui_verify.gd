extends SceneTree

## G12: MailUI renders S2C_MailList 1083 payloads and mu_hud.open_mail()
## opens the panel. Offline frame-injection style (like rank_ui_verify).

var failures := 0

func check(ok: bool, message: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", message])
	if not ok:
		failures += 1

func _all_descendants(node: Node) -> Array:
	var out: Array = []
	for c in node.get_children():
		out.append(c)
		out.append_array(_all_descendants(c))
	return out

func _has_label(node: Node, text: String) -> bool:
	for child in _all_descendants(node):
		if child is Label and child.text == text:
			return true
	return false

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var app := root.get_node("GameApp")
	app.offline = true
	var ui = load("res://scripts/ui/mail_ui.gd").new()
	root.add_child(ui)
	await process_frame
	check(ui.status.text == "未连接服务器", "offline request shows not-connected")
	var payload := {
		"ok": true,
		"unread": 1,
		"preview": {"ready": 1, "gold": 3000, "items": 3, "skipped": 0},
		"mails": [
			{
				"id": 7,
				"sender": "系统",
				"title": "恶魔广场奖励",
				"body": "背包已满，奖励已转入邮件。",
				"attachments": [{"tplId": 1, "level": 7, "luck": true, "count": 1, "exc": ["add:2"]}, {"tplId": 201, "count": 2}, {"gold": 3000}],
				"isRead": false,
				"isClaimed": false,
				"createdAt": "2026-11-08",
			},
			{
				"id": 8,
				"sender": "系统",
				"title": "交易行结算",
				"body": "",
				"attachments": [{"gold": 12800}],
				"isRead": true,
				"isClaimed": true,
				"expiresIn": 7200,
				"createdAt": "2026-11-07",
			},
			{"id": 9, "sender": "系统", "title": "活动公告", "isRead": true, "expiresIn": 0},
		],
	}
	ui._on_mail_list(payload)
	check(ui.rows.get_child_count() == 3, "three mail blocks rendered")
	check(ui.status.text.contains("共 3 封"), "status shows count 3")
	# c7a06a0 wrapped each mail block in a PanelContainer card, so the claim
	# button / 已领取 label now sit at card -> block -> head; search the whole
	# row subtree instead of assuming the old flat layout.
	var first = ui.rows.get_child(0)
	var claim_found := false
	for c in _all_descendants(first):
		if c is Button and c.text == "领取":
			claim_found = true
	check(claim_found, "unclaimed mail shows claim button")
	var second = ui.rows.get_child(1)
	check(_has_label(first, "未读") and _has_label(first, "附件待领 · 不过期"), "unread protected attachment")
	var expired = ui.rows.get_child(2)
	check(_has_label(expired, "已读") and _has_label(expired, "无附件") and _has_label(expired, "已过期 · 刷新后清理"), "expired notice explains cleanup")
	var done_found := false
	for c in _all_descendants(second):
		if c is Label and c.text == "已领取":
			done_found = true
	check(done_found, "claimed mail shows 已领取")
	check(ui.badge.text == "未读 1", "server unread badge")
	check(ui.preview.text.contains("金币 3000") and ui.preview.text.contains("物品 3 件"), "claim-all projection")
	var names := false
	var warning := false
	for c in _all_descendants(ui.rows):
		if c is Label and c.text.contains("小型斧 +7") and c.text.contains("幸运") and c.text.contains("追加+8"):
			names = true
		if c is Label and c.text == "2 小时后过期" and c.get_theme_color("font_color").r > 0.95:
			warning = true
	check(names and warning, "equipment attributes and expiry warning")
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	for vp in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = vp
		for i in 6:
			await process_frame
		check(ui.panel.get_global_rect().encloses(ui.preview.get_global_rect()) and ui.preview.get_line_count() == 1, "preview fits " + str(vp))
		var actions := 0
		for c in _all_descendants(ui):
			if c is Button and c.text in ["一键领取", "删除已读"]:
				actions += 1
				check(ui.panel.get_global_rect().encloses(c.get_global_rect()), c.text + " fits " + str(vp))
		check(actions == 2, "both bulk controls present")
		var out := OS.get_environment("MAIL_SHOTS")
		if not out.is_empty():
			await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			check(image.get_size() == vp and image.save_png(out + "/mail_%dx%d.png" % [vp.x,vp.y]) == OK, "capture " + str(vp))
	payload.preview = {"ready": 4, "gold": 15000, "items": 7, "skipped": 1}
	ui._on_mail_list(payload)
	check(not ui.all_btn.disabled and ui.preview.text.contains("全箱可领 4 封") and ui.preview.text.contains("金币 15000") and ui.preview.text.contains("物品 7 件") and ui.preview.text.contains("保留 1 封"), "whole inbox totals independent of displayed rows")
	payload.preview = {"ready": 0, "skipped": 1}
	payload.mails[0].skipReason = "背包已满"
	ui._on_mail_list(payload)
	check(ui.all_btn.disabled and ui.preview.text.contains("保留 1 封"), "all skipped")
	ui._on_mail_list({"ok": true, "mails": []})
	check(not ui.preview.visible and not ui.all_btn.disabled, "legacy server still allows whole-inbox claim")
	check(ui.rows.get_child_count() == 1 and ((ui.rows.get_child(0).get_node_or_null("Hint") is Label and ui.rows.get_child(0).get_node("Hint").text == "暂无邮件") or (ui.rows.get_child(0) is Label and ui.rows.get_child(0).text == "暂无邮件")), "empty inbox placeholder")
	ui._on_mail_list({"ok": false, "msg": "test fail"})
	check(ui.status.text == "test fail", "failure shows server message")
	ui._on_mail_claim({"ok": false, "msg": "附件已领取", "mailId": 7})
	check(ui.status.text == "附件已领取", "claim reject shows message")
	ui.queue_free()
	var hud = load("res://scripts/ui/mu_hud.gd").new()
	root.add_child(hud)
	await process_frame
	hud.open_mail()
	check(hud.get_node_or_null("MailUI") != null, "open_mail adds MailUI panel")
	app.mail_list.emit({"ok": true, "mails": [], "unread": 3})
	check(hud.red_dots().is_pending("mail"), "whole-inbox unread restores HUD dot")
	app.mail_list.emit({"ok": true, "mails": [], "unread": 0})
	check(not hud.red_dots().is_pending("mail"), "no unread clears HUD dot")
	hud.queue_free()
	await process_frame
	print("mail_ui_verify: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)
