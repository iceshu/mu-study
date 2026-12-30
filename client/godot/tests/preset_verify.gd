extends SceneTree

const OUT := "/home/hatch/workspace/mu-game-work/preset-g82/after"
var failures := 0

func check(ok: bool, msg: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + msg)
	if not ok: failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app := root.get_node("GameApp")
	app.offline = true
	app.map_id = "lorencia"
	app.my_entity_id = 1
	app.my_name = "Preview"
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await process_frame
	await process_frame
	var hud = world._hud
	hud._ensure_hud_phase2()
	hud.open_equip()
	var entry = hud.get_node("PanelHost/GearPresets")
	check(entry.visible, "equipment entry")
	entry.pressed.emit()
	var ui = hud.get_node("PresetUI")
	check(ui.buttons[1].disabled and not ui.editors[0].editable, "offline cannot save")
	await create_timer(0.15).timeout
	check(not entry.is_visible_in_tree(), "equipment panel closed")
	var rows := [{"name":"烈焰讨伐","count":9,"score":3860,"active":true},{"name":"冰原守卫","count":7,"score":3250,"active":false},{"name":"","count":0,"score":0,"active":false}]
	app._dispatch_frame(1222, 1, {"limit":8,"rows":rows,"ok":true})
	check(ui.editors[0].text == "烈焰讨伐" and ui.editors[0].max_length == 8, "server names and limit")
	check(ui.buttons[2].disabled and not ui.buttons[5].disabled and ui.buttons[8].disabled and not ui.buttons[7].disabled, "only inactive saved set can swap")
	for dims in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = dims
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		var bounds := Rect2(Vector2.ZERO, Vector2(dims))
		check(bounds.encloses(ui.panel.get_global_rect()), "panel fits " + str(dims))
		for b in ui.buttons + ui.editors:
			check(bounds.encloses(b.get_global_rect()) and b.get_global_rect().size.y >= 44, "touch target " + b.text)
		var img := root.get_texture().get_image()
		check(img.get_size() == dims and img.save_png(OUT + "/preset_%dx%d.png" % [dims.x,dims.y]) == OK, "saved " + str(dims))
	ui.buttons[5].pressed.emit()
	check(ui.buttons[5].disabled and not ui.state.has("rows"), "offline swap rejected")
	app._dispatch_frame(1222, 2, {"limit":8,"rows":rows,"ok":false,"msg":"装备缺失"})
	check(ui.state.msg == "装备缺失" and ui.buttons[2].disabled, "failed swap preserves active set")
	print("preset_verify: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)
