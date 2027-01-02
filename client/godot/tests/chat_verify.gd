extends SceneTree

## G5 离线单测：聊天 1013/1014 + 系统 1051 入框，折叠/未读。
## Run: godot --headless --path client/godot --script res://tests/chat_verify.gd
const Proto = preload("res://scripts/net/proto.gd")

var failures := 0
var sent: Array = []
var toasts: Array = []

func check(ok: bool, message: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", message])
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var app: Node = root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_name = "我"
	app.map_id = "lorencia"
	app.chat_messages.clear()
	app._chat_last_sent_ms = 0
	app.inventory_command_requested.connect(func(cmd: int, payload: Dictionary) -> void:
		sent.append({"cmd": cmd, "payload": payload.duplicate(true)})
	)
	app.toast.connect(func(m: String) -> void: toasts.append(m))

	check(Proto.C2S_CHAT == 1013 and Proto.S2C_CHAT == 1014, "proto 1013/1014")
	check(Proto.S2C_SYS_NOTICE == 1051, "proto 1051")
	check(app.chat_payload("world", "你好") == {"channel": "world", "text": "你好"}, "1013 payload shape")
	check(app.chat_rune_count("你") == 1 and app.chat_rune_count("a") == 1, "rune count basic")
	check(app.chat_rune_count("你".repeat(140)) == 140, "140 CJK runes")
	check(app.chat_rune_count("你".repeat(141)) == 141, "141 CJK runes")

	# —— 发送：空 / 超长 / 正常 / 节流 ——
	sent.clear()
	toasts.clear()
	check(not app.request_chat("world", "") and sent.is_empty(), "empty text does not send 1013")
	sent.clear()
	toasts.clear()
	var long141 := "你".repeat(141)
	check(not app.request_chat("world", long141), "141 runes rejected")
	check(sent.is_empty(), "141 runes does not emit 1013")
	check(toasts.size() >= 1 and str(toasts[0]).contains("过长"), "141 runes toast")

	sent.clear()
	toasts.clear()
	app.request_chat("world", "你好世界")
	check(sent.size() == 1 and int(sent[0]["cmd"]) == 1013, "valid text emits 1013")
	if sent.size() == 1:
		check(sent[0]["payload"] == {"channel": "world", "text": "你好世界"}, "1013 payload {channel:world,text}")

	sent.clear()
	toasts.clear()
	app.request_chat("world", "第二条")
	check(sent.is_empty(), "throttle blocks second within 1s")
	check(toasts.size() >= 1 and str(toasts[0]).contains("过快"), "throttle toast")

	# party 可发（离线仍 emit 1013，返回值同 world 为 false）；system / near 仍拒发
	sent.clear()
	toasts.clear()
	app._chat_last_sent_ms = 0
	app.request_chat("party", "队内")
	check(sent.size() == 1 and int(sent[0]["cmd"]) == 1013, "party emits 1013")
	if sent.size() == 1:
		check(sent[0]["payload"] == {"channel": "party", "text": "队内"}, "1013 party payload")
	sent.clear()
	check(not app.request_chat("system", "系统") and sent.is_empty(), "system channel not sent")
	check(not app.request_chat("near", "附近") and sent.is_empty(), "near channel not sent")

	# —— 1014 入框，最近 30 条 ——
	app.chat_messages.clear()
	app._dispatch_frame(Proto.S2C_CHAT, 1, {
		"fromId": 2,
		"fromName": "勇者·星辰",
		"channel": "world",
		"text": "在吗",
	})
	check(app.chat_messages.size() == 1, "1014 stores one message")
	if app.chat_messages.size() == 1:
		var m0: Dictionary = app.chat_messages[0]
		check(str(m0.get("fromName", "")) == "勇者·星辰" and str(m0.get("text", "")) == "在吗", "1014 fields")

	for i in range(40):
		app.apply_chat_msg({
			"fromId": 3,
			"fromName": "N%d" % i,
			"channel": "world",
			"text": "m%d" % i,
		})
	check(app.chat_messages.size() == 30, "keeps last 30 messages")
	if app.chat_messages.size() == 30:
		var first: Dictionary = app.chat_messages[0]
		var last: Dictionary = app.chat_messages[29]
		check(str(first.get("text", "")) == "m10", "oldest is m10 after overflow")
		check(str(last.get("text", "")) == "m39", "newest is m39")

	# —— 1051 入系统页；仅 event 公告仍 toast ——
	toasts.clear()
	var before_sys: int = app.chat_messages.size()
	app._dispatch_frame(Proto.S2C_SYS_NOTICE, 2, {"text": "血色城堡开门了", "kind": "event"})
	check(toasts.size() >= 1 and str(toasts[0]).contains("血色城堡"), "1051 event still toasts")
	# Already at cap 30: size stays 30, but last row must be the notice.
	check(app.chat_messages.size() == mini(before_sys + 1, 30), "1051 appended (cap 30)")
	if app.chat_messages.size() > 0:
		var sys: Dictionary = app.chat_messages[app.chat_messages.size() - 1]
		check(str(sys.get("channel", "")) == "system", "1051 channel=system")
		check(str(sys.get("kind", "")) == "event", "1051 kind=event")
		check(str(sys.get("text", "")) == "血色城堡开门了", "1051 text")

	toasts.clear()
	app.apply_sys_notice({"text": "打出了卓越装备", "kind": "drop"})
	check(toasts.is_empty(), "drop notice stays in chat only")
	app.apply_sys_notice({"text": "服务器维护", "kind": "system"})
	check(toasts.is_empty(), "system notice stays in chat only")

	# —— HUD 挂载 + 渲染 / 折叠 / 未读 ——
	var hud: Control = load("res://scripts/ui/mu_hud.gd").new()
	root.add_child(hud)
	await process_frame
	# O11: ChatBox is built in HUD phase 2 on the next _process tick.
	if hud.has_method("_ensure_hud_phase2"):
		hud._ensure_hud_phase2()
	await process_frame
	var chat: Control = hud.get_node_or_null("ChatBox")
	check(chat != null, "ChatBox attached")
	if chat == null:
		_finish()
		return

	check(not chat.is_expanded(), "chat starts collapsed")
	var opener := _find_button(chat, "ChatExpandBtn")
	check(opener.is_visible_in_tree() and opener.size.y >= 44, "chat strip is tappable")
	opener.pressed.emit()
	await process_frame
	check(chat.is_expanded(), "tap opens chat")
	var list_node: Node = chat.get_node_or_null("ChatBoxPanel/ChatBody/ChatScroll/ChatMessageList")
	if list_node == null:
		list_node = _find_named(chat, "ChatMessageList")
	check(list_node != null, "ChatMessageList exists")

	# 世界页应渲染 名字：内容
	chat.set_channel("world")
	await process_frame
	var world_ok := false
	if list_node:
		for child in list_node.get_children():
			if child is RichTextLabel and child.get_parsed_text().contains("："):
				world_ok = true
				break
	check(world_ok, "world tab renders 名字：内容")

	# O7: 队伍页签过滤 party 消息
	var party_tab: Button = _find_button(chat, "ChatTabParty")
	check(party_tab != null and party_tab.text == "队伍", "party tab exists")
	app.apply_chat_msg({"fromId": 8, "fromName": "队友甲", "channel": "party", "text": "集合"})
	party_tab.pressed.emit()
	await process_frame
	list_node = chat.get_node_or_null("ChatBoxPanel/ChatBody/ChatScroll/ChatMessageList")
	if list_node == null:
		list_node = _find_named(chat, "ChatMessageList")
	var party_ok := false
	var party_leaked_world := false
	if list_node:
		for child in list_node.get_children():
			if child is RichTextLabel:
				var pt: String = child.get_parsed_text()
				if pt.contains("集合"):
					party_ok = true
				if pt.contains("在吗") or pt.contains("m39"):
					party_leaked_world = true
	check(party_ok and not party_leaked_world, "party tab shows party only")
	check(chat.current_channel() == "party", "current channel is party")
	check(party_tab.button_pressed, "active party tab stays pressed")
	app.apply_chat_msg({"channel": "party", "fromName": "[b]甲", "text": "[url]集合[/url]"})
	var latest := list_node.get_child(-1) as RichTextLabel
	check(latest.get_parsed_text().ends_with("[b]甲：[url]集合[/url]"), "chat markup stays literal")
	check(latest.get_parsed_text().left(5).count(":") == 1, "new message shows local HH:MM")
	var party_send: Button = _find_button(chat, "ChatSendBtn")
	check(party_send != null and not party_send.disabled, "party tab can send")

	chat.set_channel("system")
	await process_frame
	list_node = chat.get_node_or_null("ChatBoxPanel/ChatBody/ChatScroll/ChatMessageList")
	if list_node == null:
		list_node = _find_named(chat, "ChatMessageList")
	var sys_ok := false
	var drop_ok := false
	if list_node:
		for child in list_node.get_children():
			if child is RichTextLabel:
				var t: String = child.get_parsed_text()
				if t.contains("血色城堡"):
					sys_ok = true
				if t.contains("卓越"):
					var band := child.get_theme_stylebox("normal") as StyleBoxFlat
					drop_ok = band != null and band.border_width_left > 0 and band.bg_color.a > 0
	check(sys_ok and drop_ok, "system tab shows event+drop notices")

	# G5: 4 tabs (world / party / guild / system)
	var guild_tab: Button = _find_button(chat, "ChatTabGuild")
	check(guild_tab != null and guild_tab.text == "战盟", "guild tab exists")
	var world_tab: Button = _find_button(chat, "ChatTabWorld")
	check(world_tab != null and world_tab.text == "世界", "world tab exists")

	# Not in guild: send disabled
	check(app.guild_id == 0, "offline default: not in guild")
	chat.set_channel("guild")
	await process_frame
	var guild_send: Button = _find_button(chat, "ChatSendBtn")
	check(guild_send != null and guild_send.disabled, "guild tab send disabled when not in guild")
	var guild_input: LineEdit = _find_named(chat, "ChatInput") as LineEdit
	check(guild_input != null and not guild_input.editable, "guild input not editable when not in guild")

	# Join guild via real 1095 sync: guild_id updates + send enables live (no tab re-select)
	app._dispatch_frame(Proto.S2C_GUILD_SYNC, 1, {"guildId": 7, "name": "龙盟", "members": []})
	await process_frame
	check(app.guild_id == 7, "1095 sync sets guild_id")
	guild_send = _find_button(chat, "ChatSendBtn")
	check(guild_send != null and not guild_send.disabled, "guild tab send enabled after joining guild")
	check(guild_input != null and guild_input.editable, "guild input editable after joining guild")

	# Leave guild via 1095 empty sync: guild_id resets + send disables live
	app._dispatch_frame(Proto.S2C_GUILD_SYNC, 1, {"guildId": 0, "name": "", "members": []})
	await process_frame
	check(app.guild_id == 0, "1095 empty sync clears guild_id")
	guild_send = _find_button(chat, "ChatSendBtn")
	check(guild_send != null and guild_send.disabled, "guild tab send disabled after leaving guild")
	# Re-join for the isolation checks below
	app._dispatch_frame(Proto.S2C_GUILD_SYNC, 1, {"guildId": 7, "name": "龙盟", "members": []})
	await process_frame

	# Guild messages isolated to guild tab
	app.apply_chat_msg({"fromId": 10, "fromName": "盟友", "channel": "guild", "text": "盟内呼叫"})
	app.apply_chat_msg({"fromId": 11, "fromName": "世界人", "channel": "world", "text": "世界喊话"})
	chat.set_channel("guild")
	await process_frame
	list_node = chat.get_node_or_null("ChatBoxPanel/ChatBody/ChatScroll/ChatMessageList")
	if list_node == null:
		list_node = _find_named(chat, "ChatMessageList")
	var guild_only := true
	var guild_seen := false
	if list_node:
		for child in list_node.get_children():
			if child is RichTextLabel:
				var gt: String = child.get_parsed_text()
				if gt.contains("盟内呼叫"):
					guild_seen = true
				if gt.contains("世界喊话"):
					guild_only = false
	check(guild_seen and guild_only, "guild tab shows guild messages only")

	var send_btn: Button = _find_button(chat, "ChatSendBtn")
	check(send_btn != null and send_btn.custom_minimum_size.y >= 44.0, "send button >= 44px")
	chat.set_channel("world")
	await process_frame
	var input: LineEdit = _find_named(chat, "ChatInput") as LineEdit
	check(input != null, "ChatInput exists")
	check(input.mouse_filter == Control.MOUSE_FILTER_STOP, "ChatInput mouse STOP")
	check(input.focus_mode == Control.FOCUS_CLICK, "ChatInput focus click")
	check(input.editable, "ChatInput editable on world")
	# Layout: panel bottom clears ShieldBottom so the input row stays clickable.
	var shield: Control = hud.get_node_or_null("ShieldBottom") as Control
	if chat.has_method("_layout"):
		chat._layout()
	await process_frame
	if shield != null:
		var chat_rect: Rect2 = chat.get_global_rect()
		var shield_rect: Rect2 = shield.get_global_rect()
		check(chat_rect.end.y <= shield_rect.position.y + 0.5,
			"ChatBox above ShieldBottom (chat.y=%s shield.y=%s)" % [chat_rect.end.y, shield_rect.position.y])
	input.grab_focus()
	await process_frame
	check(input.has_focus(), "ChatInput can grab focus")
	sent.clear()
	toasts.clear()
	app._chat_last_sent_ms = 0
	input.text = "点发送测"
	if send_btn:
		send_btn.emit_signal("pressed")
	await process_frame
	check(sent.size() == 1 and int(sent[0]["cmd"]) == 1013, "send button emits 1013")
	if sent.size() == 1:
		check(sent[0]["payload"] == {"channel": "world", "text": "点发送测"}, "send payload text")
	check(input.text == "", "send clears input")

	app.my_name = "星夜"
	app.apply_chat_msg({"fromName":"月影", "channel":"party", "text":"@星夜，集合！"})
	check(party_tab.get_node("Alert").text == "@", "mention marked on inactive channel")
	input.text = "世界草稿"
	chat.set_channel("party")
	var mention := list_node.get_child(-1) as RichTextLabel
	check(mention.get_theme_stylebox("normal").border_width_left == 3 and party_tab.get_node("Alert").text == "", "open clears alert but keeps mention highlight")
	check(not chat._mentions_me({"channel":"party", "text":"@星夜雨"}), "longer player name does not match")
	check(input.text.is_empty(), "draft does not leak across channels")
	chat._quick.pressed.emit()
	var phrase := chat._phrases.get_child(0) as Button
	phrase.pressed.emit()
	check(input.text == phrase.text and sent.size() == 1, "quick phrase prepares editable draft without sending")
	chat.set_channel("world")
	check(input.text == "世界草稿", "return restores draft")
	# 折叠 → 未读角标 → 展开清除
	_find_button(chat, "ChatCollapseBtn").pressed.emit()
	await process_frame
	check(not chat.is_expanded(), "collapsed")
	var expand_btn: Button = _find_button(chat, "ChatExpandBtn")
	check(expand_btn != null and expand_btn.visible, "expand button visible when collapsed")
	var badge: Label = _find_named(chat, "ChatUnreadBadge") as Label
	var unread_before: int = chat.unread_count()
	app.apply_chat_msg({"fromId": 9, "fromName": "路人", "channel": "world", "text": "未读测试"})
	await process_frame
	check(chat.unread_count() > unread_before, "unread increments while collapsed")
	check(badge != null and badge.visible, "unread badge visible")
	expand_btn.pressed.emit()
	await process_frame
	check(chat.is_expanded() and chat.unread_count() == 0, "expand clears unread")
	check(badge == null or not badge.visible, "badge hidden after expand")

	app.apply_chat_msg({"channel":"party", "fromName":"星河", "text":"集合"})
	app.apply_chat_msg({"channel":"party", "fromName":"星河", "text":"出发"})
	app.apply_chat_msg({"channel":"guild", "fromName":"月影", "text":"@星夜！"})
	check(party_tab.get_node("Alert").text == "2" and chat.unread_count() == 3, "inactive tabs count unseen rows")
	chat.set_expanded(false)
	check(badge.visible and badge.text == "@", "mentions take priority when collapsed")
	var preview := _find_button(chat, "ChatUnreadPreview")
	app.apply_chat_msg({"channel":"party", "fromName":"星河", "text":"北门等你"})
	check(preview.visible and preview.text.contains("战盟") and preview.text.contains("月影：@星夜！"), "preview prioritizes mention over newer chatter")
	preview.pressed.emit()
	check(chat.is_expanded() and chat.current_channel() == "guild" and not preview.visible, "preview opens mentioned channel directly")
	check(chat.unread_count() == 3, "opening guild preserves party unread")
	chat.set_expanded(false)
	check(badge.text == "3" and preview.text.contains("星河：北门等你"), "collapsed total and latest remaining preview survive reopening")
	chat.set_expanded(true)
	chat.set_channel("party")
	chat._quick.pressed.emit()
	check(chat._phrases.get_child_count() == 6, "six quick choices")
	check(chat._scope.text.contains("队伍") and chat._scope.text.contains("不会发送"), "quick hint retains destination and explains draft-only behavior")
	app.apply_chat_msg({"channel":"party", "fromName":"月影", "text":"稍等"})
	check(chat.unread_count() == 1, "quick menu does not mark hidden chat read")
	input.text = "字".repeat(139)
	chat._phrases.get_child(5).pressed.emit()
	check(input.text.length() == 139 and chat._phrases.visible, "reject oversized phrase without losing draft")
	input.text = ""
	chat._phrases.get_child(5).pressed.emit()
	check(input.text == "我来引怪！" and chat.unread_count() == 0, "party shortcut fills draft and returns to chat")
	chat.set_channel("world")
	chat.set_expanded(false)
	app.apply_chat_msg({"channel":"party", "fromId":1, "fromName":"星夜", "text":"集合"})
	check(chat.unread_count() == 0 and not preview.visible, "own echo not unread")
	app.apply_sys_notice({"text":"维护通知"})
	check(preview.visible and preview.text.contains("系统") and preview.text.contains("维护通知"), "system preview identifies source")
	app._clear_chat_state()
	check(not preview.visible and preview.text.is_empty(), "reset removes unread preview")
	app.apply_chat_msg({"channel":"party", "fromName":"月影", "text":"@星夜！"})
	chat.set_expanded(true)
	for i in app.CHAT_MAX_MESSAGES:
		app.apply_sys_notice({"text":"消息%d" % i})
	check(chat.unread_count() == 0, "evicted mentions do not leave stale badges")

	# Exercise the compact layout with a full history and a long incoming line.
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(844, 390)
	app.apply_chat_msg({"channel": "world", "fromName": "月影", "text": "长".repeat(140)})
	for i in range(4):
		await process_frame
	var panel := _find_named(chat, "ChatBoxPanel") as Control
	var scroll := _find_named(chat, "ChatScroll") as ScrollContainer
	var last_line := list_node.get_child(-1) as RichTextLabel
	check(panel.get_global_rect().end.x < hud._skill_cluster_rect(hud._vp()).position.x, "compact chat clears skills")
	check(last_line.size.y > scroll.size.y, "long message wraps on phone")
	check(absf(last_line.get_global_rect().end.y - scroll.get_global_rect().end.y) <= 1, "newest line visible after wrap")

	chat.set_expanded(false)
	app.apply_chat_msg({"channel":"party", "fromName":"月影", "text":"长".repeat(140)})
	await process_frame
	var bubble := preview.get_global_rect()
	check(preview.visible and bubble.size.y == 44 and bubble.end.x < hud._skill_cluster_rect(hud._vp()).position.x, "long compact preview stays one row clear of skills")
	check(not bubble.has_point(Vector2(root.size) / 2) and not bubble.intersects(opener.get_global_rect()), "compact preview clears player and chat button")
	chat.set_expanded(true)

	if not OS.get_environment("CHAT_SHOTS").is_empty():
		input.release_focus()
		app._clear_chat_state()
		chat.set_channel("world")
		app.apply_chat_msg({"channel":"world", "fromName":"凌风", "text":"冰风谷组队，还缺一位！"})
		app.apply_chat_msg({"channel":"world", "fromName":"星河", "text":"我来，北门等我。"})
		app.apply_sys_notice({"text":"血色城堡即将开放"})
		app.apply_chat_msg({"channel":"party", "fromName":"星河", "text":"@星夜，来吗？"})
		for i in 3:
			app.apply_chat_msg({"channel":"guild", "fromName":"盟主", "text":"集合"})
		app.apply_chat_msg({"channel":"world", "fromName":"夜风", "text":"有人一起练级吗？"})
		app.apply_sys_notice({"kind":"drop", "text":"月影获得了卓越护手"})
		app.apply_chat_msg({"channel":"world", "fromName":"月影", "text":"@星夜，勇者大陆集合！"})
		for resolution in [Vector2i(1280,720), Vector2i(844,390)]:
			root.size = resolution
			for mode in ["preview", "chat", "quick"]:
				chat.set_expanded(mode != "preview")
				chat._toggle_phrases(mode == "quick")
				for i in 8: await process_frame
				await RenderingServer.frame_post_draw
				var path := OS.get_environment("CHAT_SHOTS").path_join("%d-%s.png" % [resolution.x, mode])
				check(root.get_texture().get_image().save_png(path) == OK, path)
	hud.queue_free()
	await process_frame
	_finish()

func _finish() -> void:
	print("chat_verify: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)

func _find_button(root_node: Node, btn_name: String) -> Button:
	if root_node == null:
		return null
	if root_node is Button and root_node.name == btn_name:
		return root_node as Button
	for child in root_node.get_children():
		var hit: Button = _find_button(child, btn_name)
		if hit != null:
			return hit
	return null

func _find_named(root_node: Node, node_name: String) -> Node:
	if root_node == null:
		return null
	if root_node.name == node_name:
		return root_node
	for child in root_node.get_children():
		var hit: Node = _find_named(child, node_name)
		if hit != null:
			return hit
	return null
