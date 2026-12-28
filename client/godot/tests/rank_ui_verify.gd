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

func run() -> void:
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
