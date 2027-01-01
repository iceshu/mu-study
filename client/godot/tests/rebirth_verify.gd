extends SceneTree

# Run with Xvfb and GL Compatibility after --import. Optional -- <output directory>.
var failures := 0

func check(ok: bool, message: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + message)
	if not ok: failures += 1

func _initialize() -> void:
	call_deferred("run")

func click(button: Button) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.position = button.get_global_rect().get_center()
		root.push_input(event, true)

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() else ProjectSettings.globalize_path("user://rebirth")
	DirAccess.make_dir_recursive_absolute(out)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app := root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_name = "星辰"
	app.my_class = 1
	app.map_id = "lorencia"
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await process_frame
	await process_frame
	var hud = world._hud
	hud._ensure_hud_phase2()
	await process_frame
	var panel = hud.get_node("CharacterPanel")
	var attrs := {"level":399, "rebirth":3, "power":48270, "rebirthOffer":{"level":400,"max":10,"points":100,"percent":5,"gold":2000000,"gems":12,"gemId":201,"title":"苍穹守望"}}
	attrs.merge({"str":1228, "agi":520, "vit":425, "ene":210})
	attrs.rebirthOffer.base = {"str":28, "agi":20, "vit":25, "ene":10}
	var advance := {"tier":1, "kills":0, "stages":[{"level":30}, {"level":100}, {"level":200}]}
	for power in [41200, 42050, 41900, 45200, 45200, 46100, 48270]:
		app._dispatch_frame(1024, 0, {"level":97, "power":power, "advance":advance, "rebirth":3, "rebirthOffer":attrs.rebirthOffer})
	check(app.power_history.size() == 6 and app.power_history[2] == 41900, "history ignores repeats and preserves decreases")
	panel.open()
	await process_frame
	var path: Dictionary = panel.roadmap(97, app.latest_attrs)
	check(path.gates[100].contains("试炼") and path.gates[100].contains("冰霜之城"), "shared level keeps both milestones")
	check(path.spot.contains("狼魂要塞") and path.levels[0] == 100, "current grind and next unlock")
	check(panel.roadmap(399, attrs).levels == [400], "next rebirth milestone")
	check(panel.roadmap(400, {"rebirth":10,"rebirthOffer":attrs.rebirthOffer}).levels.is_empty(), "no phantom goals at cap")
	click(panel.growth_entry)
	check(panel.growth and panel.action.visible, "growth opens from power")
	await capture(panel, out, "growth")
	click(panel.action)
	check(panel.ritual and panel.quote.is_empty(), "preview only, no confirmation")
	click(panel.back)
	app._dispatch_frame(1024, 0, attrs)
	await process_frame
	check(panel.visible and panel.entry.text.contains("转生3"), "character entry reflects AttrSync")
	click(panel.entry)
	check(panel.ritual and panel.action.disabled, "low level")
	app.inventory.apply_sync({"gold":1900000,"slots":[{"slot":0,"tplId":201,"count":10}]})
	check(panel.shortfalls(attrs.rebirthOffer).size() == 3, "all three deficits")
	check(panel.action.text.contains("3 项"), "readiness reflects three missing requirements")
	await capture(panel, out, "missing")
	attrs.level = 400
	app._dispatch_frame(1024, 0, attrs)
	check(panel.action.disabled and panel.action.text.contains("2 项"), "level met, two resource gaps remain")
	check(panel.shortfalls(attrs.rebirthOffer) == PackedStringArray(["100000 金币", "2 颗祝福宝石"]), "exact missing gold and gems")
	app.inventory.apply_sync({"gold":2200000,"slots":[{"slot":0,"tplId":201,"count":12}]})
	check(not panel.action.disabled and panel.action.text.contains("核对"), "eligible for review, no immediate charge")
	for vp in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = vp
		await process_frame
		await process_frame
		panel._layout()
		for step in ["panel", "confirm"]:
			if step == "confirm": click(panel.action)
			await process_frame
			await RenderingServer.frame_post_draw
			check(Rect2(Vector2.ZERO,Vector2(vp)).encloses(panel.get_global_rect()), "%s fits %s" % [step,vp])
			var im := root.get_texture().get_image()
			check(im.get_size() == vp and im.save_png(out.path_join("%s-%dx%d.png" % [step,vp.x,vp.y])) == OK, "capture " + step)
		check(panel.action.text.contains("确认扣费"), "explicit charge only on confirmation")
		check(panel.quote == {"next":4,"gold":2000000,"gems":12}, "confirmation pins tier and cost")
		click(panel.back)
		check(panel.ritual and panel.quote.is_empty(), "cancel without sending")
	click(panel.action)
	app.inventory.apply_sync({"gold":0,"slots":[]})
	check(panel.quote.is_empty() and panel.action.disabled, "lost eligibility cancels confirmation")
	attrs.rebirth = 4
	attrs.level = 1
	attrs.freePoints = 400
	attrs.merge(attrs.rebirthOffer.base, true)
	app._dispatch_frame(1024, 0, attrs)
	app._dispatch_frame(1133, 1, {"ok":true,"msg":"转生成功"})
	check(not panel.ritual and app.free_points == 400, "success returns to sheet with reissued points")
	await capture(panel, out, "allocate")
	var sent := []
	app.inventory_command_requested.connect(func(cmd, payload): sent.append([cmd, payload]))
	click(panel.plus[0])
	check(sent == [[1043, {"stat":"str"}]] and app.free_points == 400, "+1 requests strength once, waits for sync")
	attrs.freePoints = 0
	attrs.rebirth = 10
	app._dispatch_frame(1024, 0, attrs)
	check(panel.plus[0].disabled, "zero points disables allocation")
	click(panel.entry)
	check(panel.ritual and panel.action.disabled, "cap blocks confirmation")
	for i in 23:
		app._dispatch_frame(1024, 0, {"power":50000+i})
	check(app.power_history.size() == 20 and app.power_history.front() == 50003, "history bounded to latest 20")
	world.queue_free()
	await process_frame
	print("rebirth_verify: ", "FAIL" if failures else "PASS")
	quit(1 if failures else 0)

func capture(panel: Control, out: String, step: String) -> void:
	for vp in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = vp
		await process_frame
		await process_frame
		panel._layout()
		await RenderingServer.frame_post_draw
		check(Rect2(Vector2.ZERO,Vector2(vp)).encloses(panel.get_global_rect()), "%s fits %s" % [step,vp])
		var im := root.get_texture().get_image()
		check(im.get_size() == vp and im.save_png(out.path_join("%s-%dx%d.png" % [step,vp.x,vp.y])) == OK, "capture " + step)
