extends SceneTree

const OUT := "/home/hatch/workspace/mu-game-work/race-g50/after/"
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
	var rules := {"daily":3,"radius":2,"route":[[50,55],[41,47],[58,47],[58,63],[41,63],[50,55]],"tiers":[{"ms":9500,"gold":8000},{"ms":15000,"gold":4500},{"ms":60000,"gold":2000}]}
	var race := {"rules":rules,"elapsed":0,"next":0,"best":12300,"splits":[0,2200,4900,7600,10200,12300],"used":1,"board":[{"name":"夜风","ms":9340},{"name":"暮星","ms":12300},{"name":"银月骑士","ms":14830}]}
	var data := {"mount":2,"equipped":2,"speed":9.6,"rows":[],"race":race,"stable":{"capacity":6}}
	var hud = world._hud.get_node("RaceHUD")
	for size in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = size
		handler.handle_mount(1127,0,data)
		await frame()
		var ui = world._hud.open_mount()
		ui.race_tab.pressed.emit()
		await frame()
		check(Rect2(Vector2.ZERO,Vector2(size)).encloses(ui.panel.get_global_rect()) and ui.race.visible and not ui.race.start.disabled,"race bounds & eligibility")
		await capture("race")
		race.used = 3
		handler.handle_mount(1127,0,data)
		check(ui.race.start.disabled,"cap")
		race.used = 1
		handler.handle_mount(1127,0,data)
		ui.race.start.pressed.emit()
		race.next = 1
		handler.handle_mount(1127,0,data)
		await frame()
		check(not is_instance_valid(ui) and hud.visible and hud.ghost.visible and hud._pace(3550) == Vector2(49.5,47),"race starts & interpolates pace")
		await capture("pace")
		race.next = 0
		handler.handle_mount(1127,0,data)
		check(not hud.visible and not hud.ghost.visible,"race ends")
	world.queue_free()
	await frame()
	print("race_verify: ","PASS" if not failed else "FAIL")
	quit(1 if failed else 0)
