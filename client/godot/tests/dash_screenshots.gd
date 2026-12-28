extends SceneTree

var output := "/home/hatch/workspace/verification/dash/"
func _initialize() -> void:
	call_deferred("run")
func shot(name_: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(output + name_ + ".png")
func run() -> void:
	var app := root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_pos = Vector2i(50,55)
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	world._controller.set_physics_process(false)
	await create_timer(1.0).timeout
	for size_ in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = size_
		DisplayServer.window_set_size(size_)
		var prefix := "%dx%d-" % [size_.x,size_.y]
		world._me.set_tile_instant(50,55)
		world._skill_cd[1] = 0.0
		world._dash_until = 0
		await create_timer(0.5).timeout
		await shot(prefix+"idle")
		# Slow simulation only for deterministic screenshots on llvmpipe.
		Engine.time_scale = 0.02
		var accepted: bool = world.request_dash(Vector2i.RIGHT)
		print(prefix, "dash accepted=", accepted, " origin=", world._me.tile)
		await create_timer(0.09, false, true).timeout
		Engine.time_scale = 0.0
		await shot(prefix+"mid-dash")
		Engine.time_scale = 0.02
		await create_timer(0.15, false, true).timeout
		Engine.time_scale = 0.0
		await shot(prefix+"landing-cooldown")
		print(prefix, "landing=", world._me.tile, " cooldown=", world.dash_cooldown())
		Engine.time_scale = 1.0
	quit()
