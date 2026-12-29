extends SceneTree

const OUT := "/home/hatch/workspace/mu-game-work/escort-g38/after/"
var failures := 0

func check(ok: bool, message: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + message)
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1280, 720)
	var app := root.get_node("GameApp")
	app.offline = true
	app.map_id = "lorencia"
	app.my_name = "星河"
	app.my_entity_id = 1
	app.hp = 100
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await process_frame
	await process_frame
	var hud = world._hud
	var ui = hud.get_node("Escort")
	hud.show_npc_dialog(3, "酒吧老板")
	check(hud.dialog_actions.has_node("EscortButton"), "tavern entry")
	hud.dialog_actions.get_node("EscortButton").pressed.emit()
	var offer := {"tier":2,"left":3,"gold":3500,"exp":500,"radius":6,"destX":50,"destY":92,"fee":1500,"seconds":180,"waves":3,"active":false,"msg":""}
	var active := {"tier":2,"active":true,"x":50,"y":68,"hp":221,"maxHp":300,"step":15,"total":39,"wave":1,"waves":3,"enemies":2,"seconds":157,"radius":6,"msg":""}
	world._me.set_tile_instant(48, 66)
	world._on_aoi_spawn([{"id":38001,"tplId":-38,"kind":"npc","name":"星河的镖车","x":50,"y":68,"hp":221,"maxHp":300},{"id":38002,"tplId":3,"kind":"monster","name":"蛮牛劫匪","x":49,"y":68,"hp":100,"maxHp":100},{"id":38003,"tplId":3,"kind":"monster","name":"蛮牛劫匪","x":51,"y":68,"hp":100,"maxHp":100}])
	for id in [38001,38002,38003]:
		var ev = world._entities[id]
		for i in 100:
			if ev.build_visual_step(): break
			if i % 20 == 19: await process_frame
		check(ev.visuals_ready and ev._model != null, "AOI model " + str(id))
	check(world._entities[38001]._glb_path(1).ends_with("mu_cart_wood.glb"), "cart template")
	for dims in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = dims
		for mode in ["hud", "panel"]:
			app._dispatch_frame(1166, 1, active if mode == "hud" else offer)
			await process_frame
			await process_frame
			await RenderingServer.frame_post_draw
			var bounds := Rect2(Vector2.ZERO, Vector2(dims))
			if mode == "hud":
				check(ui.strip.visible and not ui.panel.visible and bounds.encloses(ui.strip.get_global_rect()), "HUD fits")
				check(ui.status.text.contains("38%") and ui.guide.text.contains("伏击") and ui.bearing.visible and absf(ui.health.size.x - 200.37) < 1, "direction, ambush, progress, hp")
			else:
				check(ui.panel.visible and bounds.encloses(ui.panel.get_global_rect()) and not ui.accept.disabled and ui.reward.text.contains("7000"), "tier panel fits")
			var img := root.get_texture().get_image()
			check(img.get_size() == dims and img.save_png(OUT + "%s_%dx%d.png" % [mode,dims.x,dims.y]) == OK, "capture " + mode)
	app._dispatch_frame(1166, 0, {"tier":1,"active":false,"settled":true,"msg":"送达 · 金币 +3500","left":2})
	check(not ui.strip.visible and not ui.accept.visible and ui.reward.text.contains("送达"), "settlement clears HUD")
	offer.left = 0
	app._dispatch_frame(1166, 2, offer)
	check(ui.accept.disabled and ui.refresh.disabled, "cap")
	print("escort_verify: ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
