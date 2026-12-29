extends SceneTree

const OUT := "/home/hatch/workspace/mu-game-work/tame-g42/after/"
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok: failures += 1

func frame() -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw

func run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app := root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_name = "暮星"
	app.my_class = 1
	app.map_id = "lorencia"
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await frame()
	var data := {"mount":3,"equipped":3,"speed":9.84,"rows":[],"stable":{"active":1,"capacity":4,"used":2,"daily":3,"have":12,"item":"祝福宝石","list":[
		{"id":1,"name":"夜风","skin":3,"speed":23,"defense":5},
		{"id":2,"name":"霜原银狼","skin":2,"speed":16,"defense":3},
		{"id":3,"name":"赤焰","skin":4,"speed":28,"defense":6}]}}
	for i in 4:
		data.rows.append({"id":i+1,"name":["暮林战狼","霜原银狼","幽影魔狼","烈日狼王"][i],"gate":"tower","goal":10,"requirement":"万魔塔通关 10 层","speed":10*(i+1),"defense":i+1,"ready":false,"owned":false})
	load("res://scripts/net/handlers/world.gd").new(app).handle_mount(1127,0,data)
	var pos: Vector2i = world._me.tile
	world._on_aoi_spawn([{"id":89001,"kind":"monster","wild":2,"name":"野生·霜原银狼","x":pos.x+2,"y":pos.y,"hp":70,"maxHp":70,"tplId":4}])
	world._scan_wild()
	check(world._capture_button.visible and world._capture_button.disabled,"healthy wild blocked")
	world._entities[89001].set_server_hp(21,70)
	world._scan_wild()
	check(not world._capture_button.disabled and world._wild_id == 89001,"nearby low HP capture")
	world._on_aoi_despawn([89001])
	world._scan_wild()
	check(not world._capture_button.visible,"despawn clears capture")
	var ui = world._hud.open_mount()
	check(ui.buttons[2].disabled,"captured skin does not unlock regular tier")
	ui.stable_tab.pressed.emit()
	for size in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = size
		await frame()
		check(Rect2(Vector2.ZERO,Vector2(size)).encloses(ui.panel.get_global_rect()) and ui.stable.visible,"stable fits %s" % size)
		for b in ui.stable.get_children(): check(ui.panel.get_global_rect().encloses(b.get_global_rect()),b.text)
		check(root.get_texture().get_image().save_png(OUT+"stable-%dx%d.png" % [size.x,size.y])==OK,"screenshot")
	ui.stable.get_child(0).pressed.emit()
	await frame()
	check(ui.stable.get_child(0) is LineEdit,"rename editor")
	ui.stable.refresh(data)
	await frame()
	ui.stable.get_child(5).pressed.emit()
	await frame()
	check(ui.stable.releasing==2,"confirm before release")
	world.queue_free()
	await frame()
	print("tame_verify: ","PASS" if failures==0 else "FAIL")
	quit(1 if failures else 0)
