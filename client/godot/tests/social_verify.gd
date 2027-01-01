extends SceneTree

var failures := 0
var sent := []
var out := OS.get_environment("SOCIAL_OUT")

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, title: String) -> void:
	print("PASS " if ok else "FAIL ", title)
	if not ok: failures += 1

func capture(key: String, panel: Control) -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	check(Rect2(Vector2.ZERO, root.size).encloses(panel.get_global_rect()), key + " fits")
	var image := root.get_texture().get_image()
	check(image.get_size() == root.size and image.save_png(out.path_join("%s_%d.png" % [key, root.size.x])) == OK, key + " saved")

func run() -> void:
	if out.is_empty(): out = "user://social"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app = root.get_node("GameApp")
	app.offline = true
	app.level = 52
	app.map_id = "lorencia"
	app.my_entity_id = 1
	app.my_account_id = 7
	app.my_pos = Vector2i(50,55)
	app.inventory_command_requested.connect(func(cmd,p):
		if cmd == 1202: sent.append(p))
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await process_frame
	var hud = world._hud
	hud._ensure_hud_phase2()
	var finder = app.lfg_ui
	var chat = hud.get_node("ChatBox")
	var wheel = chat.wheel
	await process_frame
	for dims in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = dims
		await process_frame
		finder.reopen()
		var activity := "组队副本" if dims.x == 1280 else "世界首领"
		var data := {"activities":["野外练级","组队副本","世界首领","材料收集"],"capacity":5,"rows":[]}
		for i in 3:
			data.rows.append({"id":21+i,"name":["晨曦","北境之光","霜叶"][i],"level":68+i,"minLevel":40+10*i,"activity":activity,"count":2+i,"seconds":218-42*i,"mine":false})
		app._dispatch_frame(1203,0,data)
		finder._select(activity)
		await capture("party",finder.panel)
		check(finder.rows.get_child(2).get_child(0).get_child(-1).disabled,"level gate")
		finder.rows.get_child(0).get_child(0).get_child(-1).pressed.emit()
		check(sent.back().direct and sent.back().id == 21 and sent.back().action == "join",activity + " direct join")
		finder.hide()
		hud.open_guild()
		var guild = hud.get_node("GuildUI")
		app._dispatch_frame(1095,0,{"guildId":0,"members":[],"recruits":[{"id":3,"name":"星辰骑士团","level":4,"leader":"流星","count":32,"capacity":50},{"id":9,"name":"霜狼","level":2,"leader":"北风","count":15,"capacity":40}]})
		await capture("guild",guild.panel)
		check(guild.member_rows.get_child_count()==3 and guild.member_rows.get_child(1).get_child(-1).text=="加入战盟","guild join controls")
		app._dispatch_frame(1095,0,{"guildId":3,"members":[],"leaderId":7,"recruiting":true})
		check(guild.recruit_button.visible and guild.recruit_button.text=="停止招募","leader control")
		guild.queue_free()
		await process_frame
		chat.emote_button.pressed.emit()
		wheel._select("guild")
		check("战盟" in wheel.phrases[0].text,"guild defaults")
		await capture("phrases",wheel)
		wheel.hide()
		app._dispatch_frame(1141,0,{"rows":[],"onlineFriend":"星河","msg":"星河 上线了"})
		await capture("friend",hud._online_toast)
		check("邀请组队" in hud._online_toast.text,"actionable presence")
		check(chat.visible,"presence does not hide HUD chat")
		hud._online_toast.pressed.emit()
		await process_frame
		app._dispatch_frame(1141,0,{"rows":[{"kind":"friend","name":"月影","map":"devias","online":true}],"onlineFriend":"月影"})
		check("查看好友" in hud._online_toast.text,"remote friend does not offer same-map invite")
		hud._online_toast.get_child(0).pressed.emit()
		await process_frame
		check(not is_instance_valid(hud._online_toast),"presence can be dismissed")
	print("social_verify: ","PASS" if not failures else "FAIL")
	quit(1 if failures else 0)
