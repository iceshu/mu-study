extends SceneTree

const OUT := "/home/hatch/workspace/verification/ground-other-maps"
var failures := 0

func check(ok: bool, message: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", message])
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func frame() -> void:
	for i in range(5):
		await process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw

func run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var baseline := "--baseline" in OS.get_cmdline_user_args()
	var app := root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_name = "Ground preview"
	var maps: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/map_data.json")).maps
	for mid in ["noria", "dungeon", "bloodcastle", "devilsquare", "lorencia"]:
		var only := ""
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--map="):
				only = arg.trim_prefix("--map=")
		if not only.is_empty() and mid != only:
			continue
		app.map_id = mid
		# Deliberately NOT the spawn: shader must follow map data, not stale arrival state.
		app.my_pos = Vector2i(1, 1)
		var world = load("res://scenes/map.tscn").instantiate()
		root.add_child(world)
		await frame()
		check(world.ground.mesh is PlaneMesh, mid + " playable PlaneMesh")
		var skirt = world.get_node("GroundSkirt")
		# Optional original shader captured from the base revision for reproducible
		# before shots, without reverting source while other tests are running.
		if baseline:
			for arg in OS.get_cmdline_user_args():
				if arg.begins_with("--baseline-shader="):
					var shader := Shader.new()
					shader.code = FileAccess.get_file_as_string(arg.trim_prefix("--baseline-shader="))
					var original := ShaderMaterial.new()
					original.shader = shader
					original.set_shader_parameter("town_center", Vector2(app.my_pos))
					for pair in [["tex_grass", "grass"], ["tex_dirt", "dirt"], ["tex_cobble", "cobble"], ["tex_plaza", "stone_tiles"]]:
						original.set_shader_parameter(pair[0], load("res://assets/textures/%s.png" % pair[1]))
					world.ground.material_override = original
					skirt.material_override = original
		check(skirt.mesh is PlaneMesh and skirt.mesh.size == world.ground.mesh.size + Vector2(128, 128), mid + " skirt 64m")
		var spawn := Vector2(float(maps[mid].spawn.x), float(maps[mid].spawn.y))
		if not baseline and mid != "lorencia":
			var mat: ShaderMaterial = world.ground.material_override
			check(mat.get_shader_parameter("town_center") == spawn, mid + " center from map spawn")
			check(world._road_mask.is_empty(), mid + " no Lorencia road weights")
			var layout: Image = mat.get_shader_parameter("layout").get_image()
			check(layout.get_width() == maps[mid].width and layout.get_height() == maps[mid].height, mid + " layout matches dimensions")
			if mid == "noria":
				check(roundi(layout.get_pixel(40, 12).r * 255) == 12 and roundi(layout.get_pixel(50, 55).r * 255) == 11, "Noria moss village at 40,12, not Lorencia plaza")
			if mid == "dungeon":
				check(roundi(layout.get_pixel(8, 8).r * 255) == 9 and roundi(layout.get_pixel(20, 20).r * 255) == 15, "Dungeon rooms/corridors not radial plaza")
		world.camera_rig.target = null
		world.camera_rig.set_process(false)
		var camera: Camera3D = world.camera_rig.get_node("Camera3D")
		var focus := Vector3(spawn.x, 0, spawn.y + 8)
		camera.global_position = focus + Vector3(-19, 34, 26)
		camera.look_at(focus)
		for size in [Vector2i(1280, 720), Vector2i(844, 390)]:
			root.size = size
			await frame()
			if DisplayServer.get_name() != "headless":
				root.get_texture().get_image().save_png(OUT + "/%s_%s_%dx%d.png" % ["before" if baseline else "after", mid, size.x, size.y])
		# A separate render isolates the actual ground shader from props, UI and sky.
		if not baseline and DisplayServer.get_name() != "headless":
			var view := SubViewport.new()
			view.size = Vector2i(256, 256)
			view.own_world_3d = true
			view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
			root.add_child(view)
			var mesh := MeshInstance3D.new()
			mesh.mesh = world.ground.mesh
			mesh.material_override = world.ground.material_override
			mesh.position = world.ground.position
			view.add_child(mesh)
			var cam := Camera3D.new()
			view.add_child(cam)
			cam.projection = Camera3D.PROJECTION_ORTHOGONAL
			cam.size = 8
			cam.position = Vector3(spawn.x, 30, spawn.y)
			cam.rotation_degrees = Vector3(-90, 0, 0)
			await frame()
			var image := view.get_texture().get_image()
			image.save_png(OUT + "/pixels_" + mid + ".png")
			var colors := {}
			for y in range(64, 192, 2):
				for x in range(64, 192, 2):
					colors[image.get_pixel(x, y).to_html()] = true
			check(colors.size() > 32, mid + " actual center ground textured (%d colors)" % colors.size())
			view.queue_free()
		world.queue_free()
		await frame()
	print("OTHER_GROUND failures=%d (pixel checks require a rendering display)" % failures)
	quit(1 if failures else 0)
