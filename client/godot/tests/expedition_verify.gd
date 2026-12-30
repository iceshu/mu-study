extends SceneTree

const OUT := "/home/hatch/workspace/mu-game-work/expedition-g98/after/"
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ",label)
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
	var handler = load("res://scripts/net/handlers/world.gd").new(app)
	var pets := {"collection":{"active":0,"levels":[10,5,3,1],"eggs":2},"bonus":10,
		"rules":{"names":["焰羽","霜翎","暮星","曦光"],"cap":10,"defense":2,"step":3,"feed":800}}
	var routes := [{"name":"林海巡查","seconds":900,"gold":350,"essence":1,"fee":0},
		{"name":"雪原寻踪","seconds":3600,"gold":1200,"essence":3,"fee":6000},
		{"name":"龙巢探宝","seconds":10800,"gold":3200,"essence":8,"fee":18000}]
	var trips := [{"agent":1,"ready":9999,"serial":1,"seconds":900,"gold":350,"essence":1,"unlocked":false},
		{"agent":5,"ready":11324,"serial":2,"seconds":3600,"gold":1200,"essence":3,"unlocked":true},
		{"agent":0,"ready":0,"serial":0,"unlocked":false}]
	var ex := {"now":10000,"available":[2,3,4],"routes":routes,"trips":trips,"gold":23800}
	var data := {"active":0,"stages":[],"rows":[],"pets":pets,"expedition":ex}
	for size in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = size
		handler.handle_sprites(1130,0,JSON.parse_string(JSON.stringify(data)))
		await frame()
		world._hud._sprite_button.pressed.emit()
		await frame()
		var ui = world._hud.get_node("SpriteUI")
		ui.tabs[6].pressed.emit()
		await frame()
		check(Rect2(Vector2.ZERO,Vector2(size)).encloses(ui.panel.get_global_rect()),"panel fits")
		check(ui.buttons.size()==6 and ui.buttons[3].text=="领取战利品" and ui.buttons[4].disabled and ui.buttons[5].text.contains("18000"),"claim, countdown, unlock")
		for b in ui.tabs+ui.buttons:
			check(ui.panel.get_global_rect().encloses(b.get_global_rect()),"button inside")
		var image := root.get_texture().get_image()
		check(image.get_size()==size and image.save_png(OUT+"expedition-%dx%d.png" % [size.x,size.y])==OK,"capture")
		ui.trip_tick -= 1324000
		await frame()
		check(not ui.buttons[4].disabled,"timer expires")
		var idle := data.duplicate(true)
		idle.expedition.trips[0] = trips[2]
		idle.expedition.available = [1,2,3,4,5]
		handler.handle_sprites(1130,1,idle)
		ui.buttons[4].pressed.emit()
		await frame()
		check(ui.buttons[5].text.contains("佣兵"),"select mercenary")
		ui.queue_free()
		await frame()
	world.queue_free()
	await frame()
	print("expedition_verify: ","PASS" if not failures else "FAIL")
	quit(1 if failures else 0)
