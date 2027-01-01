extends SceneTree

var failures := 0
var hud
var app

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok: failures += 1

func shots(ui, tag: String, controls: Array) -> void:
	var out := OS.get_environment("JOURNEY_OUT")
	for dims in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = dims
		for i in 4: await process_frame
		await RenderingServer.frame_post_draw
		var bounds: Rect2 = ui.panel.get_global_rect()
		check(Rect2(Vector2.ZERO, dims).encloses(bounds), "%s %s fits" % [tag, dims])
		for b in controls:
			check(b.is_visible_in_tree() and b.get_global_rect().size.y >= 44 and bounds.encloses(b.get_global_rect()), b.text)
		if out:
			var image := root.get_texture().get_image()
			check(image.get_size() == dims and image.save_png(out.path_join("%s-%dx%d.png" % [tag,dims.x,dims.y])) == OK, "capture")

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	app = root.get_node("GameApp")
	app.offline = true
	app.level = 1
	app.my_entity_id = 1
	app.my_name = "初行勇士"
	app.map_id = "lorencia"
	app.my_pos = Vector2i(50,55)
	app.quest_state.apply_sync({"quests":[{"id":100}]})
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await process_frame
	hud = world._hud
	hud._ensure_hud_phase2()
	hud.open_journey()
	var ui = hud.get_node("JourneyUI")
	check(ui.handbook and app.quest_state.rewards_text(100).contains("治疗药水"), "starter pack from quest catalog")
	await shots(ui,"starter",ui.shortcuts + ui.tabs)
	app.quest_state.apply_sync({"quests":[{"id":1,"kills":[{"tplId":1,"count":3}]}]})
	check(ui.shortcuts[1].text == "任务寻路", "hunt in progress")
	app.quest_state.apply_sync({"quests":[{"id":1,"done":true}]})
	ui.shortcuts[1].pressed.emit()
	check(not ui.daily and not ui.handbook, "completed hunt routes to rewards")
	# Let the quest completion banner finish before capturing the next panel.
	await create_timer(3.0).timeout
	ui.tabs[2].pressed.emit()
	ui.shortcuts[3].pressed.emit()
	await process_frame
	var mentor = hud.get_node("MentorUI")
	var data := {"points":0,"paid":0,"cooldown":0,"level":5,"invite":"","rules":{"hours":24,"gap":30,"min":100,"below":80,"bonus":20,"capacity":3,"rewards":[{"level":50,"gold":50000,"gems":1},{"level":80,"gold":100000,"gems":2},{"level":100,"gold":200000,"gems":3}]},"rows":[]}
	app._on_frame(1137,1,data)
	check(mentor.suggest.visible and mentor.target.text.is_empty(), "opt-in match")
	data.suggestion = "苍月剑心"
	data.msg = "已填入在线师父，确认后再发起邀请"
	app._on_frame(1137,2,data)
	check(mentor.target.text == data.suggestion and mentor.invite.visible, "suggestion only prefills")
	await shots(mentor,"mentor",[mentor.suggest, mentor.invite])
	data.invite = "风行者"
	app._on_frame(1137,3,data)
	check(not mentor.suggest.visible and mentor.accept.visible, "pending invite takes priority")
	data.invite = ""
	data.level = 80
	app._on_frame(1137,4,data)
	check(not mentor.suggest.visible, "apprentice level cap")
	mentor.queue_free()
	await process_frame
	var state := {"offlineDays":3,"cooldownDays":30,"start":12345,"day":3,"level":12,"expPct":50,"daily":[],"guide":[]}
	for i in 7: state.daily.append({"gold":20000 if i == 6 else 5000+i*1000,"ready":i==2,"claimed":i==1})
	for i in 6: state.guide.append({"gold":500,"name":"目标","level":1,"claimed":false,"ready":false})
	app._on_frame(1168,0,state)
	await create_timer(0.4).timeout
	ui = hud.get_node("JourneyUI")
	check(ui.daily and ui.actions[0].disabled and not ui.actions[2].disabled, "return window and missed day")
	await shots(ui,"catchup",[ui.catch_up, ui.actions[2]])
	state.daily[2].claimed = true
	state.daily[2].ready = false
	app._on_frame(1168,1,state)
	check(ui.actions[2].disabled and ui.catch_up.visible, "claim sync keeps catch-up available")
	ui.catch_up.pressed.emit()
	await process_frame
	check(hud.has_node("DailyUI") and not hud.has_node("JourneyUI"), "daily handoff")
	print("newcomer_verify: ", "PASS" if not failures else "FAIL")
	quit(1 if failures else 0)
