extends SceneTree

var failures := 0

func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func capture(ui: Control, tag: String) -> void:
	for dims in [Vector2i(1280, 720), Vector2i(844, 390)]:
		root.size = dims
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		check(ui.visible and Rect2(Vector2.ZERO, Vector2(dims)).encloses(ui.panel.get_global_rect()), "%s fits %s" % [tag, dims])
		check(ui.panel.get_global_rect().encloses(ui.action.get_global_rect()) and ui.action.size.y >= 44 and not ui.action.disabled, "touch action")
		var out := OS.get_environment("TRIAL_OUT")
		if not out.is_empty():
			var path := out.path_join("%s-%dx%d.png" % [tag, dims.x, dims.y])
			var image := root.get_texture().get_image()
			check(image.get_size() == dims and image.save_png(path) == OK, path)

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app = root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_name = "Preview"
	for mid in ["lorencia", "devilsquare"]:
		app.map_id = mid
		app.my_pos = Vector2i(20, 7) if mid == "devilsquare" else Vector2i(50, 55)
		var world = load("res://scenes/map.tscn").instantiate()
		root.add_child(world)
		await process_frame
		var hud = world._hud
		hud._ensure_hud_phase2()
		var data := {"best": 37, "count": 4, "wave": 0, "remaining": 0, "gold": 30, "exp": 15, "rewardCap": 30, "breakSec": 3}
		var banner = hud.get_node("TrialBanner")
		if mid == "lorencia":
			hud.open_menu()
			hud._tower_button.pressed.emit()
			hud.get_node("TowerUI").panel.get_node("TrialEntry").pressed.emit()
			var ui = hud.get_node("TrialUI")
			check(ui.action.disabled and not banner.visible, "wait for server")
			app._on_frame(1233, 0, data)
			check(ui.state.best == 37, "personal record")
			check(ui._target_reward().contains("38 波") and ui._target_reward().contains("900 金币"), "record target respects reward cap")
			check(ui.action.text.contains("第 1 波"), "retry starts at wave one")
			await capture(ui, "trial")
		else:
			for i in 3:
				world._on_aoi_spawn([{"id":92000+i,"name":"牛怪","tplId":3,"x":19+i,"y":10,"kind":"monster","hp":582,"maxHp":582}])
			data.wave = 12
			data.remaining = 3
			data.gold = 360
			data.exp = 180
			app._on_frame(1233, 0, data.duplicate())
			check(hud._map_title.text == "无尽试炼" and banner.action.text == "退出", "arena title and exit")
			await capture(banner, "survival")
			data.remaining = 0
			app._on_frame(1233, 0, data)
			check(banner.visible and banner.state.remaining == 0 and banner.state.gold == 360, "clear reward")
			app._on_frame(1233, 0, {"wave":0})
			check(not banner.visible, "exit clears banner")
		world.queue_free()
		await process_frame
	print("trial_verify: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(1 if failures else 0)
