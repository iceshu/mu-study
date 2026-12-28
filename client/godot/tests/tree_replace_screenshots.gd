extends SceneTree

# Same fixed cameras for before/after; -- <before|after> <width> <height>.
func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var phase := args[0]
	var size := Vector2i(int(args[1]), int(args[2]))
	root.size = size
	root.content_scale_size = size
	var app := root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_pos = Vector2i(50, 55)
	var world = load("res://scenes/map.tscn").instantiate()
	if phase == "before":
		world.set_script(load("res://tests/_tree_baseline_world.gd"))
	root.add_child(world)
	for i in range(2):
		await process_frame
	world.camera_rig.set_process(false)
	world.camera_rig.set_physics_process(false)
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.fov = 40.0
	camera.current = true
	var shots := {
		"plaza": [Vector3(67, 30, 81), Vector3(48, 1, 55)],
		"forest": [Vector3(77, 15, 48), Vector3(64, 1.5, 39)]
	}
	for label in shots:
		camera.position = shots[label][0]
		camera.look_at(shots[label][1])
		await process_frame
		await RenderingServer.frame_post_draw
		var path := "/home/hatch/workspace/verification/tree-replace/%s_%s_%dx%d.png" % [phase, label, size.x, size.y]
		var err := root.get_texture().get_image().save_png(path)
		print("SCREENSHOT ", path, " error=", err)
	quit()
