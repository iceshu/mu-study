extends SceneTree

var failures := 0

func check(ok: bool, message: String) -> void:
	print("PASS " if ok else "FAIL ", message)
	if not ok: failures += 1

func _initialize() -> void:
	call_deferred("run")

func fixture() -> Dictionary:
	var path := OS.get_environment("CODEX_FIXTURE")
	if path: return JSON.parse_string(FileAccess.get_file_as_string(path))
	var data := {"tabs":[[],[],[],[]],"total":4,"pages":0,"size":8,"per":1,"cap":8,"defense":0,"pending":0,"rewards":[{"goal":12,"gold":1500,"gems":0,"title":"","done":false}]}
	for tab in 4:
		for i in 10:
			data.tabs[tab].append({"id":i+1,"name":["蜘蛛","短剑","勇者大陆","远行者"][tab] if i == 0 else "未完成%d" % i,"count":1 if i == 0 else 0})
	return data

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app = root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_name = "Preview"
	app.map_id = "lorencia"
	app.my_pos = Vector2i(50,55)
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await process_frame
	var hud = world._hud
	hud._ensure_hud_phase2()
	var achievements = hud.open_achievements()
	achievements.panel.get_node("CodexButton").pressed.emit()
	var ui = achievements.get_node("CodexUI")
	app._on_frame(1160, 0, fixture())
	await create_timer(0.5).timeout
	check(ui.matches.size() > 8 and ui.tabs[0].text.contains("%"),"wire snapshot and completion")
	var out := OS.get_environment("CODEX_OUT")
	for dims in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = dims
		for i in 4:
			ui.tabs[i].pressed.emit()
			for frame in 4: await process_frame
			await RenderingServer.frame_post_draw
			check(Rect2(Vector2.ZERO,Vector2(dims)).encloses(ui.panel.get_global_rect()) and ui.matches.size() > 0 and ui.selected == i,"tab %d fits %s" % [i,dims])
			if out:
				var name := "%s-%dx%d.png" % [["monsters","items","maps","titles"][i],dims.x,dims.y]
				check(root.get_texture().get_image().save_png(out.path_join(name)) == OK,name)
	ui.tabs[0].pressed.emit()
	ui.next.pressed.emit()
	check(ui.page == 1,"pagination")
	ui.search.text = "蜘蛛"
	ui.search.text_changed.emit(ui.search.text)
	check(ui.page == 0 and ui.matches.has(0) and ui.matches.size() < 8,"search resets page")
	ui.filter.pressed.emit()
	check(ui.matches.has(0),"first kill filter")
	ui.filter.pressed.emit()
	check(not ui.matches.has(0),"missing filter")
	ui.queue_free()
	await process_frame
	check(achievements.panel.visible,"return to achievements")
	print("codex_verify: ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
