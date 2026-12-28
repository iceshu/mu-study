extends SceneTree

var failures := 0
var commands := []

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)

func click(button: Button) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.position = button.get_global_rect().get_center()
		root.push_input(event, true)

func run() -> void:
	var args := OS.get_cmdline_user_args()
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app = root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_account_id = 1
	app.my_pos = Vector2i(50, 55)
	app.my_class = 1
	app.my_name = "夜风"
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	for i in 4: await process_frame
	var hud = world._hud
	app.inventory_command_requested.connect(func(cmd, payload): commands.append([cmd, payload]))
	for res in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = res
		root.content_scale_size = res
		# Captured from go test -run TestAttrSyncCombatRates -v (lucky excDmg weapon).
		var attrs: Dictionary = JSON.parse_string('{"entityId":1,"hp":230,"maxHp":230,"mp":43,"maxMp":43,"level":17,"exp":1250,"atk":24,"def":8,"matk":0,"mdef":0,"str":68,"agi":32,"vit":40,"ene":21,"freePoints":5,"buffs":[],"attackRate":150,"defenseRate":11,"critRatePct":5,"excRatePct":10,"power":2117}')
		app._dispatch_frame(1024, 0, attrs)
		await process_frame
		var entry = hud.get_node_or_null("CharacterEntry")
		if entry == null:
			push_error("missing character entry")
			quit(1)
			return
		click(entry)
		await create_timer(0.35).timeout
		for i in 3: await process_frame
		print(res, " skills ", hud._skill_cluster_rect(hud._vp()))
		if not args.is_empty():
			await RenderingServer.frame_post_draw
			var img := root.get_texture().get_image()
			check(img.get_size() == res, "capture dimensions")
			check(img.save_png(args[0].path_join("character_%dx%d.png" % [res.x,res.y])) == OK, "capture")
		var panel = hud.get_node("CharacterPanel")
		check(panel._combat_value("attackRate") == "150" and panel._combat_value("defenseRate") == "11", "PvE ratings")
		check(panel._combat_value("critRatePct") == "5%" and panel._combat_value("excRatePct") == "10%", "gear chances")
		check(panel._combat_value("power") == "2117", "server power")
		attrs.erase("power")
		attrs.erase("critRatePct")
		attrs.excRatePct = 0
		app._dispatch_frame(1024, 0, attrs)
		check(panel._combat_value("critRatePct") == "—" and panel._combat_value("excRatePct") == "0%", "missing vs zero")
		check(panel._combat_value("power") == "—", "legacy server clears power")
		check(panel.visible and hud._safe_rect().encloses(panel.get_rect()), "safe area")
		check(not panel.get_rect().intersects(hud._skill_cluster_rect(hud._vp())), "skill clearance")
		commands.clear()
		for key in ["str","agi","vit","ene"]:
			var b = panel.get_node(key)
			check(not b.disabled and panel.get_global_rect().encloses(b.get_global_rect()), key)
			click(b)
			check(commands.pop_back() == [1043,{"stat":key}], key + " request")
		app.apply_add_stat_result({"ok":true,"stat":"str","str":69,"freePoints":0})
		await process_frame
		check(panel.get_node("str").disabled, "empty points")
		click(panel.get_node("str"))
		check(commands.is_empty(), "disabled button cannot send")
		click(panel.get_node("Close"))
		check(not panel.visible, "close")
	print("character_panel_verify: ", "PASS" if not failures else "FAIL")
	quit(int(failures > 0))
