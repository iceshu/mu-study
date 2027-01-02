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
	app.latest_attrs = {"territoryAttack":8}
	app.inventory.gold = 35000
	app.inventory.bag = {2:{"tplId":201,"count":4}}
	app.inventory.bag_token = "bag-snapshot"
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var ui = load("res://scripts/ui/guild_ui.gd").new()
	root.add_child(ui)
	await process_frame
	var ops = ui.ops
	var requests := []
	ops.request.connect(func(q): requests.append(q))
	var boss := {"name":"深渊守卫","hp":3000,"left":1820,"status":"active","rev":5,"minimum":200,"reward":"生命宝石","damage":{"7":430},"seconds":321,"cooldown":3200,"cost":100}
	var bank := {"rev":12,"gold":52100,"items":{"201":16},"entries":[
		{"id":10,"owner":9,"name":"云舟","action":"withdraw","tpl":201,"count":2,"status":"pending"},
		{"id":9,"owner":8,"name":"长风","action":"deposit","tpl":0,"count":5000,"status":"pending"},
		{"id":8,"owner":9,"name":"云舟","action":"deposit","tpl":201,"count":16,"status":"approve"}]}
	var zones := [{"node":1,"map":"lorencia","x":50,"y":55,"radius":18,"attack":8,"owned":true},{"node":2,"map":"noria","x":40,"y":12,"radius":16,"attack":12,"owned":false}]
	var payload := {"guildId":9,"name":"苍穹","level":3,"leaderId":8,"members":[{"accountId":7,"name":"星落","role":"officer"},{"accountId":8,"name":"长风"},{"accountId":9,"name":"云舟"}],"ops":{"boss":boss,"bank":bank,"names":{"201":"祝福宝石"},"zones":zones,"capacity":300,"goldCap":10000000}}
	var path := OS.get_environment("GUILD_SHOTS")
	app._social_handler.handle_guild_sync(1095, 0, JSON.parse_string(JSON.stringify(payload)))
	ui.ops_button.pressed.emit()
	for res in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = res
		for page in 3:
			ops.get_child(0).get_child(page).pressed.emit()
			for i in 10:
				await process_frame
			check(ui.panel.get_global_rect().encloses(ui.ops_button.get_global_rect()), "entry fits")
			check(ops.visible and ui.body.get_global_rect().encloses(ops.get_global_rect()), "page fits")
			print(res, " page ",page," scroll ",ops.rows.get_parent().size," content ",ops.rows.size)
			if page == 0:
				check(ops.aura.text.contains("+8") and ops.fight.text == "出击", "aura & attack")
			if page == 1:
				ops.choice.select(1)
				ops.amount.text = "2"
			if not path.is_empty():
				await RenderingServer.frame_post_draw
				var image := root.get_texture().get_image()
				check(image.get_size() == res and image.save_png(path.path_join("guildops_%d_%d.png" % [res.x,page])) == OK, "screenshot")
	ops.rows.get_child(0).get_child(1).pressed.emit()
	check(requests.back() == {"guildId":9,"action":"approve","request":10,"rev":12}, "review identity")
	ops._render_page(1)
	ops.choice.select(1)
	ops.amount.text = "2"
	ops._apply("deposit")
	check(requests.back().slot == 2 and requests.back().token == "bag-snapshot" and requests.back().tpl == 201, "deposit snapshot")
	ops._render_page(0)
	ops.fight.pressed.emit()
	check(requests.back().action == "strike" and requests.back().rev == 5, "strike revision")
	boss.status = "idle"
	boss.cooldown = 0
	ui._on_guild_sync(payload)
	check(not ops.fight.disabled, "officer summon")
	payload.members[0].role = "member"
	ui._on_guild_sync(payload)
	check(ops.fight.disabled, "member cannot summon")
	ops._render_page(2)
	check(ops.rows.get_child(0).get_child(1) is Label, "member cannot approve")
	ui._on_guild_sync({"guildId":0})
	check(not ui.ops_button.visible and not ops.visible and ops.get_child_count() == 0, "leave clears actions")
	print("guildops_verify: ", "PASS" if failures == 0 else "FAIL")
	quit(int(failures > 0))
