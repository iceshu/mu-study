extends SceneTree
var failures := 0
var app: Node
var commands: Array = []
func _initialize() -> void:
	call_deferred("run")
func check(ok: bool, text: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + text)
	if not ok: failures += 1
func frame(cmd: int, p: Dictionary) -> void:
	app._on_frame(cmd, 0, p)
func offer(locked: bool, items: Array, gold: int) -> Dictionary:
	return {"items": items, "gold": gold, "locked": locked}
func snapshot(mine: Dictionary, theirs: Dictionary) -> void:
	frame(1069, {"open": true, "partnerId": 2, "partnerName": "勇者·星辰", "mine": mine, "theirs": theirs})
func run() -> void:
	app = root.get_node("GameApp")
	app.offline = true
	# A connection failure before login must not open the autoloaded trade overlay.
	app.trade_state.reset()
	app._on_disconnected()
	check(not app.trade_ui.visible and not app.trade_state.result_visible, "pre-login disconnect leaves trade panel hidden")
	app.trade_command_requested.connect(func(cmd: int, payload: Dictionary) -> void: commands.append([cmd, payload]))
	var server := FileAccess.get_file_as_string("res://../../server/internal/proto/msg.go")
	var client := FileAccess.get_file_as_string("res://scripts/net/proto.gd")
	var pairs := [["C2S", "Request"], ["S2C", "Request"], ["C2S", "Reply"], ["C2S", "Offer"], ["C2S", "Lock"], ["C2S", "Cancel"], ["S2C", "State"], ["S2C", "Result"]]
	for i in range(pairs.size()):
		var pair: Array = pairs[i]
		var re := RegEx.new()
		re.compile("Cmd" + pair[0] + "Trade" + pair[1] + "\\s+uint16\\s*=\\s*(\\d+)")
		var hit := re.search(server)
		check(hit != null and int(hit.get_string(1)) == 1063 + i and client.contains("const " + pair[0] + "_TRADE_" + pair[1].to_upper() + " := " + str(1063 + i)), "protocol exact " + pair[1])
	var a := [{"slot": 0, "tplId": 1, "count": 1, "lvl": 3, "exc": [1, 2]}]
	var b := [{"slot": 1, "tplId": 101, "count": 12, "lvl": 0, "exc": []}]
	app.inventory.apply_sync({"gold": 12500, "slots": a + b})
	var before: Dictionary = app.inventory.bag.duplicate(true)
	frame(1064, {"fromId": 2, "fromName": "勇者·星辰"})
	app.send_trade_reply(false)
	check(commands.back() == [1065, {"fromId": 2, "accept": false}] and app.trade_state.incoming.is_empty(), "decline sends exact reply and dismisses")
	frame(1064, {"fromId": 2, "fromName": "勇者·星辰"})
	app._tick_trade(21)
	check(app.trade_state.incoming.is_empty() and commands.back()[1].accept == false, "ignored request expires and declines")
	app.send_trade_request(2)
	check(commands.back() == [1063, {"targetId": 2}], "entity request payload")
	snapshot(offer(false, a, 300), offer(true, b, 500))
	app.send_trade_offer([0], 300)
	check(commands.back() == [1066, {"slots": [0], "gold": 300}], "whole offer slots plus gold")
	var re := RegEx.new()
	re.compile('(?s)type TradeOfferReq struct \\{(.*?)\\}')
	var tags := RegEx.new()
	tags.compile('json:"([^"]+)"')
	var keys: Array = []
	for tag in tags.search_all(re.search(server).get_string(1)): keys.append(tag.get_string(1))
	check(keys == ["slots", "gold"], "server offer JSON tags exactly match payload")
	check(app.trade_state.theirs.locked, "sending does not optimistically unlock")
	snapshot(offer(false, a, 300), offer(false, b, 500))
	check(not app.trade_state.mine.locked and not app.trade_state.theirs.locked, "authoritative offer update unlocks both")
	app.trade_ui._close()
	check(app.trade_ui.visible and app.trade_state.open, "X cannot dismiss or cancel live trade")
	check(app.trade_ui.panel.size.x <= app.trade_ui.size.x and app.trade_ui.panel.size.y <= app.trade_ui.size.y, "panel fits viewport")
	app.send_trade_lock()
	check(commands.back() == [1067, {}] and not app.trade_state.mine.locked, "lock waits for server")
	snapshot(offer(true, a, 300), offer(false, b, 500))
	check(app.trade_state.open, "one lock keeps window open")
	frame(1070, {"ok": false, "msg": "bad slot"})
	check(app.trade_state.open, "1070 command refusal must not close live trade")
	app.send_trade_cancel()
	check(commands.back() == [1068, {}] and app.trade_state.open, "cancel waits for authoritative close")
	frame(1069, {"open": false})
	frame(1070, {"ok": false, "msg": "cancelled"})
	check(not app.trade_state.open and app.trade_state.result_visible, "cancel closes and displays reason")
	snapshot(offer(true, a, 300), offer(false, b, 500))
	# Server sends no both-locked state: second lock runs exchange then close/result.
	frame(1069, {"open": false})
	frame(1070, {"ok": true, "msg": "ok"})
	check(not app.trade_state.open and app.trade_state.message.contains("交易完成"), "second lock completes via close then result")
	check(app.inventory.bag == before and app.inventory.gold == 12500, "all request/offer/lock/result/cancel paths leave bag and gold unchanged")
	check(app.trade_state.mine.items == a, "receipt retains exact final offers")
	app.trade_ui.show_player_menu(2, "勇者·星辰")
	check(app.trade_ui.visible and app.trade_ui.target_id == 2, "player entity menu available")
	if OS.get_cmdline_user_args().has("--screenshots"):
		for resolution in [Vector2i(1280, 720), Vector2i(844, 390)]:
			root.content_scale_size = resolution
			root.size = resolution
			await process_frame
			var suffix := "%dx%d" % [resolution.x, resolution.y]
			frame(1064, {"fromId": 2, "fromName": "勇者·星辰"})
			await capture("incoming_" + suffix)
			app.send_trade_reply(true)
			snapshot(offer(false, a, 300), offer(true, b, 500))
			await capture("offers_locked_" + suffix)
			frame(1069, {"open": false})
			frame(1070, {"ok": true, "msg": "ok"})
			await capture("completed_" + suffix)
	frame(1026, {"gold": 12700, "slots": b})
	check(app.inventory.gold == 12700 and app.inventory.bag.size() == 1, "only inventory sync delivers authoritative items/gold")
	snapshot(offer(true, a, 300), offer(false, b, 500))
	app._on_disconnected()
	check(not app.trade_state.open and app.trade_state.result_visible and app.trade_ui.visible and app.trade_state.incoming.is_empty(), "mid-trade disconnect shows result and clears trade")
	frame(1064, {"fromId": 2, "fromName": "勇者·星辰"})
	# enter_offline() is gated on static data (preload_login_verify asserts the gate);
	# in the real client the login entry is disabled until tables load, so a new
	# session only ever starts with data ready. Load it like quest_verify does.
	app.static_data.start()
	while not app.static_data.is_ready:
		await process_frame
	app.enter_offline()
	check(not app.trade_state.open and app.trade_state.incoming.is_empty(), "new session resets pending trades")
	print("TRADE_VERIFY %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)
func capture(name: String) -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("/home/hatch/workspace/verification/trade/" + name + ".png")
