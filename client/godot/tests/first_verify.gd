extends SceneTree

const OUT := "/home/hatch/workspace/mu-game-work/first-g86/after"
var failures := 0

func check(ok: bool, text: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + text)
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
	world._hud._ensure_hud_phase2()
	var daily = world._hud.open_daily()
	daily.panel.get_node("Sweep").pressed.emit()
	var sweep = daily.get_node("SweepUI")
	sweep.panel.get_node("First").pressed.emit()
	var ui = sweep.get_node("FirstUI")
	var rows := []
	for i in 8:
		rows.append({"id":i+1,"name":["血色城堡","恶魔广场","组队副本","秘境"][i] if i < 4 else "万魔塔", "floor":[0,0,0,0,10,30,50,100][i], "claimed":i in [0,4], "clear":i in [0,1,2,4,5], "gold":[5000,5000,8000,8000,10000,15000,25000,50000][i], "exp":[3000,3000,5000,5000,6000,9000,15000,30000][i]})
	app._dispatch_frame(1156, 1, {"rows":[],"first":rows,"best":35})
	check(not sweep.panel.visible and ui.buttons[0].disabled and not ui.buttons[1].disabled and ui.buttons[3].disabled, "dungeon claim states")
	check(ui.buttons[4].disabled and not ui.buttons[5].disabled and ui.buttons[6].disabled, "tower gates")
	for dims in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = dims
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		var bounds := Rect2(Vector2.ZERO, Vector2(dims))
		check(bounds.encloses(ui.panel.get_global_rect()), "fits " + str(dims))
		for b in ui.buttons:
			check(bounds.encloses(b.get_global_rect()) and b.get_global_rect().size.y >= 44, "touch target " + b.text)
		var img := root.get_texture().get_image()
		check(img.get_size() == dims and img.save_png(OUT + "/first_%dx%d.png" % [dims.x,dims.y]) == OK, "saved " + str(dims))
	ui.buttons[1].pressed.emit()
	check(ui.rows.is_empty(), "offline request grants nothing")
	rows[1].claimed = true
	app._dispatch_frame(1156, 2, {"rows":[],"first":rows,"best":35,"msg":"已领取"})
	check(ui.buttons[1].disabled and ui.buttons[1].text == "已领取", "server confirms claim")
	ui.queue_free()
	await process_frame
	check(sweep.panel.visible, "return to sweep")
	print("first_verify: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)
