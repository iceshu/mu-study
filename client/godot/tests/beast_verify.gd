extends SceneTree

const OUT := "/home/hatch/workspace/mu-game-work/beast-g111/after/"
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
	var a := {"daily":5,"left":3,"rank":6,"serial":18,"ticket":3245,"gain":24,"loss":8,"gold":2000,"consolation":400,"replay":"",
		"me":{"name":"暮星","mount":"烈日狼王","pet":"星羽","charge":59,"strike":54,"ready":true,"points":360},
		"rival":{"name":"月影行者","mount":"幽影魔狼","pet":"霜灵","charge":50,"strike":52,"ready":true,"points":384},
		"top":[{"name":"流火","points":616},{"name":"银翼之风","points":568},{"name":"冰原旅人","points":456}]}
	var data := {"active":0,"cap":20,"radius":2,"rows":[],"stage":0,"stages":[],"beast":a}
	handler.handle_sprites(1130,0,data.duplicate(true))
	world._hud._sprite_button.pressed.emit()
	await frame()
	var ui = world._hud.get_node("SpriteUI")
	ui.tabs[7].pressed.emit()
	await frame()
	check(ui.buttons[1].disabled and not ui.buttons[2].disabled,"ready without sprite")
	a.serial += 1
	a.left -= 1
	a.me.points += 24
	a.replay = "胜利 · 对战 月影行者\n坐骑冲锋     我方 62    对手 55\n宠物追击     我方 50    对手 54\n神兽合击     我方 144    对手 122\n积分 +24    金币 +2000"
	handler.handle_sprites(1130,1,data.duplicate(true))
	await frame()
	check(ui.beast_report,"result opens replay")
	for size in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = size
		await frame()
		check(Rect2(Vector2.ZERO,Vector2(size)).encloses(ui.panel.get_global_rect()),"panel fits")
		for b in ui.tabs+ui.buttons: check(ui.panel.get_global_rect().encloses(b.get_global_rect()),"button fits")
		await capture("replay")
		ui.buttons[1].pressed.emit()
		await frame()
		check(not ui.beast_report,"back to ladder")
		await capture("ladder")
		ui.buttons[1].pressed.emit()
		await frame()
	for t in [a.me,a.rival]:
		t.ready = false
		a.top = null
		handler.handle_sprites(1130,2,data.duplicate(true))
		await frame()
		check(ui.buttons[2].disabled,"missing team")
		t.ready = true
	a.left = 0
	handler.handle_sprites(1130,3,data)
	check(ui.buttons[2].disabled,"daily limit")
	world.queue_free()
	await frame()
	print("beast_verify: ","PASS" if not failed else "FAIL")
	quit(1 if failed else 0)
