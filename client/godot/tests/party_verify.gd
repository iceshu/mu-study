extends SceneTree

## G4 离线单测：组队 1057–1062 / PK 1071–1072 发送与 UI，以及 player_attack_allowed。
## Run: godot --headless --path client/godot --script res://tests/party_verify.gd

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
	app.inventory_command_requested.connect(func(cmd: int, payload: Dictionary) -> void:
		sent.append({"cmd": cmd, "payload": payload.duplicate(true)})
	)
	app.toast.connect(func(m: String) -> void: toasts.append(m))

	check(Proto.C2S_PARTY_INVITE == 1057 and Proto.S2C_PARTY_INVITE == 1058, "proto 1057/1058")
	check(Proto.C2S_PARTY_REPLY == 1059 and Proto.C2S_PARTY_LEAVE == 1060, "proto 1059/1060")
	check(Proto.S2C_PARTY_SYNC == 1061 and Proto.S2C_PARTY_RESULT == 1062, "proto 1061/1062")
	check(Proto.C2S_PARTY_KICK == 1099, "proto 1099 kick")
	check(Proto.C2S_PK_MODE == 1071 and Proto.S2C_PK_STATE == 1072, "proto 1071/1072")

	check(app.party_invite_payload(42) == {"targetId": 42}, "1057 payload shape")
	check(typeof(app.party_invite_payload(42)["targetId"]) == TYPE_INT, "1057 targetId is int")
	check(app.party_reply_payload(7, true) == {"fromId": 7, "accept": true}, "1059 accept payload")
	check(app.party_reply_payload(7, false) == {"fromId": 7, "accept": false}, "1059 decline payload")
	check(app.party_kick_payload(2) == {"targetAccountId": 2}, "1099 payload shape")
	check(typeof(app.party_kick_payload(2)["targetAccountId"]) == TYPE_INT, "1099 targetAccountId is int")
	check(app.pk_mode_payload(true) == {"on": true}, "1071 on payload")
	check(app.pk_mode_payload(false) == {"on": false}, "1071 off payload")

	# —— 发送路径（离线仍经 inventory_command_requested）——
	sent.clear()
	app.request_party_invite(99)
	check(sent.size() == 1 and int(sent[0]["cmd"]) == 1057, "invite emits 1057")
	if sent.size() == 1:
		check(sent[0]["payload"] == {"targetId": 99}, "1057 payload {targetId:99}")

	sent.clear()
	check(not app.request_party_invite(1) and sent.is_empty(), "cannot invite self")
	check(not app.request_party_invite(0) and sent.is_empty(), "cannot invite id 0")

	sent.clear()
	app.request_party_leave()
	check(sent.size() == 1 and int(sent[0]["cmd"]) == 1060, "leave emits 1060")
	if sent.size() == 1:
		check(sent[0]["payload"].is_empty(), "1060 empty payload")

	app.my_account_id = 1
	sent.clear()
	app.request_party_kick(2)
	check(sent.size() == 1 and int(sent[0]["cmd"]) == 1099, "kick emits 1099")
	if sent.size() == 1:
		check(sent[0]["payload"] == {"targetAccountId": 2}, "1099 payload {targetAccountId:2}")
	sent.clear()
	check(not app.request_party_kick(1) and sent.is_empty(), "cannot kick self")
	check(not app.request_party_kick(0) and sent.is_empty(), "cannot kick id 0")

	sent.clear()
	app.request_pk_mode(true)
	check(sent.size() == 1 and int(sent[0]["cmd"]) == 1071, "pk on emits 1071")
	if sent.size() == 1:
		check(sent[0]["payload"] == {"on": true}, "1071 payload {on:true}")

	# —— 1058 确认框：接受 / 拒绝 ——
	app.apply_party_invite({"fromId": 8, "fromName": "勇者·星辰"})
	await process_frame
	var party_ui: Control = app.party_ui
	check(party_ui != null and party_ui.visible, "1058 shows party UI")
	check(str(app.party_incoming.get("fromName", "")) == "勇者·星辰", "incoming stores fromName")
	var accept_btn: Button = _find_button(party_ui, "PartyAcceptBtn")
	var decline_btn: Button = _find_button(party_ui, "PartyDeclineBtn")
	check(accept_btn != null and decline_btn != null, "accept/decline buttons exist")

	sent.clear()
	if accept_btn:
		accept_btn.pressed.emit()
	check(sent.size() == 1 and int(sent[0]["cmd"]) == 1059, "accept emits 1059")
	if sent.size() == 1:
		check(sent[0]["payload"] == {"fromId": 8, "accept": true}, "1059 accept true")
	check(app.party_incoming.is_empty(), "accept clears incoming")

	app.apply_party_invite({"fromId": 8, "fromName": "勇者·星辰"})
	await process_frame
	decline_btn = _find_button(party_ui, "PartyDeclineBtn")
	sent.clear()
	if decline_btn:
		decline_btn.pressed.emit()
	check(sent.size() == 1 and int(sent[0]["cmd"]) == 1059, "decline emits 1059")
	if sent.size() == 1:
		check(sent[0]["payload"] == {"fromId": 8, "accept": false}, "1059 accept false")

	# —— 玩家菜单：组队 / 交易 / 取消 ——
	party_ui.show_player_menu(5, "路人甲")
	await process_frame
	check(party_ui.visible, "player menu visible")
	var invite_btn: Button = _find_button(party_ui, "PartyInviteBtn")
	var trade_btn: Button = _find_button(party_ui, "PartyTradeBtn")
	var cancel_btn: Button = _find_button(party_ui, "PartyCancelBtn")
	check(invite_btn != null and trade_btn != null and cancel_btn != null, "menu has 组队/交易/取消")
	sent.clear()
	var trade_cmds: Array = []
	var trade_cb := func(cmd: int, payload: Dictionary) -> void:
		trade_cmds.append({"cmd": cmd, "payload": payload.duplicate(true)})
	app.trade_command_requested.connect(trade_cb)
	if invite_btn:
		invite_btn.pressed.emit()
	check(sent.size() == 1 and int(sent[0]["cmd"]) == 1057 and sent[0]["payload"] == {"targetId": 5}, "menu 组队 sends 1057")
	party_ui.show_player_menu(5, "路人甲")
	await process_frame
	trade_btn = _find_button(party_ui, "PartyTradeBtn")
	if trade_btn:
		trade_btn.pressed.emit()
	check(trade_cmds.size() >= 1 and int(trade_cmds[trade_cmds.size() - 1]["cmd"]) == 1063, "menu 交易 sends 1063")
	party_ui.show_player_menu(5, "路人甲")
	await process_frame
	cancel_btn = _find_button(party_ui, "PartyCancelBtn")
	if cancel_btn:
		cancel_btn.pressed.emit()
	check(not party_ui.visible, "取消 closes menu")
	if app.trade_command_requested.is_connected(trade_cb):
		app.trade_command_requested.disconnect(trade_cb)

	# —— 1061 名单 + 离队 / 队长踢人 ——
	var hud: Control = load("res://scripts/ui/mu_hud.gd").new()
	root.add_child(hud)
	await process_frame
	var roster: Control = hud.get_node_or_null("PartyRoster")
	check(roster != null, "PartyRoster attached")
	check(roster != null and not roster.visible, "empty party hides roster")
	app.my_account_id = 1
	app.apply_party_sync({
		"leaderId": 1,
		"members": [
			{"accountId": 1, "name": "我", "class": 1, "level": 10, "hp": 80, "maxHp": 100, "mapId": "lorencia"},
			{"accountId": 2, "name": "勇者·星辰", "class": 2, "level": 12, "hp": 15, "maxHp": 90, "mapId": "noria"},
		],
	})
	await process_frame
	check(app.party_members.size() == 2, "1061 stores 2 members")
	check(app.party_leader_id == 1, "1061 stores leaderId")
	check(roster != null and roster.visible, "roster visible with party")
	var list_node: Node = roster.get_node_or_null("PartyRosterPanel/PartyMemberList") if roster else null
	if list_node == null and roster:
		list_node = _find_named(roster, "PartyMemberList")
	check(list_node != null and list_node.get_child_count() == 2, "member rows rendered")
	if list_node and list_node.get_child_count() >= 2:
		var row0_text := _row_label_text(list_node.get_child(0))
		var row1_text := _row_label_text(list_node.get_child(1))
		check(row0_text.contains("我") and row0_text.contains("80/100") and row0_text.contains("lorencia"), "row0 name/hp/map: " + row0_text)
		check(row1_text.contains("勇者·星辰") and row1_text.contains("noria"), "row1 name/map")
		check(row0_text.contains("Lv10") and _find_named(list_node.get_child(0), "LeaderCrown") != null, "leader mark and level")
		var normal := _find_named(list_node.get_child(0), "Health") as ProgressBar
		var hurt := _find_named(list_node.get_child(1), "Health") as ProgressBar
		check(normal != null and hurt != null and normal.get_theme_stylebox("fill").bg_color != hurt.get_theme_stylebox("fill").bg_color, "low HP uses warning fill")
	var leave_btn: Button = roster.get_node_or_null("PartyRosterPanel/LeavePartyButton") as Button if roster else null
	if leave_btn == null and roster:
		leave_btn = _find_button(roster, "LeavePartyButton")
	check(leave_btn != null and leave_btn.visible, "leave button visible")
	var kick_btn: Button = _find_button(roster, "KickPartyButton_2") if roster else null
	check(kick_btn != null and kick_btn.visible, "leader sees kick on other member")
	check(_find_button(roster, "KickPartyButton_1") == null, "no kick on self row")
	sent.clear()
	if kick_btn:
		kick_btn.pressed.emit()
	check(sent.size() == 1 and int(sent[0]["cmd"]) == 1099 and sent[0]["payload"] == {"targetAccountId": 2}, "kick button emits 1099")

	# Non-leader: kick buttons hidden.
	app.my_account_id = 2
	app.apply_party_sync({
		"leaderId": 1,
		"members": [
			{"accountId": 1, "name": "我", "class": 1, "level": 10, "hp": 80, "maxHp": 100, "mapId": "lorencia"},
			{"accountId": 2, "name": "勇者·星辰", "class": 2, "level": 12, "hp": 0, "maxHp": 90, "mapId": "noria"},
		],
	})
	await process_frame
	check(_row_label_text(list_node).contains("阵亡"), "zero HP marked dead")
	check(_find_button(roster, "KickPartyButton_1") == null and _find_button(roster, "KickPartyButton_2") == null, "non-leader sees no kick")

	app.my_account_id = 1
	sent.clear()
	if leave_btn:
		leave_btn.pressed.emit()
	check(sent.size() == 1 and int(sent[0]["cmd"]) == 1060, "leave button emits 1060")

	app.apply_party_sync({"leaderId": 0, "members": []})
	await process_frame
	check(app.party_leader_id == 0, "empty 1061 clears leaderId")
	check(roster != null and not roster.visible, "empty 1061 hides roster")

	# —— 1062 失败 toast ——
	toasts.clear()
	app.apply_party_result({"ok": false, "msg": "declined"})
	check(toasts.size() >= 1 and str(toasts[0]).contains("组队失败"), "1062 failure toast")

	# —— 1072 / PK 按钮 ——
	check(hud._top_bar != null and hud._top_bar.pk_button != null, "PK button created")
	var pk_btn: Button = hud._top_bar.pk_button
	check(pk_btn != null and pk_btn.visible, "PK button visible")
	check(pk_btn.text.contains("OFF"), "PK button starts OFF")
	sent.clear()
	pk_btn.pressed.emit()
	check(sent.is_empty(), "PK requires confirmation")
	hud.get_node("PkConfirm").secondary_btn.pressed.emit()
	await process_frame
	check(sent.is_empty(), "cancel keeps PK off")
	pk_btn.pressed.emit()
	hud.get_node("PkConfirm").confirm_btn.pressed.emit()
	check(sent.size() == 1 and int(sent[0]["cmd"]) == 1071 and sent[0]["payload"] == {"on": true}, "PK click sends 1071 on")
	app.apply_pk_state({"on": true, "count": 0, "level": 0})
	await process_frame
	check(app.pk_mode == true, "1072 sets pk_mode true")
	check(pk_btn.text.contains("ON"), "PK button shows ON")
	sent.clear()
	pk_btn.pressed.emit()
	check(sent.size() == 1 and sent[0].payload == {"on":false}, "one tap PK off")
	app.apply_pk_state({"on": true, "count": 3, "level": 1})
	await process_frame
	check(app.pk_count == 3 and app.pk_level == 1, "1072 stores count/level")
	var pk_lab: Label = hud._top_bar.pk_count_label
	check(pk_lab != null and pk_lab.text.contains("3"), "PK count label shows 3")
	app.apply_pk_state({"on": false, "count": 0, "level": 0})
	await process_frame
	check(app.pk_mode == false and pk_btn.text.contains("OFF"), "1072 off refreshes button")

	# —— player_attack_allowed（安全区外）——
	var world = load("res://scripts/game/map_world.gd").new()
	world._me = load("res://scripts/game/entity_view.gd").new()
	world._me.tile = Vector2i(10, 10) # outside lorencia safe [39,44,60,65]
	var foe = load("res://scripts/game/entity_view.gd").new()
	foe.entity_id = 30
	foe.kind = 0
	foe.tile = Vector2i(12, 10)
	foe.hp = 100
	foe.display_name = "对手"
	var mate = load("res://scripts/game/entity_view.gd").new()
	mate.entity_id = 31
	mate.kind = 0
	mate.tile = Vector2i(11, 10)
	mate.hp = 100
	mate.display_name = "队友"
	app.party_members = [{"name": "队友"}]
	app.pk_mode = false
	check(not world.player_attack_allowed(foe), "pk off blocks attack")
	app.pk_mode = true
	check(world.player_attack_allowed(foe), "pk on allows non-party outside safe")
	check(not world.player_attack_allowed(mate), "party member blocked")
	world._me.tile = Vector2i(50, 55) # spawn inside safe zone
	check(not world.player_attack_allowed(foe), "safe zone blocks even with pk")
	world.free()

	hud.queue_free()
	await process_frame
	print("party_verify: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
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

func _row_label_text(row: Node) -> String:
	if row == null:
		return ""
	if row is Label:
		return (row as Label).text
	var text := ""
	for child in row.get_children():
		text += _row_label_text(child) + " "
	return text
