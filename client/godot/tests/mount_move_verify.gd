extends SceneTree

const OUT := "/home/hatch/workspace/mu-game-work/mount2-mech-g345/after/"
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

func capture(tag: String) -> void:
	var image := root.get_texture().get_image()
	check(image.get_size() == root.size and image.save_png(OUT + tag + "-%dx%d.png" % [root.size.x,root.size.y]) == OK, tag)

func run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1280,844)
	var app := root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_name = "暮星"
	app.my_class = 1
	app.map_id = "dungeon"
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await frame()
	var handler = load("res://scripts/net/handlers/world.gd").new(app)
	var data := {"mount":1,"equipped":1,"speed":8.8,"rows":[]}
	world._me.set_tile_instant(5,7)
	app.my_pos = Vector2i(5,7)
	handler.handle_mount(1127,0,data)
	await frame()
	var hud = world._hud
	check(not hud._sprint.visible, "legacy state")
	data.stamina = 60
	data.sprinting = true
	data.speed = 11.0
	handler.handle_mount(1127,0,data)
	await frame()
	check(hud._sprint.visible and hud._sprint.disabled and hud._jump.visible and not hud._jump.disabled and app.walk_speed() == 11.0,"server boost")
	await capture("sprint")
	check(world.is_blocked(6,7), "isolated obstacle")
	handler.handle_entity_move(1009,0,{"mountJump":true,"entityId":1,"speed":8,"path":[{"x":5,"y":7},{"x":7,"y":7}]})
	check(app.my_pos == Vector2i(7,7), "authoritative landing")
	await create_timer(0.5).timeout
	data.stamina = 10
	data.sprinting = false
	data.speed = 8.8
	handler.handle_mount(1127,0,data)
	await frame()
	check(world._me.tile == Vector2i(7,7) and hud._jump.disabled and hud._sprint.disabled, "landed and exhausted")
	await capture("landing")
	root.size = Vector2i(844,390)
	await frame()
	await capture("mobile")
	data.mount = 0
	data.speed = 8.0
	handler.handle_mount(1127,0,data)
	check(not hud._jump.visible and not hud._sprint.visible and world._me.mount_tier == 0, "unseated")
	world.queue_free()
	await frame()
	quit(1 if failures else 0)
