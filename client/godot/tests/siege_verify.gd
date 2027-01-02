extends SceneTree

var out := OS.get_environment("SIEGE_OUT")
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, msg: String) -> void:
	if not ok: failures += 1
	print(("PASS: " if ok else "FAIL: ")+msg)

func capture(mode: String, ui) -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	check(Rect2(Vector2.ZERO,root.size).encloses(ui.panel.get_global_rect()), mode+" panel fits")
	var img := root.get_texture().get_image()
	check(img.get_size()==root.size and img.save_png(out.path_join(mode+"_%dx%d.png" % [root.size.x,root.size.y]))==OK,mode+" screenshot")

func run() -> void:
	if out.is_empty(): out = "/home/hatch/workspace/mu-game-work/siege-g53/after/"
	DirAccess.make_dir_recursive_absolute(out)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app := root.get_node("GameApp")
	app.offline = true
	app.my_account_id = 1
	app.guild_leader_id = 1
	app.guild_id = 7
	app.map_id = "loren"
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await process_frame
	var ui = world._hud.get_node("GuildWar")
	world._me.set_tile_instant(40,42)
	var data := {"start":302400,"end":304200,"lord":{"id":7,"name":"苍穹","rate":0},"capture":5,"radius":3,"hold":1,"kill":10,"tax":1000000,"revive":0,"slots":8,"wave":15,"bid":20,"exp":5,"gold":8,"crystal":5,
		"bids":[{"id":7,"name":"苍穹","amount":120},{"id":3,"name":"赤焰骑士团","amount":80}],
		"scores":[{"id":3,"name":"赤焰骑士团","score":1670},{"id":7,"name":"苍穹","score":1256}],
		"flags":[{"x":24,"y":40,"owner":7,"challenger":0,"progress":0},{"x":40,"y":40,"owner":0,"challenger":7,"progress":3},{"x":56,"y":40,"owner":3,"challenger":0,"progress":0}]}
	for dims in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = dims
		data.merge({"open":false,"inside":false,"now":187966,"revive":0},true)
		var preview := data.duplicate(true)
		for f in preview.flags:
			f.merge({"owner":0,"challenger":0,"progress":0},true)
		app._dispatch_frame(1135,0,preview)
		app.open_war.emit()
		check(ui.enter.text.contains("竞标") and not ui.enter.disabled,"leader bid")
		check(ui.cards[0].text.contains("盟主") and ui.cards[1].text.contains("暂入围") and ui.countdown.text.contains("1天"), "preparation and multi-day timer")
		check(ui.schedule.text.contains("北京时间 · 周日") and ui.siege_entry.text.contains("01月04日  20:00 – 20:30") and ui.siege_entry.text.contains("暂入围"), "Beijing date and provisional entry")
		check(ui.reward_preview.text.contains("100万") and ui.reward_preview.text.contains("邮件") and ui.reward_preview.text.contains("金币 +8%") and ui.reward_preview.text.contains("经验 +5%"), "mail pool and lord bonuses")
		preview.lord.rate = 5
		preview.gold = 6
		app._dispatch_frame(1135,0,preview)
		check(ui.tax_buttons[1].disabled and not ui.tax_buttons[2].disabled and ui.reward_preview.text.contains("95万"),"tax split")
		await capture("bid",ui)
		ui.enter.pressed.emit()
		check(ui.enter.text.contains("确认"),"confirm spend")
		app.war_received -= 120000000
		ui._clock()
		check(ui.enter.disabled and ui.confirm_until == 0, "stale deadline blocks bidding")
		app.guild_id = 9
		data.merge({"now":303325,"open":true},true)
		app._dispatch_frame(1135,0,data)
		check(ui.enter.disabled and ui.siege_entry.text.contains("本周未入围"),"unqualified locked")
		app.guild_id = 7
		app.hp = 0
		app._dispatch_frame(1135,0,data)
		check(ui.enter.disabled and ui.enter.text.contains("复活"), "qualified but dead")
		app.hp = 100
		app._dispatch_frame(1135,0,data)
		check(not ui.enter.disabled and ui.ranks.get_child_count()==2 and ui.meters[1].value==3,"qualified / scoring / crystal")
		check(ui.countdown.text.contains("距结束") and ui.cards[0].text.contains("西门"), "live objectives replace checklist")
		await capture("siege",ui)
		ui.panel.hide()
		data.inside = true
		data.revive = 8
		app._dispatch_frame(1135,0,data)
		check(ui.strip.visible and ui.strip.text.contains("8 秒复活") and ui.markers.size()==3,"wave and objectives")
		await capture("wave",ui)
		var live := data.duplicate(true)
		live.revive = 0
		live.flags[0].merge({"hp":85,"maxHp":100})
		live.flags[2].merge({"hp":40,"maxHp":100})
		live.siege = {"credit":32,"hired":false,"target":2,"wave":5,"rally":0,"merit":42,"leader":"苍穹之翼","best":88,"gold":100000}
		app._dispatch_frame(1135,0,live)
		app.open_war.emit()
		check(ui.catapult.visible and not ui.catapult.disabled and not ui.ballista.disabled and ui.meters[2].value==40,"workshop and gate HP")
		check(not ui.merc.disabled and ui.repair.disabled,"enemy gate orders")
		await capture("workshop",ui)
		live.siege.engine = {"kind":"catapult","gate":2,"shots":5,"build":2}
		app._dispatch_frame(1135,0,live)
		check(ui.catapult.disabled and ui.ballista.disabled and ui.lord.text.contains("建造中"),"shared engine locks controls")
		live.siege.erase("engine")
		live.siege.target = 0
		app._dispatch_frame(1135,0,live)
		check(ui.catapult.disabled and not ui.ballista.disabled and not ui.repair.disabled,"defensive ballista and repair")
		live.flags[0].merge({"repair":2,"mercGuild":7,"mercTime":7,"hp":55},true)
		live.siege.hired = true
		app._dispatch_frame(1135,0,live)
		check(ui.merc.disabled and ui.repair.disabled and ui.cards[0].text.contains("加固"),"active orders")
		await capture("repair",ui)
	world.queue_free()
	await process_frame
	print("siege_verify: ","PASS" if failures==0 else "FAIL")
	quit(1 if failures else 0)
