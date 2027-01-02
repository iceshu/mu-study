extends SceneTree

const OUT := "/home/hatch/workspace/mu-game-work/quiz3-g319/after"
var failures := 0

func check(ok: bool, label: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + label)
	if not ok: failures += 1

func _initialize() -> void:
	call_deferred("run")

func capture(ui, tag: String) -> void:
	for dims in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = dims
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		var bounds := Rect2(Vector2.ZERO, Vector2(dims))
		check(bounds.encloses(ui.panel.get_global_rect()), "panel fits " + str(dims))
		for b in ui.choices + [ui.action]:
			if b.visible:
				check(bounds.encloses(b.get_global_rect()) and b.get_global_rect().size.y >= 44, b.text)
		var img := root.get_texture().get_image()
		check(img.get_size() == dims and img.save_png(OUT + "/quiz_%s_%dx%d.png" % [tag,dims.x,dims.y]) == OK, "saved " + str(dims))

func run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app := root.get_node("GameApp")
	app.offline = true
	app.map_id = "lorencia"
	app.my_entity_id = 1
	app.my_name = "Preview"
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await process_frame
	await process_frame
	world._hud._ensure_hud_phase2()
	var daily = world._hud.open_daily()
	daily.panel.get_node("Quiz").pressed.emit()
	var ui = daily.get_node("QuizUI")
	check(ui.action.disabled, "offline blocks start")
	var state := {"day":"2026-03-03", "resetIn":3661, "index":1, "seconds":15, "score":0, "streak":0, "gold":500, "exp":250}
	app._dispatch_frame(1194, 1, state)
	check(ui.action.visible and not ui.action.disabled and ui.reset_in == 3661, "ready with server clock")
	await capture(ui, "ready")
	state.merge({"index":3,"text":"哪片区域以终年积雪闻名？","options":["勇者大陆","冰风谷","仙踪林","地下城"],"left":13,"score":231,"streak":2,"weekly":1298,"gold":731,"exp":481,"streakBonus":20,"msg":"答对了！第2题 +120 分  ·  基础 100 + 速答 10 + 连对 10","board":[{"rank":1,"name":"银河剑士","best":1540},{"rank":2,"name":"星夜","best":1420},{"rank":3,"name":"晨曦","best":1298},{"rank":4,"name":"银翼","best":1180},{"rank":5,"name":"远山","best":996}]}, true)
	app._dispatch_frame(1194, 2, state)
	check(ui.choices[1].text.ends_with("冰风谷") and not ui.action.visible, "server question")
	check(ui._gain_preview() == 133 and ui.state.gold == 731, "live preview excludes prior rewards")
	await capture(ui, "streak")
	ui.received = Time.get_ticks_msec() - 16000
	ui._process(0)
	check(ui.left == 0 and not ui.choices[1].disabled and ui.reset_in == 3645, "speed expires without closing question")
	check(ui._gain_preview() == 120, "speed expires but streak bonus stays")
	await capture(ui, "expired")
	ui.state.streakBonus = 25
	check(ui._gain_preview() == 125, "server bonus takes priority")
	ui.state.erase("streakBonus")
	check(ui._gain_preview() == 120, "legacy packet uses streak fallback")
	state.merge({"index":4,"resetIn":580,"streak":0,"streakBonus":0,"left":15,"text":"哪种宝石常用于强化装备？","options":["铁矿石","鱼饵","种子","祝福宝石"],"msg":"答错了！第3题选了 A  ·  正解 B 冰风谷  ·  连对清零"}, true)
	app._dispatch_frame(1194, 3, state)
	check(ui.left == 15 and ui.state.streak == 0, "next question after miss")
	check(ui._gain_preview() == 115 and ui._reset_hint().contains("答完并领奖"), "miss resets bonus; midnight warning")
	await capture(ui, "miss")
	state.erase("options")
	state.erase("text")
	state.merge({"index":6,"correct":3,"left":0,"resetIn":540,"streak":1,"score":340,"weekly":1407,"gold":840,"exp":590,"msg":"答对了！第5题 +109 分  ·  基础 100 + 速答 9 + 连对 0"}, true)
	app._dispatch_frame(1194, 4, state)
	check(ui.action.visible and not ui.action.disabled and ui.action.text == "领取奖励", "claim available")
	check(ui._gain_preview() == 0 and ui._reset_hint().contains("逾期失效"), "final rewards and deadline")
	await capture(ui, "claim")
	state.claimed = true
	state.msg = "奖励已领取"
	app._dispatch_frame(1194, 5, state)
	check(ui.action.disabled and ui._reset_hint().contains("明日"), "claim locked until tomorrow")
	await capture(ui, "claimed")
	ui.received = Time.get_ticks_msec() - 541000
	ui._process(0)
	ui._process(0)
	check(ui.reset_in == -1 and ui.action.disabled, "midnight requests fresh info (offline)")
	ui.queue_free()
	await process_frame
	check(daily.panel.visible, "return to daily")
	print("quiz_verify: ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
