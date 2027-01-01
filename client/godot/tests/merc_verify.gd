extends SceneTree

var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok: failures += 1

func frame() -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() else ProjectSettings.globalize_path("user://merc")
	DirAccess.make_dir_recursive_absolute(out)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app := root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_name = "暮星"
	app.my_class = 1
	app.map_id = "lorencia"
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await frame()
	world._hud._ensure_hud_phase2()
	await frame()
	var panel = world._hud.get_node("CharacterPanel")
	var m := {"tier":0,"level":6,"loyalty":80,"xp":7,"fallen":false}
	app.inventory.gold = 26300
	var s := {"contract":m,"active":0,"due":false,"attack":59,"hireAttack":[19,46,93],"nextAttack":61,"rows":[
		{"name":"铁卫","hire":3000,"wage":300,"revive":150,"attack":18},
		{"name":"星术师","hire":12000,"wage":850,"revive":400,"attack":42},
		{"name":"苍羽猎手","hire":36000,"wage":1800,"revive":900,"attack":85}]}
	var attrs := {"merc":s,"level":49,"advance":{"tier":0},"rebirth":0}
	app._dispatch_frame(1024,0,attrs)
	panel.open()
	await frame()
	check(panel.merc_entry.is_visible_in_tree() and not panel.advance.get_global_rect().intersects(panel.merc_entry.get_global_rect()),"entry")
	panel.merc_entry.pressed.emit()
	for vp in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = vp
		await frame()
		panel._layout()
		for tier in [0,2]:
			m.tier = tier
			s.active = tier
			app._dispatch_frame(1024,0,attrs)
			await frame()
			check(Rect2(Vector2.ZERO,Vector2(vp)).encloses(panel.get_global_rect()),"fits %s" % vp)
			check(world._me.merc_tier == tier,"owner sync")
			if not tier:
				check(panel.merc_buttons[2].disabled and not panel.merc_buttons[0].disabled,"prices")
				check(panel._merc_balance(3000) == "余 23300" and panel._merc_balance(36000) == "缺 9700" and panel._merc_balance(26300) == "余 0", "hire balances")
				for i in 3:
					var b: Button = panel.merc_buttons[i]
					check(b.text.contains(str(s.rows[i].hire)) and panel.get_global_rect().encloses(b.get_global_rect()), "offer %d" % i)
			else:
				check(panel.action.visible and not panel.merc_buttons[0].visible,"contract")
			var img := root.get_texture().get_image()
			check(img.get_size() == vp and img.save_png(out.path_join("merc-%d-%dx%d.png" % [tier,vp.x,vp.y])) == OK,"capture")
	s.away = true
	s.active = 0
	app._dispatch_frame(1024,0,attrs)
	check(panel.action.disabled, "away locks dismissal")
	s.away = false
	s.due = true
	app._dispatch_frame(1024,0,attrs)
	check(panel.merc_buttons[0].text.contains("续薪") and not world._me._merc,"expired")
	s.due = false
	m.fallen = true
	app._dispatch_frame(1024,0,attrs)
	check(panel.merc_buttons[0].text.contains("复活"),"fallen")
	panel.action.pressed.emit()
	check(panel.confirming,"dismiss confirmation")
	panel.back.pressed.emit()
	check(panel.merc_entry.visible,"back")
	var other = load("res://scripts/game/entity_view.gd").new()
	world.add_child(other)
	other.setup_logical(9999,"Remote",50,55)
	for n in [1,2,3]:
		app._dispatch_frame(1192,0,{"id":9999,"tier":n,"x":51,"y":55})
		check(other._merc._model != null and other._merc._attack_remaining > 0 and not world._me._merc,"AOI attack %d" % n)
	app._dispatch_frame(1192,0,{"id":9999,"tier":0})
	check(not other._merc,"AOI removal")
	world.queue_free()
	await frame()
	print("merc_verify: ","PASS" if not failures else "FAIL")
	quit(int(failures > 0))
