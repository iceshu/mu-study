extends SceneTree
const PlazaCam = preload("res://tests/plaza_camera.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var app := root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_pos = Vector2i(50, 50)
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	for _i in range(8):
		await process_frame
	var sx := float(app.my_pos.x)
	var sz := float(app.my_pos.y)
	var sol: Dictionary = PlazaCam.solve(world, sx, sz)
	PlazaCam.apply(world.camera_rig, sol)
	await process_frame
	await process_frame

	var cam: Camera3D = world.camera_rig.get_node("Camera3D")
	var pts := [Vector3(50.0, 14.0, 54.0), Vector3(44.0, 10.0, 50.0), Vector3(56.0, 8.0, 60.0)]
	for i in range(pts.size()):
		var mesh := SphereMesh.new()
		mesh.radius = 0.35
		mesh.height = 0.7
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(1, 0, 1)
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mesh.material = mat
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.position = pts[i]
		world.add_child(mi)
	await process_frame
	await process_frame
	for i in range(pts.size()):
		print("MARKER ", i, " world=", pts[i], " screen=", cam.unproject_position(pts[i]))
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png("/home/hatch/workspace/screenshots/batch_integration/_marker.png")
	print("MARKER saved")
	quit()
