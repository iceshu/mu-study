extends SceneTree

## G1 离线单测：eventId 按钮、1052 payload、1053 失败提示、1054 横幅、1055 日程/倒计时。
## Run: godot --headless --path client/godot --script res://tests/event_entry_verify.gd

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
	var GA = load("res://autoload/game_app.gd")
	var hud = load("res://scripts/ui/mu_hud.gd").new()
	root.add_child(hud)
	await process_frame

	# 1055 schedule
	var now_ms := int(Time.get_unix_time_from_system() * 1000.0)
	app._dispatch_frame(1055, 0, {"events": [
		{"id": "bloodcastle", "name": "血色城堡", "state": "closed", "opensAt": now_ms + 65000, "startsAt": now_ms + 245000, "endsAt": now_ms + 845000, "minLevel": 15},
		{"id": "devilsquare", "name": "恶魔广场", "state": "open", "opensAt": now_ms - 1000, "startsAt": now_ms + 30000, "endsAt": now_ms + 510000, "minLevel": 10},
	]})
	check(app.event_schedule.size() == 2, "1055 stored")
	check(app.event_name("bloodcastle") == "血色城堡", "event name from schedule")
	check(GA.event_slot_text(app.event_schedule[0], now_ms) == "血色城堡 · Lv15 · 01:05 后开门", "closed slot countdown")
	check(GA.event_slot_text(app.event_schedule[1], now_ms).contains("入口开放中"), "open slot text")
	check(GA.format_countdown(3_725_000) == "1:02:05" and GA.format_countdown(-5) == "00:00", "countdown formats")

	# eventId -> enter button
	hud.show_npc_dialog(6, "大天使使者")
	hud._npc_pending_seq = 7
	hud._npc_pending_id = 6
	hud._on_npc_frame(1033, 7, {"ok": true, "npcId": 6, "kind": "event", "eventId": "bloodcastle", "text": ["城堡开放的时候来找我"]})
	var enter: Button = null
	for b in hud.dialog_actions.get_children():
		if b is Button and b.name == "EventEnterButton":
			enter = b
	check(enter != null and enter.text == "进入 血色城堡", "eventId adds 进入 button")
	hud.show_npc_dialog(6, "大天使使者")
	hud._npc_pending_seq = 8
	hud._on_npc_frame(1033, 8, {"ok": true, "npcId": 6, "kind": "event", "text": ["x"]})
	var none := true
	for b in hud.dialog_actions.get_children():
		if b.name == "EventEnterButton": none = false
	check(none, "no eventId -> no enter button")
	hud.close_panel()

	var p: Dictionary = app.event_enter_payload("bloodcastle", 6.0)
	check(typeof(p["npcId"]) == TYPE_INT and p["npcId"] == 6 and p["eventId"] == "bloodcastle", "1052 payload ints")
	check(int(app._REQUEST_RESULT_CMD.get(1052, 0)) == 1053, "1052 expects 1053")

	# 1053 failure toast
	var toasts: Array = []
	app.toast.connect(func(m: String) -> void: toasts.append(m))
	app._dispatch_frame(1053, 0, {"ok": false, "msg": "level too low", "eventId": "bloodcastle"})
	app._dispatch_frame(1053, 0, {"ok": true, "msg": "ok", "eventId": "bloodcastle"})
	check(toasts == ["进入活动失败：等级不足"], "1053 failure toast only")

	# 1054 banner
	app._dispatch_frame(1054, 0, {"eventId": "bloodcastle", "name": "血色城堡", "phase": "kill", "text": "消灭城堡里的怪物 3/25", "endsAt": now_ms + 61000, "kills": 3, "need": 25})
	hud._event_banner.refresh()
	check(hud._event_banner.visible and hud._event_banner.text.begins_with("血色城堡 · 消灭城堡里的怪物 3/25 · 01:0"), "1054 banner: " + hud._event_banner.text)
	check(GA.event_banner_text({"eventId": "devilsquare", "name": "恶魔广场", "text": "t", "score": 12, "rank": 2}, now_ms) == "恶魔广场 · t · 分数 12 第 2 名", "devil square rank text")
	app._apply_map_change({"mapId": "lorencia", "entityId": 1})
	check(app.event_state.is_empty(), "leaving instance clears event state")
	hud._event_banner.refresh()
	check(not hud._event_banner.visible, "banner hidden outside event")
	app.transitioning = false
	app._transition_generation += 1

	# menu 活动 page
	hud.open_menu()
	check(hud._event_button.visible and hud._event_button.text == "活动", "menu has 活动 row")
	var prect: Rect2 = hud._panel_rect(hud._vp())
	check(hud._logout_button.position.y + hud._logout_button.size.y <= prect.end.y + 0.5, "logout row still inside menu panel")
	hud._event_button.pressed.emit()
	await process_frame
	var ui = hud.get_node_or_null("EventUI")
	check(ui != null, "活动 page opened")
	if ui:
		var texts: PackedStringArray = ui.refresh()
		check(texts.size() == 2 and texts[0].begins_with("血色城堡 · Lv15 · 01:0"), "活动 page rows: " + str(texts))
		ui.queue_free()
	hud.queue_free()
	await process_frame
	print("event_entry_verify: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)
