extends SceneTree

# xvfb-run -a godot --path client/godot --audio-driver Dummy --rendering-method gl_compatibility --script res://tests/env_swap4_screenshots.gd

const OUT := "/home/hatch/workspace/verification/env-swap-4"

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	var size := Vector2i(1280, 720)
	root.size = size
	root.content_scale_size = size
	var app := root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_name = "EnvSwap4Shot"
	app.map_id = "lorencia"
	app.my_pos = Vector2i(50, 55)
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	for i in range(16):
		await process_frame
	world.camera_rig.set_process(false)
	world.camera_rig.set_physics_process(false)
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.fov = 42.0
	camera.current = true
	# Plaza overview covering NW green stall, SE plain stall, N campfire, E/W carts.
	var shots := {
		"plaza_all": [Vector3(58, 22, 68), Vector3(50, 1.2, 56)],
		"plaza_close": [Vector3(54, 12, 62), Vector3(50, 1.0, 56)],
	}
	for label in shots:
		camera.position = shots[label][0]
		camera.look_at(shots[label][1])
		for i in range(4):
			await process_frame
		await RenderingServer.frame_post_draw
		var path := "%s/%s_%dx%d.png" % [OUT, label, size.x, size.y]
		var err := root.get_texture().get_image().save_png(path)
		print("SCREENSHOT ", path, " error=", err)
	quit()
