extends SceneTree
var failures := 0
var app: Node

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, text: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + text)
	if not ok: failures += 1

func run() -> void:
	app = root.get_node("GameApp")
	app.offline = true
	app.level = 10
	var server := FileAccess.get_file_as_string("res://../../server/internal/proto/msg.go")
	var client := FileAccess.get_file_as_string("res://scripts/net/proto.gd")
	for pair in [["CmdC2SQuestAccept", "C2S_QUEST_ACCEPT"], ["CmdC2SQuestComplete", "C2S_QUEST_COMPLETE"], ["CmdS2CQuestSync", "S2C_QUEST_SYNC"], ["CmdS2CQuestResult", "S2C_QUEST_RESULT"]]:
		var a := RegEx.new()
		a.compile(pair[0] + "\\s+uint16\\s*=\\s*(\\d+)")
		var b := RegEx.new()
		b.compile("const " + pair[1] + "\\s*:=\\s*(\\d+)")
		check(a.search(server).get_string(1) == b.search(client).get_string(1), pair[0] + " matches Go")
	var request := RegEx.new()
	request.compile('(?s)type QuestIDReq struct \\{(.*?)\\}')
	var tags := RegEx.new()
	tags.compile('json:"([^"]+)"')
	var fields := tags.search_all(request.search(server).get_string(1))
	check(fields.size() == 1 and fields[0].get_string(1) == "questId" and app.quest_id_payload(2) == {"questId": 2}, "accept/complete exact QuestIDReq integer shape")
	app._on_frame(Proto.S2C_QUEST_SYNC, 0, {"quests": [{"id": 1, "kills": [{"tplId": 1, "count": 3}], "done": false}, {"id": 2, "kills": [{"tplId": 3, "count": 8}], "done": true}]})
	check(app.quest_state.progress(1, 1) == 3 and app.quest_state.is_finished(2), "authoritative progress + finished parsing")
	check(app.quest_state.tracker_text() == "南门的蜘蛛  3/10", "tracker a/b")
	check(not app.send_quest_complete(1), "incomplete completion blocked")
	var ui = load("res://scripts/ui/quest_ui.gd").new()
	root.add_child(ui)
	app.quest_state.set_npc_quests([1, 2, 3])
	ui.open_quest(1)
	check(ui.action.disabled and ui.message.text == "击杀目标尚未达成", "disabled completion explains why")
	app._on_frame(Proto.S2C_QUEST_RESULT, 0, {"ok": false, "msg": "bag_full", "questId": 1})
	check(ui.message.text.contains("bag_full") and app.quest_state.progress(1, 1) == 3, "reward-fits failure surfaces server message; no optimistic mutations")
	app._on_frame(Proto.S2C_QUEST_SYNC, 0, {"quests": [{"id": 1, "kills": [{"tplId": 1, "count": 10}], "done": false}]})
	check(not ui.action.disabled and app.quest_state.complete_reason(1).is_empty() and not app.quest_state.quests.has(2), "ready differs from turned-in; full sync replaces list; UI live")
	# Guide quests (G13): progress comes from prog[], not kills[].
	app._on_frame(Proto.S2C_QUEST_SYNC, 0, {"quests": [
		{"id": 100, "kills": [], "prog": [{"type": "move", "count": 1}], "done": false},
		{"id": 101, "kills": [], "prog": [{"type": "attack", "count": 0}], "done": false},
	]})
	check(app.quest_state.total(100) == Vector2i(1, 1), "guide move total complete")
	check(app.quest_state.status_text(100) == "可交", "guide move ready to turn in")
	var move_text: String = app.quest_state.objectives_text(100)
	check(move_text.contains("移动") and not move_text.contains("击杀"), "guide objectives use verb, not kill")
	check(app.quest_state.total(101) == Vector2i(0, 1), "guide attack total incomplete")
	check(app.quest_state.complete_reason(101) == "目标尚未达成", "guide incomplete reason avoids kill wording")
	# Kill path still works after guide sync replaced the list.
	app._on_frame(Proto.S2C_QUEST_SYNC, 0, {"quests": [{"id": 1, "kills": [{"tplId": 1, "count": 3}], "done": false}]})
	check(app.quest_state.progress(1, 1) == 3 and app.quest_state.total(1) == Vector2i(3, 10), "kill progress unaffected by guide logic")
	# O7: rewards_text hides zero exp/gold (guide quests often have gold only).
	var guide_reward: String = app.quest_state.rewards_text(100)
	check(not guide_reward.contains("经验 0"), "guide rewards omit 经验 0")
	check(not guide_reward.contains("金币 0"), "guide rewards omit 金币 0")
	# d705f52 raised guide quest 100 gold 50 -> 100 (server configs/quests.yaml
	# agrees: gold 100); the old "金币 50" expectation is stale, not a code bug.
	check(guide_reward.contains("金币 100"), "guide rewards show non-zero gold")
	var kill_reward: String = app.quest_state.rewards_text(1)
	check(kill_reward.contains("经验 2") and kill_reward.contains("金币 50"), "kill rewards keep non-zero exp+gold")
	check(not kill_reward.contains("经验 0"), "kill rewards never show 经验 0")
	app.map_id = "lorencia"
	app.my_pos = Vector2i(50, 59)
	app.quest_state.apply_sync({"quests":[{"id":1}, {"id":100}, {"id":9999}]})
	ui.open_quest()
	check(app.quest_state.tracked_id() == 100 and ui.selected == 100 and ui.rows.get_child(1).get_meta("quest_id") == 100, "nearest guide before distant kill and missing target")
	app.my_pos = Vector2i(50, 67)
	ui.open_quest()
	check(app.quest_state.tracked_id() == 1 and ui.selected == 1 and ui._location.text.contains("(50, 68) · 1 格"), "movement reranks prefetched rows and updates destination")
	check(ui._reward.get_child_count() == 3 and ui._reward_title.text.contains("预览"), "exp, gold and item preview")
	var wallet: int = app.inventory.gold
	app.inventory.gold = 300
	app.inventory.changed.emit()
	check(ui._balance.text.contains("300 → 350") and ui._balance.text.contains("背包空位"), "reward forecast follows inventory sync")
	app.inventory.gold = wallet
	app.quest_state.apply_sync({"quests":[{"id":200}]})
	ui.open_quest(200)
	check(ui._chain.text.contains("勇者大陆的毒牛怪") and ui._chain.text.contains("等级 6"), "regional chain previews next requirement")
	app.quest_state.apply_sync({"quests":[{"id":200,"done":true},{"id":201}]})
	check(ui._chain.text.contains("进行中") and not ui._balance.visible and not ui.action.visible, "turned-in quest shows successor progress without a second payout")
	ui.open_quest(108)
	check(ui._chain.text.contains("最后一环") and ui._reward_title.text.contains("自动结算"), "guide finale and automatic settlement")
	ui.queue_free()
	await process_frame
	var turns := []
	app.quest_state.turned_in.connect(func(id): turns.append(id))
	app.quest_state.apply_sync({"quests": [{"id":1}, {"id":2}]})
	app.quest_state.focus(2)
	check(app.quest_state.tracked_id() == 2, "journal focus overrides list order")
	for i in 2: app.quest_state.apply_sync({"quests": [{"id":1}, {"id":2,"done":true}]})
	check(turns == [2] and app.quest_state.tracked_id() == 1, "one celebration and focus clears on turn-in")
	await verify_x7_quest_navigation()
	if OS.get_cmdline_user_args().has("--screenshots"):
		await screenshots()
	print("quest_verify failures=%d" % failures)
	quit(1 if failures else 0)

## X7: config-driven destinations for kill + G13 guide chain; empty target must not crash.
func verify_x7_quest_navigation() -> void:
	check(ServerRules.NPC_LOCATIONS.has(3), "catalog npcLocations includes quest NPC 3")
	check(ServerRules.MONSTER_SPAWNS.has(1) and ServerRules.MONSTER_SPAWNS.has(3) and ServerRules.MONSTER_SPAWNS.has(5), "catalog monsterSpawns covers kill quest tpl")
	var adventure = load("res://scripts/game/auto_adventure.gd").new(Node.new())
	# Kill incomplete → spawn tile from catalog.
	app.quest_state.apply_sync({"quests": [{"id": 1, "kills": [{"tplId": 1, "count": 3}], "done": false}]})
	var goal: Dictionary = adventure.quest_destination()
	check(goal.get("map") == "lorencia" and goal.get("tile") == Vector2i(50, 68), "kill quest uses monsterSpawns")
	app.quest_state.apply_sync({"quests": [{"id": 1, "kills": [{"tplId": 1, "count": 10}], "done": false}]})
	goal = adventure.quest_destination()
	check(goal.is_empty() and app.quest_state.remote_ready(1), "complete kill quest can turn in here")
	var progress := []
	app.quest_state.advanced.connect(func(id, text): progress.append([id, text]))
	app.quest_state.apply_sync({"quests":[{"id":103}]})
	app.quest_state.apply_sync({"quests":[{"id":103},{"id":200}]})
	check(app.quest_state.tracked_id() == 200, "new hunt automatically tracked")
	for i in 2:
		app.quest_state.apply_sync({"quests":[{"id":103,"prog":[{"type":"pickup","count":1}],"done":true},{"id":200,"kills":[{"tplId":2,"count":1}]}]})
	check(progress.size() == 2 and progress[0][1].contains("1/1") and progress[1][1].contains("1/14"), "pickup and kill advance once including auto-completion")
	app.quest_state.apply_sync({"quests":[{"id":200,"done":true},{"id":201},{"id":1}]})
	check(app.quest_state.tracked_id() == 201, "follow chain over incidental task")
	check(app.quest_state.travel_reward(203).contains("仙踪林"), "route reward comes from catalog")
	var expected := {
		100: Vector2i(50, 60),
		101: Vector2i(50, 68),
		102: Vector2i(50, 68),
		103: Vector2i(50, 68),
		104: Vector2i(56, 48),
		105: Vector2i(50, 53),
		106: Vector2i(56, 48),
		107: Vector2i(53, 63),
		108: Vector2i(57, 54),
	}
	for qid in expected:
		var def: Dictionary = ServerRules.QUESTS.get(str(qid), {})
		check(def.has("target") and str(def.target.get("map", "")) == "lorencia", "guide %d has catalog target" % qid)
		app.quest_state.apply_sync({"quests": [{"id": qid, "kills": [], "prog": [], "done": false}]})
		goal = adventure.quest_destination()
		check(goal.get("map") == "lorencia" and goal.get("tile") == expected[qid], "guide %d destination %s" % [qid, goal.get("tile")])
		# Objectives met → fall back to turn-in NPC.
		var obj_type := str(def.get("objectives", [{}])[0].get("type", ""))
		app.quest_state.apply_sync({"quests": [{"id": qid, "kills": [], "prog": [{"type": obj_type, "count": 1}], "done": false}]})
		goal = adventure.quest_destination()
		check(goal.get("tile") == Vector2i(50, 53) and int(goal.get("npc", 0)) == 3, "guide %d turn-in goes to NPC" % qid)
	# No coordinates available: empty destination, no crash.
	app.quest_state.apply_sync({"quests": [{"id": 9999, "kills": [], "done": false}]})
	goal = adventure.quest_destination()
	check(goal.is_empty(), "missing definition yields empty destination")
	check(not adventure.navigate_quest(), "navigate_quest false when no destination")
	# Screenshots need a real window (xvfb); skip under --headless.
	if not DisplayServer.get_name().contains("headless"):
		await capture_x7_nav_screenshots()

func capture_x7_nav_screenshots() -> void:
	var directory := OS.get_environment("HOME") + "/workspace/verification/ux-gap/x7/"
	DirAccess.make_dir_recursive_absolute(directory)
	app.map_id = "lorencia"
	app.my_entity_id = 1
	app.level = 5
	app.my_pos = Vector2i(50, 55)
	app.hp = 100
	app.max_hp = 100
	app.static_data.start()
	while not StaticGameData.is_ready:
		await process_frame
	app.quest_state.apply_sync({"quests": [{"id": 101, "kills": [], "prog": [], "done": false}]})
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	await process_frame
	await process_frame
	if world._controller:
		world._controller.set_physics_process(false)
	world._me.set_tile_instant(50, 55)
	world._me._attack_remaining = 0.0
	world._portal_cooldown = 9999.0
	var auto = world._adventure
	check(auto.navigate_quest(), "x7 screenshot navigate_quest starts")
	for _i in range(120):
		auto._advance_navigation()
		if not auto.navigation_path.is_empty():
			break
		await process_frame
	check(not auto.navigation_path.is_empty(), "x7 screenshot route path present")
	check(auto.navigation_goal.get("tile") == Vector2i(50, 68), "x7 screenshot goal is guide 101 target")
	var hud = world._hud
	if hud:
		var guide = hud._top_bar.guide
		guide.sample(world, world.PVP_SAFE.lorencia)
		check(guide.quest == Vector2i(50, 68) and guide.goal == guide.quest, "radar uses the catalog target and live destination")
		check(guide.route_text.contains("寻路中") and guide.route_text.contains("攻击"), "tracker identifies active quest path and guide action")
		check(guide.terrain != null and not guide.path.is_empty(), "radar relief and route available")
		check(is_equal_approx(guide.bearing.length(), 1.0), "off-screen quest has a normalized screen direction")
		var terrain = guide.terrain
		guide.sample(world, world.PVP_SAFE.lorencia)
		check(terrain == guide.terrain, "radar reuses baked terrain")
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
	for dimensions in [Vector2i(1280, 720), Vector2i(844, 390)]:
		root.size = dimensions
		root.content_scale_size = dimensions
		if hud and hud.get("_test_vp") != null:
			hud._test_vp = Vector2(dimensions)
		if hud:
			hud._layout_touch_ui()
			if hud._panel != "map": hud.open_map()
			hud._panel_layer.queue_redraw()
			hud.queue_redraw()
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		var path := directory + "quest_nav_route_%dx%d.png" % [dimensions.x, dimensions.y]
		check(root.get_texture().get_image().save_png(path) == OK, path)
	var out := OS.get_environment("QUEST_OUT")
	if hud and not out.is_empty():
		hud.close_panel()
		world.set_process(false)
		world.set_physics_process(false)
		world._me.set_tile_instant(50, 55)
		for dims in [Vector2i(1280,720), Vector2i(844,390)]:
			root.size = dims
			root.content_scale_size = dims
			hud._test_vp = Vector2(dims)
			hud._layout_touch_ui()
			await process_frame
			var guide = hud._top_bar.guide
			guide.sample(world, world.PVP_SAFE.lorencia)
			check(guide.pins.get(Vector2i(50,53)) == "!" and guide.trail.size() >= 2, "giver and projected route")
			hud.queue_redraw()
			await capture(out.path_join("guide_%d.png" % dims.x))
		app.my_pos = Vector2i(50, 55)
		auto.set_enabled(false)
		for dims in [Vector2i(1280,720), Vector2i(844,390)]:
			root.size = dims
			root.content_scale_size = dims
			hud._test_vp = Vector2(dims)
			hud._tracker_tab = "quest"
			hud._layout_touch_ui()
			app.quest_state.apply_sync({"quests":[{"id":1}]})
			await process_frame
			for count in [4,10]:
				app.quest_state.apply_sync({"quests":[{"id":1,"kills":[{"tplId":1,"count":count}]}]})
				hud._top_bar.set_minimap_entities([])
				var guide = hud._top_bar.guide
				check(guide.arrow_dir.is_normalized() if count == 4 else guide.arrow_dir == Vector2.ZERO and guide.route_text.contains("原地"), "bearing switches to remote claim")
				hud.queue_redraw()
				await capture(out.path_join("hunt_%d_%d.png" % [dims.x,count]))
		app.quest_state.apply_sync({"quests":[{"id":1,"kills":[{"tplId":1,"count":3}]}, {"id":100}]})
		var journal = load("res://scripts/ui/quest_ui.gd").new()
		hud.add_child(journal)
		journal.open_quest(1)
		for dims in [Vector2i(1280,720), Vector2i(844,390)]:
			root.size = dims
			root.content_scale_size = dims
			hud._test_vp = Vector2(dims)
			hud._layout_touch_ui()
			journal.open_quest(1)
			await capture(out.path_join("journal_%d.png" % dims.x))
			journal.open_quest(100)
			await capture(out.path_join("chain_%d.png" % dims.x))
		journal.queue_free()
		await process_frame
		app.quest_state.apply_sync({"quests":[{"id":1,"done":true}]})
		await create_timer(0.35).timeout
		await capture(out.path_join("reward_844.png"))
	world.queue_free()
	await process_frame

func capture(path: String) -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(path) == OK, path)

func screenshots() -> void:
	var directory := OS.get_environment("HOME") + "/workspace/verification/quest/"
	DirAccess.make_dir_recursive_absolute(directory)
	app.enter_offline()
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	await process_frame
	var hud = world.find_child("MuHUD", true, false)
	if hud == null:
		hud = load("res://scripts/ui/mu_hud.gd").new()
		world.add_child(hud)
		hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	app.quest_state.apply_sync({"quests": [{"id": 1, "kills": [{"tplId": 1, "count": 3}], "done": false}, {"id": 2, "kills": [{"tplId": 3, "count": 8}], "done": true}]})
	for dimensions in [Vector2i(1280, 720), Vector2i(844, 390)]:
		root.size = dimensions
		root.content_scale_size = dimensions
		var suffix := "%dx%d.png" % [dimensions.x, dimensions.y]
		await capture(directory + "tracker_" + suffix)
		hud.show_npc_dialog(3, "任务使者")
		hud._npc_pending_seq = 77
		hud._npc_pending_id = 3
		hud._on_npc_frame(1033, 77, {"ok": true, "npcId": 3, "questIds": [3], "kind": "quest", "text": ["勇士，村外的威胁需要你的帮助。"]})
		check(hud.dialog_actions.get_child_count() == 1 and hud.dialog_actions.get_child(0).text.contains("任务"), "NPC quest action")
		var tracker_rect := Rect2(hud.quest_tracker.position, hud.quest_tracker.size)
		check(not tracker_rect.intersects(hud._vitals_block_rect(Vector2(dimensions))) and not tracker_rect.intersects(hud._minimap_rect(Vector2(dimensions))) and not tracker_rect.intersects(hud._skill_cluster_rect(Vector2(dimensions))), "tracker clear of HUD at " + suffix)
		await capture(directory + "npc_" + suffix)
		hud.close_panel()
		var panel = load("res://scripts/ui/quest_ui.gd").new()
		hud.add_child(panel)
		panel.open_quest(1)
		await capture(directory + "panel_" + suffix)
		panel.open_quest(2)
		panel.rows.get_parent().scroll_vertical = 9999
		await capture(directory + "finished_" + suffix)
		panel.queue_free()
		await process_frame
