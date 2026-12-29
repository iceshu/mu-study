extends SceneTree

const OUT := "/home/hatch/workspace/mu-game-work/advance-g32/after/"
var failed := false

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	failed = failed or not ok

func frame() -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw

func capture(ui, tag: String) -> void:
	await frame()
	check(Rect2(Vector2.ZERO, Vector2(root.size)).encloses(ui.panel.get_global_rect()), tag + " fits")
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
	var data := {"mount":2,"star":0,"equipped":2,"speed":9.6,"gold":152000,"rows":[],"wings":{"base":403,"from":"恶魔之翼","to":"恶魔之翼Ⅱ","def":18,"damage":25,"absorb":25,"recipe":{"name":"天空之羽","have":8,"count":5,"gold":80000,"rate":40,"pity":4,"failures":2,"failConsume":true}}}
	for i in 4:
		var star: int = [3,7,10,0][i]
		var row := {"id":i+1,"name":["暮林战狼","霜原银狼","幽影魔狼","烈日狼王"][i],"gate":"tower","goal":10,"requirement":"万魔塔通关 10 层","star":star,"speed":10*(i+1)+star,"defense":[1,2,3,5][i]+star,"ready":i<3,"owned":i<3}
		if star < 10:
			row.recipe = {"name":"祝福宝石","have":16,"count":star+1,"gold":2000*(star+1),"rate":90-star*8,"pity":5,"failures":i,"failConsume":true}
		data.rows.append(row)
	handler.handle_mount(1127,0,data)
	var me = world._me
	var scale: float = me._mount.scale.x
	data.star = 7
	data.speed = 10.16
	handler.handle_mount(1127,0,data)
	check(me._mount.scale.x > scale and app.walk_speed() == 10.16,"mounted star refresh")
	app.inventory.apply_sync({"equip":[{"slot":"wings","tplId":403}]})
	var first: float = me._model.get_node("MuWings").scale.x
	app.inventory.apply_sync({"equip":[{"slot":"wings","tplId":413}]})
	check(me._model.get_node("MuWings").scale.x > first,"wings change in place")
	app.inventory.apply_sync({"gold":152000,"slots":[{"slot":0,"tplId":403,"count":1,"lvl":3},{"slot":1,"tplId":207,"count":8}]})
	for size in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = size
		await frame()
		var ui = load("res://scripts/ui/mount_ui.gd").new()
		root.add_child(ui)
		ui.tab.pressed.emit()
		check(not ui.buttons[1].disabled and ui.buttons[2].disabled and ui.buttons[3].disabled,"owned / cap / locked")
		await capture(ui,"mount")
		ui.queue_free()
		await frame()
		var forge = load("res://scripts/ui/enhance_ui.gd").new()
		root.add_child(forge)
		forge.wing_tab.pressed.emit()
		check(forge.confirm.disabled,"require explicit selection")
		forge.select_wing(0)
		check(not forge.confirm.disabled,"synthesis ready")
		await capture(forge,"wings")
		forge.wing_tab.pressed.emit()
		check(not forge.wings and forge.forge_tab.visible,"return to enhance")
		forge.queue_free()
		await frame()
	world.queue_free()
	await frame()
	print("advance_verify: ","FAIL" if failed else "PASS")
	quit(int(failed))
