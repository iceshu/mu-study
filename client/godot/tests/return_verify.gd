extends "res://tests/newcomer_verify.gd"

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	app = root.get_node("GameApp")
	app.offline = true
	app.level = 12
	app.my_entity_id = 1
	app.my_name = "归来的勇士"
	app.map_id = "lorencia"
	app.my_pos = Vector2i(50,55)
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await process_frame
	hud = world._hud
	hud._ensure_hud_phase2()
	var state := {"offlineDays":3,"cooldownDays":30,"start":int(Time.get_unix_time_from_system())-180000,"day":3,"level":12,"expPct":50,"daily":[],"guide":[]}
	for i in 7:
		state.daily.append({"gold":20000 if i == 6 else 5000+i*1000,"ready":i==2,"claimed":i==1})
	for i in 6:
		state.guide.append({"gold":500,"name":["击败一只怪物","穿戴一件装备","学习职业技能","查看战盟信息","浏览交易行","通关万魔塔一层"][i],"level":[1,3,5,10,20,30][i],"claimed":i==0,"ready":i==2})
	var week := {"day":4,"claimable":true,"rows":[]}
	for i in 36:
		var day := 1 + i / 4 if i < 28 else mini(7, i - 27)
		var goal := 7 if i == 35 else (4 if i >= 28 or i % 4 == 3 else 1)
		var count := goal if i <= 13 or i in [28,29,30] else 0
		if i in [15,35]: count = 3
		if i == 31: count = 1
		week.rows.append({
			"id":i+1, "day":day, "goal":goal, "count":count,
			"name":["击败一名首领","竞技场获得首胜","交易行购买一次","累计签到 4 天"][i%4],
			"ready":i==13, "claimed":i<13 or i in [28,29,30],
			"gold":50000 if i == 35 else (3000 if i >= 28 else 2000),
			"gems":5 if i == 35 else 1, "title":"七曜先锋"})
	app._on_frame(1149,0,week)
	app._on_frame(1168,0,state)
	await create_timer(0.5).timeout
	var ui = hud.get_node("JourneyUI")
	check(ui.daily and ui.actions[0].text == "已错过" and ui.actions[3].text == "明日开放", "return window")
	check(ui._gift_progress(state) == "已领 1 / 7   ·   错过 1 天", "only past windows count as missed")
	check(ui._gift_preview(state).contains("今日可领 7000") and ui._gift_preview(state).contains("明日 8000"), "current and next reward")
	await shots(ui,"return",ui.tabs + ui.actions + [ui.catch_up, ui.preview])
	ui.preview.pressed.emit()
	check(ui.actions[4].text == "差 8 级" and ui.actions[2].text == "领取", "level gap and claim hint")
	await shots(ui,"guide",ui.tabs + ui.actions.slice(0,6))
	ui.tabs[3].pressed.emit()
	check(ui.route and ui._guide_tip().contains("学习职业技能"), "claim before incomplete goal")
	await shots(ui,"preview",ui.shortcuts + ui.tabs)
	state.daily[2].claimed = true
	state.daily[2].ready = false
	state.guide[2].claimed = true
	state.guide[2].ready = false
	app._on_frame(1168,1,state)
	check(ui._guide_tip().contains("穿戴一件装备"), "next achievable goal after sync")
	check(ui._gift_preview(state).contains("今日已领 7000") and ui._gift_progress(state).contains("已领 2"), "receipt after sync")
	var last := state.duplicate(true)
	last.day = 7
	last.daily[6].ready = true
	check(ui._gift_preview(last).contains("最后一天") and not ui._gift_preview(last).contains("明日"), "no eighth day")
	last.day = 0
	check(ui._gift_preview(last).contains("未开启"), "inactive track")
	await shots(ui,"route",ui.shortcuts + ui.tabs)
	ui.shortcuts[1].pressed.emit()
	check(ui.actions[1].text == "前往" and ui.actions[4].disabled, "route to unlocked guide")
	ui.tabs[3].pressed.emit()
	ui.shortcuts[2].pressed.emit()
	await process_frame
	ui = hud.get_node("SevenDayUI")
	check(not hud.has_node("JourneyUI") and ui._next_goal().contains("02"), "first week handoff")
	await shots(ui,"week",ui.tabs + ui.claims)
	ui.tabs[6].pressed.emit()
	check(ui._next_goal().contains("预览"), "future preview")
	ui.tabs[3].pressed.emit()
	for i in range(13,16):
		week.rows[i].claimed = true
		week.rows[i].ready = false
	week.rows[31].ready = true
	week.rows[31].count = 4
	app._on_frame(1149,1,week)
	check(ui._next_goal().contains("四项目标已领齐") and not ui.claims[4].disabled, "daily bonus next")
	print("return_verify: ", "PASS" if not failures else "FAIL")
	quit(1 if failures else 0)
