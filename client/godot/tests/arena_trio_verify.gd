extends SceneTree

var failures := 0

func check(ok: bool, title: String) -> void:
	print("PASS " if ok else "FAIL ", title)
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func capture(view: Control, phase: String) -> void:
	for dims in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = dims
		for i in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		check(Rect2(Vector2.ZERO, Vector2(dims)).encloses(view.get_global_rect()), "%s fits %s" % [phase,dims])
		var dir := OS.get_environment("ARENA_OUT")
		if dir:
			check(root.get_texture().get_image().save_png(dir.path_join("trio-%s-%d.png" % [phase,dims.x])) == OK, "saved")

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
	app._on_frame(1119, 0, {"points":1190,"choices":[],"fee":5000})
	ui.trio.pressed.emit()
	var view = ui.get_node("ArenaTrio")
	var units := []
	for i in 9:
		units.append({"name":["青岚","赤羽","暮光之刃","猎星","流火","霜月","破军","寒星","星辰"][i],"power":13250+i*330,"class":1+i%3})
	var state := {"month":"2027-01","revision":8,"points":76,"peak":84,"used":2,"daily":5,
		"tiers":[{"name":"青铜","at":10,"gold":5000},{"name":"白银","at":60,"gold":15000},{"name":"黄金","at":180,"gold":35000},{"name":"钻石","at":400,"gold":80000}],
		"offer":{"captain":units[8],"allies":units.slice(0,4),"enemies":units.slice(4,8),"block":1}}
	app._on_frame(1119,0,{"trio":state})
	check(not ui.panel.visible and view.slots[1].disabled and view.action.disabled, "rival ban locked")
	for i in [0,2,4,6]:
		view.slots[i].pressed.emit()
	check(not view.action.disabled and view._request() == {"action":"trioFight","revision":8,"month":"2027-01","ban":1,"focus":3,"picks":[1,3]}, "draft command")
	await capture(view,"draft")
	view.slots[4].pressed.emit()
	check(view.focus == 0 and view.action.disabled, "unban clears focus")
	state.erase("offer")
	state.battle = {"units":[units[8],units[0],units[2],units[5],units[6],units[7]],"frames":[[400,360,380,400,440,420],[310,0,380,290,0,380],[192,0,165,0,0,0]],"win":true,"delta":10}
	state.points = 86
	state.peak = 86
	state.used = 3
	app._on_frame(1119,0,{"trio":state})
	view._process(1.0)
	view._process(1.0)
	check(view.frame == 2 and not view.slots[0].visible and app.arena_state.fee == 5000, "server replay and solo isolation")
	await capture(view,"result")
	state.used = 5
	app._on_frame(1119,0,{"trio":state})
	check(view.action.disabled,"day limit")
	print("arena_trio_verify: ","PASS" if not failures else "FAIL")
	quit(1 if failures else 0)
