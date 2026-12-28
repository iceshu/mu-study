extends SceneTree

# Offline rendering: xvfb-run -a godot --path client/godot --rendering-method gl_compatibility --script res://tests/npc_dialog_verify.gd
var failures := 0

func check(ok: bool, message: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", message])
	if not ok:
		failures += 1

## U11 clears `_panel` after the close tween; match ui_redesign_verify.
func _wait_panel_closed(hud) -> void:
	var n := 0
	while n < 40 and (hud._panel != "" or hud._panel_closing):
		await process_frame
		n += 1
	await process_frame

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	root.size = Vector2i(1280, 720)
	var app := root.get_node("GameApp")
	app.offline = true
	app.map_id = "devias"
	app.my_entity_id = 1
	app.my_pos = Vector2i(37, 12)
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await process_frame
	var hud = world._hud
	check(hud != null, "offline icewind map and HUD loaded")
	for id in range(1, 11):
		hud.show_npc_dialog(id, "NPC %d" % id)
		var portrait = hud._npc_portrait
		check(portrait is Texture2D and portrait.resource_path == "res://assets/ui/portraits/npc_%d.png" % id, "%d matching portrait loaded" % id)
	for npc in [[9201, "武器商人安菲"], [9202, "老板娘莉娜"], [9203, "魔导士露茜"]]:
		hud.show_npc_dialog(npc[0], npc[1])
		check(hud._npc_portrait is Texture2D, "%d portrait loaded" % npc[0])
		check(hud._panel == "npc", "%d panel state npc" % npc[0])
		check(hud._npc_body == ServerRules.NPC_GREETINGS[npc[0]], "%d dialogue matches catalog greeting" % npc[0])
		check(not str(hud._npc_body).contains("尚未开放"), "%d greeting no longer says closed" % npc[0])
		for panel_width in [460.0, 336.0, 296.0]:
			var lines: Array = hud._npc_text_layout(panel_width)
			var joined := ""
			var fits := true
			var continued := false
			for line in lines:
				joined += line.text
				var measured := ThemeDB.fallback_font.get_string_size(line.text, HORIZONTAL_ALIGNMENT_LEFT, -1, hud.MuTheme.FS_SMALL).x
				fits = fits and measured <= line.width
				continued = continued or line.position.x == 20.0
			check(fits and joined == hud._npc_body.replace("\n", ""), "%d width %.0f wraps without clipping or lost characters" % [npc[0], panel_width])
			if panel_width == 296.0:
				check(continued, "%d narrow layout continues below portrait" % npc[0])
		await process_frame
	var screenshot := "/home/hatch/workspace/screenshots/npc_dialog/npc_dialog_lucy.png"
	DirAccess.make_dir_recursive_absolute(screenshot.get_base_dir())
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(screenshot) == OK, "Lucy screenshot saved: " + screenshot)
	# Unknown id must clear the previous portrait rather than reusing Lucy.
	hud.show_npc_dialog(-1, "未知访客")
	check(hud._panel == "npc" and hud._npc_portrait == null, "unknown id opens panel without portrait")
	check(hud._npc_body == hud.NPC_GREETING_FALLBACK, "unknown id uses neutral fallback")
	hud._shield_panel.gui_input.emit(_tap())
	await _wait_panel_closed(hud)
	check(hud._panel == "", "existing full-screen tap shield closes dialogue")
	world.queue_free()
	await process_frame
	print("npc_dialog_verify: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)

func _tap() -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	return event
