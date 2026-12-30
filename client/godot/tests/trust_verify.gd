extends SceneTree

const OUT := "/home/hatch/workspace/mu-game-work/trust-g81/after"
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
	world._hud._ensure_hud_phase2()
	var daily = world._hud.open_daily()
	daily.panel.get_node("Sweep").pressed.emit()
	var sweep = daily.get_node("SweepUI")
	sweep.panel.get_node("Trust").pressed.emit()
	var ui = sweep.get_node("TrustUI")
	check(ui.save.disabled and not sweep.panel.visible, "offline cannot configure")
	var state := {"mask":5,"minutes":30,"fee":100,"arenaExp":150,"paid":200,"day":"2026-12-28","results":["金币 +1500 · 藏宝图 +1 · 经验 +120", "免费次数已用完", "扫荡 20 层 · 金币 +3150 · 经验 +1575"]}
	app._dispatch_frame(1220, 1, state)
	check(ui.mask == 5 and not ui.save.disabled, "server selection and report")
	for dims in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = dims
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		var bounds := Rect2(Vector2.ZERO, Vector2(dims))
		check(bounds.encloses(ui.panel.get_global_rect()), "panel fits " + str(dims))
		for b in ui.buttons + [ui.save]:
			check(bounds.encloses(b.get_global_rect()) and b.get_global_rect().size.y >= 44, "touch target " + b.text)
		var img := root.get_texture().get_image()
		check(img.get_size() == dims and img.save_png(OUT + "/trust_%dx%d.png" % [dims.x,dims.y]) == OK, "saved " + str(dims))
	ui.buttons[0].pressed.emit()
	ui.buttons[2].pressed.emit()
	check(ui.mask == 0 and ui.save.text == "关闭托管", "disable all")
	ui.save.pressed.emit()
	check(ui.save.disabled, "offline save rejected")
	ui.queue_free()
	await process_frame
	check(sweep.panel.visible, "return to sweep")
	print("trust_verify: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)
