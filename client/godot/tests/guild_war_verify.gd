extends SceneTree

const OUT := "/home/hatch/workspace/mu-game-work/pvp2-mech-g356/after/"
var failures := 0

func check(ok: bool, msg: String) -> void:
	if not ok: failures += 1
	print(("PASS: " if ok else "FAIL: ")+msg)

func _initialize() -> void:
	call_deferred("run")

func frame() -> void:
	await process_frame
	await process_frame
	if DisplayServer.get_name() != "headless": await RenderingServer.frame_post_draw

func capture(mode: String) -> void:
	await frame()
	if DisplayServer.get_name() == "headless": return
	var image := root.get_texture().get_image()
	check(image.get_size() == root.size and image.save_png(OUT+mode+"_%dx%d.png" % [root.size.x,root.size.y]) == OK, mode+" screenshot")

func run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app := root.get_node("GameApp")
	app.offline = true
	app.my_name = "晨星"
	app.my_entity_id = 1
	app.my_account_id = 1
	app.guild_leader_id = 2
	app.map_id = "loren"
	app.guild_id = 7
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await frame()
	var ui = world._hud.get_node("GuildWar")
	app.my_pos = Vector2i(40,42)
	world._me.set_tile_instant(40,42)
	var data := {"start":43200,"end":45000,"now":44125,"open":true,"inside":true,"lord":{"id":7,"name":"苍穹"},"capture":5,"radius":3,"hold":1,"kill":10,"tax":1000000,"revive":0,"allies":[1,2],
		"scores":[{"id":7,"name":"苍穹","score":1256},{"id":3,"name":"赤焰骑士团","score":981},{"id":9,"name":"星辰","score":775}],
		"flags":[{"x":24,"y":40,"owner":7,"challenger":0,"progress":0},{"x":40,"y":40,"owner":0,"challenger":7,"progress":3},{"x":56,"y":40,"owner":3,"challenger":0,"progress":0}]}
	app._dispatch_frame(1135,0,data)
	check(ui.markers.size()==3 and ui.strip.visible and ui.strip.text.contains("1256"),"flags and live score")
	check(ui.meters[1].value==3 and ui.cards[1].text.contains("60%"),"capture progress")
	check(ui.cards[1].text.contains("中旗") and ui.cards[1].text.contains("坚守") and ui.cards[2].text.contains("夺取"), "independent flag objectives")
	check(ui.lord.text.contains("1/3") and ui.lord.text.contains("+1 分/秒") and ui.rules.text.contains("+60 分"), "only owned flags contribute")
	check(ui.reward_preview.text.contains("全员平分") and not ui.personal.text.contains("荣誉 +"), "legacy payload does not invent credit")
	app._dispatch_frame(1095,0,{"guildId":7,"leaderId":2,"members":[{"accountId":3},{"accountId":1},{"accountId":2}]})
	data.merge({"honorPerKill":15,"myKills":4})
	app._dispatch_frame(1135,0,data)
	check(ui.personal.text.contains("贡献 40 盟分") and ui.personal.text.contains("荣誉 +60") and ui.reward_preview.text.contains("333334"), "individual credit and roster split with remainder")
	check(ui.strip.text.contains("+1 分/秒") and ui.strip.text.contains("坚守60%"), "live rate and capture hint")
	check(ui.heading.text.contains("我盟第1") and ui.heading.text.contains("领先 275 分"), "rank and lead")
	check(ui.cards[1].text.contains("剩2秒") and ui.ranks.get_child(2).get_child(0).text == "+0 分/秒", "capture countdown and idle score rate")
	check(ui.reward_preview.text.contains("含余款") and ui.personal.text.contains("结算名单"), "payout estimate explains remainder and eligibility")
	var tied := data.duplicate(true)
	tied.scores.reverse()
	tied.scores.pop_front()
	tied.scores[0].score = 1256
	app._dispatch_frame(1135,0,tied)
	check(ui.heading.text.contains("我盟第2") and ui.heading.text.contains("同分落后"), "server tie order respected")
	tied.scores[0].score += 23
	app._dispatch_frame(1135,0,tied)
	check(ui.heading.text.contains("距榜首 23 分"), "deficit")
	app._dispatch_frame(1135,0,data)
	var prep := data.duplicate(true)
	prep.myKills = 0
	prep.merge({"open":false,"now":42900,"inside":false,"scores":[],"hold":3,"kill":14},true)
	for flag in prep.flags: flag.merge({"owner":0,"challenger":0,"progress":0},true)
	for dims in [Vector2i(1280,844),Vector2i(1280,720),Vector2i(844,390)]:
		root.size = dims
		await frame()
		var front := data.duplicate(true)
		front.merge({"streak":3,"pointHonor":10,"outpost":{"x":40,"y":48,"owner":7,"challenger":0,"progress":0,"guarded":true,"rate":2,"until":44160,"reward":5}})
		app._dispatch_frame(1135,0,front)
		check(ui.strip.text.contains("3连杀") and ui.schedule.text.contains("南哨") and ui.outpost_marker.position.z == 48, "live outpost & streak")
		await capture("hud")
		front.outpost.y = 32
		front.outpost.contested = true
		front.outpost.guarded = false
		app._dispatch_frame(1135,0,front)
		check(ui.outpost_marker.position.z == 32 and ui.schedule.text.contains("混战"), "rotation and contested objective")
		app._dispatch_frame(1135,0,data)
		data.inside = false
		app._dispatch_frame(1135,0,data)
		app.open_war.emit()
		check(ui.panel.visible and Rect2(Vector2.ZERO,dims).encloses(ui.panel.get_global_rect()),"panel fits "+str(dims))
		check(not ui.enter.disabled and ui.ranks.get_child_count()==3,"entry and standings")
		await capture("panel")
		app.hp = 0
		app._dispatch_frame(1135,0,data)
		check(ui.enter.disabled and ui.enter.text.contains("复活"), "cannot enter dead")
		app.hp = 100
		app._dispatch_frame(1135,0,prep)
		check(ui.enter.disabled and ui.cards[2].text.contains("无需竞标") and ui.cards[2].text.contains("普通地图") and ui.ranks.get_child(1).text.contains("40, 40"), "daily readiness")
		check(ui.rules.text.contains("+180 分") and ui.rules.text.contains("+14 分"), "preview follows server rules")
		check(ui.flag_preview.visible and ui.flag_preview.text.contains("+3 / +6 / +9"), "one to three flag projection")
		await capture("ready")
		ui.panel.hide()
		data.inside = true
		app._dispatch_frame(1135,0,data)
		check(ui.enter.disabled,"no double entry")
	data.flags[0].merge({"challenger":3,"progress":2},true)
	data.flags[1].merge({"owner":7,"challenger":0,"progress":0},true)
	app._dispatch_frame(1135,0,data)
	check(ui.cards[0].text.contains("回防") and ui.lord.text.contains("+2 分/秒"), "contested owner still scores")
	check(not ui.flag_preview.visible and ui.ranks.get_child(0).get_child(0).text == "+2 分/秒", "live standings count challenged flags")
	check(ui.compact_score.contains("西回防40%") and ui.compact_score.contains("+2 分/秒"), "narrow target mode prioritizes defense")
	data.flags[2].contested = true
	root.size = Vector2i(1280,844)
	app._dispatch_frame(1135,0,data)
	check(ui.strip.text.contains("西我·回防40%") and ui.strip.text.contains("东敌·混战") and ui.meters[2].value == 0, "mixed circle clears progress, not ownership")
	await capture("defend")
	app.open_war.emit()
	await capture("contested")
	data.inside = false
	app.guild_id = 0
	app._dispatch_frame(1135,0,data)
	check(ui.enter.disabled and ui.enter.text.contains("加入"),"guild required")
	app.guild_id = 7
	data.result = "罗兰城主 · 苍穹"
	app._dispatch_frame(1135,0,data)
	check(ui.result.visible and not ui.enter.disabled,"result and entry")
	world.queue_free()
	await process_frame
	print("guild_war_verify: ", "PASS" if failures==0 else "FAIL")
	quit(1 if failures else 0)
