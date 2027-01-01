extends SceneTree

## G10: RankUI renders S2C_RankResult 1081 payloads (ties, empty, failure)
## and mu_hud.open_rank() opens the panel. Offline frame-injection style,
## like npc_dialog_online_verify.gd — no live server needed. Server-side
## snapshot-vs-DB is covered by TestRankSnapshotFromStoreMatchesDB.

var failures := 0

func check(ok: bool, message: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", message])
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func _row_texts(ui, index: int) -> Array:
	# Each row is a themed PanelContainer wrapping the five-column HBox.
	if index >= ui.rows.get_child_count():
		return []
	var card = ui.rows.get_child(index)
	if not card is PanelContainer or card.get_child_count() != 1 or not card.get_child(0) is HBoxContainer:
		return []
	var out: Array = []
	for c in card.get_child(0).get_children():
		if not c is Label:
			return []
		out.append(c.text)
	return out

func capture(ui, board: String) -> void:
	for size in [Vector2i(1280, 720), Vector2i(844, 390)]:
		root.size = size
		for i in 6:
			await process_frame
		check(root.get_visible_rect().encloses(ui.panel.get_global_rect()) and ui.panel.get_global_rect().encloses(ui.footer.get_global_rect()), "%s pinned inside %s" % [board, size])
		check(ui.scroll.size.y >= 120 and ui.footer.position.y >= ui.scroll.position.y + ui.scroll.size.y, "scroll has room above pinned rank")
		var dir := OS.get_environment("RANK_SHOTS")
		if dir != "" and DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			check(root.get_texture().get_image().save_png(dir + "/%s_%dx%d.png" % [board,size.x,size.y]) == OK, "screenshot")

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app := root.get_node("GameApp")
	app.offline = true
	app.my_name = "Bob"
	var ui = load("res://scripts/ui/rank_ui.gd").new()
	root.add_child(ui)
	await process_frame
	# _ready() requests once while offline; status becomes 未连接服务器.
	check(ui.status.text == "未连接服务器", "offline request shows not-connected")
	var payload := {
		"ok": true,
		"updated": 1794100000000,
		"entries": [
			{"rank": 1, "name": "Alice", "power": 4281.0, "level": 50, "exp": 9000, "class": 1},
			{"rank": 1, "name": "Bob", "level": 50, "exp": 9000, "class": 2},
			{"rank": 3, "name": "Carol", "level": 48, "exp": 8000, "class": 3},
		],
	}
	ui._on_rank_result(payload)
	check(ui.rows.get_child_count() == 3, "three rows rendered")
	var r0 := _row_texts(ui, 0)
	check(r0 == ["1", "Alice", "50", "9000", ServerRules.class_name_of(1), "4281"], "row 0 rank/name/level/exp/class/power")
	var r1 := _row_texts(ui, 1)
	check(r1 == ["1", "Bob", "50", "9000", ServerRules.class_name_of(2), "—"], "tie shares rank 1; legacy power unknown")
	var r2 := _row_texts(ui, 2)
	check(r2 == ["3", "Carol", "48", "8000", ServerRules.class_name_of(3), "—"], "next distinct score skips to rank 3")
	check(ui.status.text.contains("共 3 名"), "status shows count 3")
	check(ui.footer.visible and ui.footer.get_child_count() == 1, "self has a pinned card outside the scroll")
	var pinned = ui.footer.get_child(0).get_child(0)
	check(pinned.get_child(0).text == "1" and pinned.get_child(1).text == "Bob", "pinned card preserves shared rank")
	await process_frame
	await process_frame
	var job_cell = pinned.get_child(4)
	var portrait = job_cell.get_child(0)
	check(portrait is TextureRect and job_cell.get_global_rect().encloses(portrait.get_global_rect()), "class portrait fits pinned row")
	app.my_name = "Absent"
	ui._on_rank_result(payload)
	check(ui.footer.get_child_count() == 1 and ui.footer.get_child(0) is Label, "missing self clears pinned score without inventing a rank")
	# Empty board.
	ui._on_rank_result({"ok": true, "updated": 0, "entries": []})
	check(ui.rows.get_child_count() == 1 and ui.rows.get_child(0) is Label and ui.rows.get_child(0).text == "暂无上榜角色", "empty board shows placeholder")
	check(not ui.footer.visible and ui.footer.get_child_count() == 0, "empty board clears footer")
	# Failure keeps message.
	ui._on_rank_result({"ok": false, "msg": "test fail"})
	check(ui.status.text == "test fail", "failure shows server message")
	app.my_name = "月光精灵"
	var names := ["星辰剑圣", "冰雪风暴", "暗夜行者", "风之旅人", "晴空", "燃烧的远征", "飞羽", "苍穹", "暮色之城", "龙骑士", "雪落无声", "永恒之翼", "天际", "月光精灵"]
	var entries := []
	for i in names.size():
		entries.append({"rank": i+1, "name": names[i], "class": 1+i%3, "level": 385-i*3, "rebirth": 3, "exp": 982340-i*234, "power": 90654-i*1200})
	payload.merge({"entries": entries, "arena": [{"rank":1, "name":"星辰剑圣", "points":2112}], "tower": [{"rank":1, "name":"冰雪风暴", "best":99}], "serverNow": 1800000000, "hallGold":100000, "hall":[{"until":1800216000}]}, true)
	app.rank_result.emit(payload)
	check(ui.reward.text.contains("100000") and ui.countdown.text.contains("2天"), "weekly prize and server deadline")
	await capture(ui, "rank")
	ui.scroll.scroll_vertical = 500
	await process_frame
	check(ui.scroll.scroll_vertical > 0 and ui.footer.get_child(0).get_child(0).get_child(0).text == "14", "rank remains pinned while scrolling")
	ui.tower_tab.pressed.emit()
	check(_row_texts(ui, 0)[3] == "99 层" and ui.footer.get_child(0) is Label, "tower resets pinned rank")
	ui.arena_tab.pressed.emit()
	check(_row_texts(ui, 0)[3] == "2112" and ui.rule.text.contains("总积分"), "arena total distinct from month")
	ui.season_tab.pressed.emit()
	var season := {"month":"2027-01", "serverNow":1800000000, "until":1800400000, "gold":[300000,200000,100000], "top":[{"name":"星辰剑圣","points":458},{"name":"冰雪风暴","points":401},{"name":"暗夜行者","points":355}], "me":{"rank":14,"points":250}}
	app.arena_season_changed.emit(season)
	app.rank_result.emit(payload)
	check(ui.countdown.text.contains("4天") and _row_texts(ui, 2)[3] == "100000", "month deadline and award survive late snapshot")
	check(ui.footer.get_child(0).get_child(0).get_child(3).text.contains("106"), "personal gap to beat third")
	await capture(ui, "season")
	ui.season_received -= 400001000
	ui._update_clock()
	check(ui.countdown.text.contains("刷新"), "expired season prompts refresh")
	ui.level_tab.pressed.emit()
	app.arena_season_changed.emit(season)
	check(_row_texts(ui, 0)[3] == "982340", "late arena reply cannot overwrite level board")
	ui.queue_free()
	# Menu wiring: open_rank adds the panel to the HUD.
	var hud = load("res://scripts/ui/mu_hud.gd").new()
	root.add_child(hud)
	await process_frame
	hud.open_rank()
	check(hud.get_node_or_null("RankUI") != null, "open_rank adds RankUI panel")
	hud.queue_free()
	await process_frame
	print("rank_ui_verify: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)
