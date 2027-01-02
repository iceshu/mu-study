extends SceneTree

var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ", message)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var app := root.get_node("GameApp")
	app.offline = true
	app.my_account_id = 7
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var ui = load("res://scripts/ui/guild_ui.gd").new()
	root.add_child(ui)
	await process_frame
	var payload := {"guildId":9,"name":"苍穹","level":3,"leaderId":7,"members":[
		{"accountId":7,"name":"长风","raidDamage":4260,"raidHits":1},
		{"accountId":8,"name":"云舟","raidDamage":8230},
		{"accountId":9,"name":"微澜","raidDamage":6040},
		{"accountId":10,"name":"星落","raidDamage":3280},
		{"accountId":11,"name":"凛冬","raidDamage":3150}],
		"supply":{"partners":[{"state":"allied","name":"星火","id":10}],"pactRaid":10,"skills":[{"active":true,"raid":8},{"active":false,"raid":12}]},
		"raid":{"boss":"深渊魔龙","day":"2026-01-04","hp":60000,"damage":24960,"phase":2,"scale":85,"daily":3,"funds":180,
		"tiers":[{"damage":500,"tpl":201,"name":"祝福宝石"},{"damage":3000,"tpl":202,"name":"灵魂宝石"},{"damage":7500,"tpl":204,"name":"生命宝石"}]}}
	var path := OS.get_environment("GUILD_SHOTS")
	var requests := []
	var raid = ui.raid
	raid.request.connect(func(day, hit): requests.append([day, hit]))
	app._social_handler.handle_guild_sync(1095, 0, JSON.parse_string(JSON.stringify(payload)))
	ui.tabs.get_node("raid").pressed.emit()
	for res in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = res
		for i in 8:
			await process_frame
		print(res, " body ",ui.body.get_global_rect()," raid ",raid.get_global_rect()," attack ",raid.attack.get_global_rect())
		check(ui.panel.get_global_rect().encloses(ui.tabs.get_global_rect()), "tabs fit")
		check(ui.body.get_global_rect().encloses(raid.get_global_rect()), "raid fits")
		check(raid.visible and raid.health.value == 35040 and raid.rewards.get_child_count() == 3, "pool and tiers")
		var labels: Array = raid.find_children("*", "Label", true, false)
		check(labels.any(func(label): return label.text.contains("联盟与科技 +18%")), "active research and pact boost")
		var bars: Array = raid.rewards.find_children("*", "ProgressBar", true, false)
		check(bars.size() == 3 and bars[0].value == 500 and bars[2].value == 4260 and bars[2].max_value == 7500, "earned and partial contribution preview")
		check(not raid.attack.disabled and raid.board.visible == (res.x == 1280), "layout and attack")
		if not path.is_empty():
			await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			check(image.get_size() == res and image.save_png(path.path_join("raid_%dx%d.png" % [res.x,res.y])) == OK, "screenshot")
	raid.attack.pressed.emit()
	check(requests == [["2026-01-04",2]], "server day and ordinal")
	payload.members[0].raidHits = 3
	ui._on_guild_sync(payload)
	check(raid.attack.disabled, "daily limit")
	payload.members[0].raidHits = 0
	payload.raid.damage = 60000
	ui._on_guild_sync(payload)
	check(raid.attack.disabled and raid.health.value == 0, "defeat")
	ui._on_guild_sync({"guildId":0})
	check(raid.get_child_count() == 1, "leave")
	print("guildraid_verify: ", "PASS" if failures == 0 else "FAIL")
	quit(int(failures > 0))
