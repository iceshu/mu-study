extends SceneTree

var failures := 0

func check(ok: bool, what: String) -> void:
	print("PASS " if ok else "FAIL ",what)
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func capture(view:Control,phase:String) -> void:
	for dims in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = dims
		for i in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		check(Rect2(Vector2.ZERO,Vector2(dims)).encloses(view.get_global_rect()),"%s fits %s" % [phase,dims])
		var dir := OS.get_environment("ARENA_OUT")
		if dir:
			check(root.get_texture().get_image().save_png(dir.path_join("five-%s-%d.png" % [phase,dims.x]))==OK,"saved")

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app = root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_name = "星辰"
	app.map_id = "lorencia"
	app.my_pos = Vector2i(50,55)
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await process_frame
	var hud = world._hud
	hud._ensure_hud_phase2()
	hud.open_menu()
	await process_frame
	hud._arena_button.pressed.emit()
	var ui = hud.get_node("ArenaUI")
	app._on_frame(1119,0,{"points":1190,"choices":[],"fee":5000})
	ui.five.pressed.emit()
	var view = ui.get_node("ArenaFive")
	var names := ["苍穹","青岚","赤羽","夜歌","霜月","守擂者","流火","破军","寒星","暮刃"]
	var units := []
	var top := []
	for i in 10:
		units.append({"name":names[i],"class":1+i%3,"power":8600+157*i})
		if i<5:
			top.append({"name":names[i],"points":710-80*i,"title":"五军战神" if i<2 else "破阵统帅"})
	var m := {"id":182,"name":"苍穹","mine":false,"seconds":27,"ticket":0,"winner":0,"delta":0,"battle":{"units":units}}
	var s := {"points":252,"wins":15,"title":"破阵统帅","previous":"先锋骑士","month":"2027-01","used":2,"daily":5,"gold":52100,"stake":1000,"matches":[m],"top":top,"revision":12}
	app._on_frame(1119,0,{"five":s})
	view.controls[4].pressed.emit()
	check(view.formation==3,"formation")
	await capture(view,"rank")
	view.controls[1].pressed.emit()
	check(view.watching and view.controls.size()==6,"spectator markets")
	await capture(view,"bet")
	m.ticket=1
	app._on_frame(1119,0,{"five":s})
	check(view.controls.size()==4,"no duplicate bet")
	m.winner=1
	m.delta=20
	m.battle.frames=[[300,300,300,300,300,300,300,300,300,300],[105,241,193,210,90,0,50,0,210,180],[105,141,93,210,90,0,0,0,0,0]]
	app._on_frame(1119,0,{"five":s})
	view.elapsed=2
	await capture(view,"replay")
	check(view.controls.size()==5,"replay only")
	view.controls[0].pressed.emit()
	check(ui.panel.visible,"return")
	quit(1 if failures else 0)
