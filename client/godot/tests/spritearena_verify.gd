extends SceneTree

const OUT := "/home/hatch/workspace/mu-game-work/sprite2-g264/after/"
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
	check(image.get_size() == root.size and image.save_png(OUT + tag + "-%dx%d.png" % [root.size.x,root.size.y]) == OK,tag)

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
	var a := {"daily":5,"left":3,"points":360,"rank":6,"serial":18,"ticket":3245,"gain":20,"loss":8,"gold":1500,"consolation":300,"replay":"",
		"rival":{"name":"月影行者","level":15,"id":2,"stage":2,"quality":3,"points":384},
		"top":[{"name":"流火","points":616},{"name":"银翼之风","points":568},{"name":"冰原旅人","points":456}]}
	var data := {"active":1,"cap":20,"radius":2,"rows":[],"stage":2,"stages":[],"arena":a}
	for i in 4:
		data.rows.append({"id":i+1,"name":["烬羽","霜盾","星语","流金"][i],"level":17,"gold":500,"gems":1,"quality":3,"stage":2,"bonus":22,"ready":true})
	handler.handle_sprites(1130,0,data.duplicate(true))
	world._hud._sprite_button.pressed.emit()
	await frame()
	var ui = world._hud.get_node("SpriteUI")
	ui.tabs[4].pressed.emit()
	await frame()
	check(ui.buttons[0].disabled and not ui.buttons[1].disabled,"first challenge")
	check(ui._arena_power(data.rows[0])==60 and ui._arena_power(a.rival)==56,"base power before guard, counter and variance")
	var empty := data.duplicate(true)
	empty.active = 0
	empty.arena.rival.id = 0
	ui._update(empty.duplicate(true))
	check(ui.buttons[1].disabled and ui.buttons[1].text=="请先激活","activation before matchmaking")
	empty.active = 1
	ui._update(empty)
	check(ui.buttons[1].disabled and ui.buttons[1].text=="暂无对手" and ui.buttons[3].text=="刷新","wait for ladder refresh")
	a.serial += 1
	a.left -= 1
	a.points += 20
	a.replay = "胜利 · 对战 月影行者\n01   镜像突袭    造成 63    承受 55\n02   镜像格挡    造成 43    承受 36\n03   镜像反击    造成 59    承受 67\n04   镜像突袭    造成 62    承受 54\n05   镜像格挡    造成 44    承受 39\n积分 +20    金币 +1500"
	handler.handle_sprites(1130,1,data.duplicate(true))
	await frame()
	check(ui.replay,"result opens replay")
	for size in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = size
		await frame()
		check(Rect2(Vector2.ZERO,Vector2(size)).encloses(ui.panel.get_global_rect()),"panel fits")
		for b in ui.tabs+ui.buttons: check(ui.panel.get_global_rect().encloses(b.get_global_rect()),"button fits")
		await capture("replay")
		ui.buttons[0].pressed.emit()
		await frame()
		check(not ui.replay,"back to ladder")
		await capture("ladder")
		ui.buttons[0].pressed.emit()
		await frame()
	a.left = 0
	handler.handle_sprites(1130,2,data)
	check(ui.buttons[1].disabled,"daily limit")
	world.queue_free()
	await frame()
	print("spritearena_verify: ","PASS" if not failed else "FAIL")
	quit(1 if failed else 0)
