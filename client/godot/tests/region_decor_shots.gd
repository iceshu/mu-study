extends Node
## Capture the medium CameraFollow preset and an orthographic overview.
## Optional: MU_SHOT_MAP, MU_SHOT_POINTS="40,12;56,28;72,40", MU_VERIFY_OUT.

var output := OS.get_environment("MU_VERIFY_OUT")
var saved := 0

func _ready() -> void:
	call_deferred("run")

func finish(error := "") -> void:
	print("region_decor_shots: %s (%d captures) %s" % ["PASS" if error.is_empty() else "FAIL", saved, error])
	get_tree().quit(0 if error.is_empty() else 1)

func capture(filename: String) -> bool:
	# Only rasterize the actual captures, not the camera settling frames.
	RenderingServer.render_loop_enabled = true
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	RenderingServer.render_loop_enabled = false
	if not image or image.get_size() != Vector2i(1280, 720):
		return false
	if image.save_png(output.path_join(filename)) != OK:
		return false
	saved += 1
	print("SAVED ", filename)
	return true

func run() -> void:
	var map_id := OS.get_environment("MU_SHOT_MAP")
	var pts_env := OS.get_environment("MU_SHOT_POINTS")
	if map_id.is_empty():
		map_id = "loren"
	if pts_env.is_empty():
		pts_env = "40,12;56,28;72,40"
	if output.is_empty():
		output = "user://region_decor_shots"
	if DisplayServer.get_name() == "headless" or DirAccess.make_dir_recursive_absolute(output) != OK:
		finish("requires a renderer and writable output directory")
		return
	var points: Array[Vector2i] = []
	for s in pts_env.split(";"):
		var xy := s.split(",")
		if xy.size() != 2 or not xy[0].is_valid_int() or not xy[1].is_valid_int():
			finish("invalid MU_SHOT_POINTS: " + pts_env)
			return
		points.append(Vector2i(int(xy[0]), int(xy[1])))
	reparent(get_tree().root)
	get_tree().current_scene = null
	GameApp.offline = true
	var p0 := points[0]
	GameApp._apply_map_change({"mapId": map_id, "entityId": 1, "x": p0.x, "y": p0.y})
	while GameApp.transitioning:
		await get_tree().process_frame
	var world := get_tree().current_scene
	if not world or not world.camera_rig or not world._me:
		finish("map did not initialize")
		return
	RenderingServer.render_loop_enabled = false
	for i in range(30):
		await get_tree().process_frame
	for ev in world._entities.values():
		for step in range(5000):
			if ev.visuals_ready:
				break
			ev.build_visual_step()
		if not ev.visuals_ready:
			finish("offline preview did not finish")
			return
	if map_id == "loren" and (not world._props_root.find_child("TrialRidge_*", true, false) or not world._props_root.find_child("TrialLava_*", true, false)):
		finish("missing Loren ridges or lava")
		return
	get_window().size = Vector2i(1280, 720)
	get_tree().root.content_scale_size = Vector2i(1280, 720)
	await get_tree().process_frame
	var rig: CameraFollow = world.camera_rig
	rig.apply_height_preset(1, false)
	rig._cam.current = true
	world._me.show()
	for point in points:
		GameApp.my_pos = point
		world._me.set_tile_instant(point.x, point.y)
		rig.global_position = world._me.global_position
		for frame in range(45):
			rig._update_rig(1.0 / 60.0)
			await get_tree().process_frame
		var fn := "%s-default-%d-%d.png" % [map_id, point.x, point.y]
		if not await capture(fn):
			finish("cannot capture " + fn)
			return
	world.get_node("UI").hide()
	var camera := Camera3D.new()
	world.add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.current = true
	camera.position = Vector3(40, 90, 108)
	camera.look_at(Vector3(40, 0, 44))
	camera.size = 76
	for i in range(3):
		await get_tree().process_frame
	if not await capture(map_id + "-overview.png"):
		finish("cannot capture overview")
		return
	print("REGION_DECOR_SHOTS DONE")
	finish()
