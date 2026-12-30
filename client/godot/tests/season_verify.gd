extends "res://tests/race_verify.gd"

const SEASON_OUT := "/home/hatch/workspace/mu-game-work/season-g89/after/"

func run() -> void:
	DirAccess.make_dir_recursive_absolute(SEASON_OUT)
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
	var rules := {"daily":3,"radius":2,"route":[[50,55],[41,47],[58,47],[58,63],[41,63],[50,55]],"tiers":[{"ms":9500,"gold":8000},{"ms":15000,"gold":4500},{"ms":60000,"gold":2000}]}
	var season := {"month":"2027-01","score":216,"rules":{"points":[10,6,3],"tiers":[{"need":60,"gold":30000},{"need":180,"gold":80000},{"need":360,"gold":160000}]}}
	var race := {"rules":rules,"season":season,"elapsed":0,"next":0,"best":9230,"splits":[],"used":1,"board":[]}
	var data := {"mount":2,"equipped":2,"speed":9.6,"rows":[],"race":race,"stable":{"capacity":6}}
	for size in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = size
		race.season = season
		handler.handle_mount(1127,0,data)
		await frame()
		var ui = world._hud.open_mount()
		ui.race_tab.pressed.emit()
		ui.race.season_tab.button_pressed = true
		await frame()
		check(Rect2(Vector2.ZERO,Vector2(size)).encloses(ui.panel.get_global_rect()) and ui.race.season_tab.is_visible_in_tree() and ui.race.season.score == 216,"season bounds and score")
		check(not ui.race.start.disabled and not ui.race.start.get_global_rect().intersects(ui.race.season_tab.get_global_rect()),"start still accessible")
		var image := root.get_texture().get_image()
		check(image.get_size() == size and image.save_png(SEASON_OUT + "season-%dx%d.png" % [size.x,size.y]) == OK,"capture")
		race.season = null
		handler.handle_mount(1127,0,data)
		check(not ui.race.season_tab.visible,"legacy mount state")
		ui.queue_free()
		await frame()
	world.queue_free()
	await frame()
	print("season_verify: ","PASS" if not failed else "FAIL")
	quit(1 if failed else 0)
