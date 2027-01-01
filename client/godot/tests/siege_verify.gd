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
	var data := {"start":43200,"end":45000,"lord":{"id":7,"name":"苍穹"},"capture":5,"radius":3,"hold":1,"kill":10,"tax":1000000,"revive":0,"slots":8,"wave":15,"bid":20,"exp":5,"gold":8,"crystal":5,
		"bids":[{"id":7,"name":"苍穹","amount":120},{"id":3,"name":"赤焰骑士团","amount":80}],
		"scores":[{"id":3,"name":"赤焰骑士团","score":1670},{"id":7,"name":"苍穹","score":1256}],
		"flags":[{"x":24,"y":40,"owner":7,"challenger":0,"progress":0},{"x":40,"y":40,"owner":0,"challenger":7,"progress":3},{"x":56,"y":40,"owner":3,"challenger":0,"progress":0}]}
	for dims in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = dims
		data.merge({"open":false,"inside":false,"now":-71234,"revive":0},true)
		var preview := data.duplicate(true)
		for f in preview.flags:
			f.merge({"owner":0,"challenger":0,"progress":0},true)
		app._dispatch_frame(1135,0,preview)
		app.open_war.emit()
		check(ui.enter.text.contains("竞标") and not ui.enter.disabled,"leader bid")
		check(ui.cards[0].text.contains("盟主") and ui.cards[1].text.contains("暂入围") and ui.countdown.text.contains("1天"), "preparation and multi-day timer")
		await capture("bid",ui)
		ui.enter.pressed.emit()
		check(ui.enter.text.contains("确认"),"confirm spend")
		app.war_received -= 120000000
		ui._clock()
		check(ui.enter.disabled and ui.confirm_until == 0, "stale deadline blocks bidding")
		app.guild_id = 9
		data.merge({"now":44125,"open":true},true)
		app._dispatch_frame(1135,0,data)
		check(ui.enter.disabled,"unqualified locked")
		app.guild_id = 7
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
	world.queue_free()
	await process_frame
	print("siege_verify: ","PASS" if failures==0 else "FAIL")
	quit(1 if failures else 0)
