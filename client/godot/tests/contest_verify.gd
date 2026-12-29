extends SceneTree

const OUT := "/home/hatch/workspace/mu-game-work/contest-g51/after/"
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
	app.my_name = "星河"
	app.my_entity_id = 1
	app.map_id = "lorencia"
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await process_frame
	await process_frame
	world._hud._ensure_hud_phase2()
	var daily = world._hud.open_daily()
	daily.panel.get_node("Contest").pressed.emit()
	var ui = daily.get_node("ContestUI")
	var data := {"week":"2026-12-28","remaining":302100,"gold":[50000,30000,20000,10000,10000],"msg":"","boards":[]}
	for i in 4:
		var rows := []
		for j in 5:
			var scores := [183250-j*22500,230-j*17,30218+j*1291,322-j*47]
			rows.append({"rank":j+1,"name":["晨曦之翼","星河","月下猎手","北境旅人","暮色"][j],"score":scores[i]})
		data.boards.append({"top":rows,"me":rows[1]})
	app._dispatch_frame(1181,1,JSON.parse_string(JSON.stringify(data)))
	for i in 4:
		ui.tabs[i].pressed.emit()
		check(ui.values[0].text==["183.250 kg","230 份","30.218 秒","322 分"][i] and ui.note.text.contains("第 2 名"),"metrics and personal rank %d" % i)
	for dims in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = dims
		ui.tabs[0 if dims.x==1280 else 2].pressed.emit()
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		check(Rect2(Vector2.ZERO,Vector2(dims)).encloses(ui.panel.get_global_rect()),"panel fits")
		for b in ui.panel.get_children():
			if b is Button: check(ui.panel.get_global_rect().encloses(b.get_global_rect()) and b.get_global_rect().size.y>=44,"touch target "+b.text)
		var img := root.get_texture().get_image()
		check(img.get_size()==dims and img.save_png(OUT+"contest_%dx%d.png" % [dims.x,dims.y])==OK,"capture")
	data.boards[2] = {"top":[],"me":{"rank":0,"score":0}}
	app._dispatch_frame(1181,2,data)
	check(ui.names[0].text=="虚位以待" and ui.note.text.contains("未上榜") and ui.prizes[0].text=="+50000","live update clears old ranks")
	ui.panel.get_node("Close").pressed.emit()
	await process_frame
	check(daily.panel.visible,"back to daily")
	print("contest_verify: ","PASS" if failures==0 else "FAIL")
	quit(0 if failures==0 else 1)
