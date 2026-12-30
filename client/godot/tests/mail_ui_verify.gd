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
		"mails": [
			{
				"id": 7,
				"sender": "系统",
				"title": "恶魔广场奖励",
				"body": "背包已满，奖励已转入邮件。",
				"attachments": [{"tplId": 201, "count": 1}],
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
				"createdAt": "2026-11-07",
			},
		],
	}
	ui._on_mail_list(payload)
	check(ui.rows.get_child_count() == 2, "two mail blocks rendered")
	check(ui.status.text.contains("共 2 封"), "status shows count 2")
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
	var done_found := false
	for c in _all_descendants(second):
		if c is Label and c.text == "已领取":
			done_found = true
	check(done_found, "claimed mail shows 已领取")
	check(ui.badge.text == "未读 1", "server unread badge")
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	for vp in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = vp
		for i in 6:
			await process_frame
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
	ui._on_mail_list({"ok": true, "mails": []})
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
