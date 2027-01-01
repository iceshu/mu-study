extends SceneTree

const OUT := "/home/hatch/workspace/mu-game-work/mount-g212/after/"
var failed := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok: failed += 1

func frame() -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw

func capture(tag: String) -> void:
	var image := root.get_texture().get_image()
	check(image.get_size() == root.size and image.save_png(OUT + tag + "-%dx%d.png" % [root.size.x,root.size.y]) == OK, tag)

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
	var handler = load("res://scripts/net/handlers/world.gd").new(app)
	var data := {"mount":2,"equipped":2,"speed":9.6,"rows":[],"stable":{
		"capacity":4,"daily":3,"used":1,"active":0,"item":"祝福宝石","have":2,
		"list":[{"id":7,"name":"冬夜","skin":2,"speed":14,"defense":3},
			{"id":8,"name":"霜原银狼","skin":2,"speed":18,"defense":2},
			{"id":12,"name":"逐日","skin":4,"speed":29,"defense":5}]}}
	var compare = load("res://scripts/ui/mount_compare.gd")
	for i in 4:
		data.rows.append({"id":i+1,"name":["暮林战狼","霜原银狼","幽影魔狼","烈日狼王"][i],"gate":["gold","tower","rank","achievement"][i],"goal":[5000,10,10,15][i],"requirement":["5000 金币","万魔塔通关 10 层","竞技场胜后前 10 名","成就 · 终焉裁决"][i],"speed":10*(i+1),"defense":[1,2,3,5][i],"ready":i<3,"owned":i<2})
	handler.handle_mount(1127,0,data)
	var me = world._me
	var camera: Camera3D = world.camera_rig.get_node("Camera3D")
	world.camera_rig.set_process(false)
	world.camera_rig.target = null
	var focus: Vector3 = me.global_position + Vector3.UP * 1.45
	camera.global_position = focus + Vector3(-6,3,3)
	camera.look_at(focus)
	await frame()
	check(me.mount_tier == 2 and me._model.position.y > 0 and me._mount != null and me._mount.player != null and me._mount.player.current_animation == "Idle" and me._mount.player.has_animation("Walk") and me._mount.rider != null and app.walk_speed() == 9.6,"mounted rider and authoritative speed")
	for size in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = size
		await frame()
		await capture("mounted")
		world._hud._mount_button.pressed.emit()
		await frame()
		var ui = world._hud.get_node("MountUI")
		check(Rect2(Vector2.ZERO,Vector2(size)).encloses(ui.panel.get_global_rect()) and ui.buttons.size()==4 and ui.buttons[1].text=="下骑" and ui.buttons[3].disabled,"panel bounds and gates")
		await capture("panel")
		check(compare.baseline(data) == data.rows[1],"regular mount baseline")
		ui.stable_tab.pressed.emit()
		data.stable.active = 7
		handler.handle_mount(1127,0,data)
		await frame()
		check(ui.stable.visible and compare.baseline(data) == data.stable.list[0],"capture ID takes priority over same skin")
		await capture("stable")
		ui.stable_tab.pressed.emit()
		await frame()
		check(ui.buttons[1].text == "装备", "matching regular skin is not active")
		ui.queue_free()
		data.stable.active = 0
		await frame()
	world._on_aoi_spawn([{"id":70123,"kind":"player","mount":3,"name":"访客","class":1,"x":52,"y":55}])
	check(world._entities[70123].mount_tier==3,"AOI spawn")
	handler.handle_rider(1128,0,{"id":70123,"mount":0})
	check(world._entities[70123].mount_tier==0,"AOI dismiss")
	data.mount=0
	data.speed=8
	handler.handle_mount(1127,0,data)
	check(me._mount==null and me._model.position.y==0 and app.walk_speed()==8,"restore on foot")
	world._on_aoi_spawn([{"id":70124,"kind":"monster","wild":2,"name":"野生·霜原银狼","hp":31,"maxHp":100,"x":me.tile.x+4,"y":me.tile.y}])
	var wolf = world._entities[70124]
	world._scan_wild()
	var button = world._capture_button
	check(button.disabled and "4 格" in button.text,"approach hint")
	wolf.tile = me.tile + Vector2i(3,0)
	world._scan_wild()
	check(button.disabled and "31%" in button.text,"weaken hint")
	wolf.set_server_hp(30,100)
	world._scan_wild()
	check(not button.disabled and "30%" in button.text and data.stable.item in button.text,"capture threshold, chance and cost")
	world.queue_free()
	await frame()
	print("mount_verify: ","PASS" if not failed else "FAIL")
	quit(1 if failed else 0)
