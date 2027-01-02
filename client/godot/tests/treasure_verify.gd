extends SceneTree

const OUT := "/home/hatch/workspace/mu-game-work/treasure3-g321/after/"
var failures := 0

func check(ok: bool, label: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + label)
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app := root.get_node("GameApp")
	app.offline = true
	app.map_id = "lorencia"
	app.my_entity_id = 1
	app.my_name = "星河"
	app.hp = 100
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await process_frame
	await process_frame
	var ui = world._hud.get_node("Treasure")
	var sent := []
	app.inventory_command_requested.connect(func(cmd, data): sent.append([cmd, data]))
	app.send_use_item(208)
	app.send_use_item(209)
	check(sent == [[1023,{"tplId":208}],[1023,{"tplId":209}]], "both catalog items send use")
	var spot := {"stage":1,"stages":3,"x":72,"y":40,"mapId":"lorencia","left":7,"msg":"","revealed":true,"baseGold":2500,"ambushPct":25,"advancedPct":6}
	app._dispatch_frame(1164, 1, spot)
	check(not world._adventure.navigation_goal.is_empty(), "reveal starts route")
	for dims in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = dims
		for mode in ["marker", "panel"]:
			var data := spot.duplicate()
			data.revealed = false
			if mode == "panel":
				data.stage = 2
				data.left = 6
				data.ambush = true
				data.msg = "金币 +5000 · 祝福宝石 ×2 · 治疗药水 ×2"
			app._dispatch_frame(1164, 2, data)
			await process_frame
			await process_frame
			await RenderingServer.frame_post_draw
			var bounds := Rect2(Vector2.ZERO, Vector2(dims))
			if mode == "marker":
				check("5000 金币" in ui.hint.text and "25% 伏击" in ui.hint.text and "72,40" in ui.hint.text, "target, scaled loot and risk")
				check(ui.hint.visible and bounds.encloses(ui.hint.get_global_rect()) and ui.hint.text.contains("格"), "distance and marker")
			else:
				check(not ui.hint.visible and "7500 金币" in ui.remaining.text, "result previews next dig instead of route button")
			check(ui.panel.visible == (mode == "panel") and bounds.encloses(ui.panel.get_global_rect()), "result fits")
			var img := root.get_texture().get_image()
			check(img.get_size() == dims and img.save_png(OUT + "%s_%dx%d.png" % [mode,dims.x,dims.y]) == OK, "capture " + mode)
	world._me.tile = Vector2i(72,41)
	ui.confirm.pressed.emit()
	ui._process(0)
	check(ui.near and ui.hint.text.contains("挖宝"), "near dig")
	check("7500 金币" in ui.hint.text, "stage two preview")
	spot.merge({"revealed":false, "stages":1, "left":0}, true)
	app._dispatch_frame(1164, 3, spot)
	check("明日续挖" in ui.hint.text and "6% 高级图" in ui.hint.text and "25% 伏击" in ui.hint.text and not "挖宝" in ui.hint.text, "cap refresh and normal chart chance")
	app._dispatch_frame(1164, 4, {"stage":0,"stages":0,"x":0,"y":0,"mapId":"","left":0,"msg":"金币 +10000"})
	ui.confirm.pressed.emit()
	check(not ui.hint.visible and not ui.panel.visible, "completion clears marker")
	print("treasure_verify: ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
