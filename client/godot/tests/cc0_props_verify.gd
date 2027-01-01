extends SceneTree
## MU_VERIFY_OUT: destination directory for the two viewport sizes.
var world
var out := OS.get_environment("MU_VERIFY_OUT")
var failures := 0

func _initialize():
	call_deferred("run")

func run():
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app = root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_class = 1
	for town in ["lorencia", "noria", "dungeon"]:
		app.map_id = town
		world = load("res://scenes/map.tscn").instantiate()
		root.add_child(world)
		world.camera_rig.target = null
		world.camera_rig.set_process(false)
		world.get_node("UI").hide()
		for i in 5: await process_frame
		var center: Vector3 = world._me.position
		print(town, center)
		match town:
			"lorencia":
				await shot(town, center + Vector3(-1, 1, -2), Vector3(6, 19, 19))
				await animals()
			"noria": await shot(town, center + Vector3(0, 1, 2), Vector3(2, 13, 16))
			"dungeon": await shot(town, center + Vector3(2, 0, 1), Vector3(-2, 11, 9))
		world.queue_free()
		await process_frame
	print("cc0_props_verify: ", "PASS" if failures == 0 else "FAIL")
	quit(int(failures > 0))

func animals():
	for other in world._entities.values(): other.hide()
	world._props_root.hide()
	var center := Vector3(50, 0, 55)
	var riders := []
	var models := {}
	for i in 4:
		var v = load("res://scripts/game/entity_view.gd").new()
		world.add_child(v)
		v.setup_logical(810+i, "", 0, 0, 0, 1)
		for step in 700:
			if v.build_visual_step(): break
		v.position = center + Vector3((i-1.5)*3.4, 0, 0)
		v.position.y = world.height_at(v.position.x, v.position.z)
		v._target_yaw = .86
		v.set_mount(i+1)
		v._play_walk()
		riders.append(v)
	await process_frame
	await process_frame
	for v in riders:
		if v._mount.player.current_animation != "Walk" or not v._mount.rider: failures += 1
		models[v._mount.get_child(0).scene_file_path] = true
		v._play_idle()
	await shot("mounts", center + Vector3.UP*1.35, Vector3(0, 3, 11))
	for i in 4:
		var v = riders[i]
		if v._mount.player.current_animation != "Idle": failures += 1
		var rig: Skeleton3D = v._mount.rider
		var hip: Vector3 = v.to_local(rig.global_transform * rig.get_bone_global_pose(rig.find_bone("hips")).origin)
		var back: float = v._mount.idle_height + v._mount.RIDER_HIP
		print("tier ", i+1, " rider hip ", hip, " saddle ", back)
		if absf(hip.y - back) > .12 or absf(hip.z) > .15: failures += 1
		v.set_mount(0)
		v._target_yaw = .22
		v.set_companion(i+1, 1)
		v._sync_pet({"pets":{"collection":{"active":i+1}}})
		for follower in [v.pet, v.companion]:
			models[follower.creature.get_child(0).scene_file_path] = true
	if models.size() != 12: failures += 1
	await shot("followers", center + Vector3.UP, Vector3(0, 2.6, 11))

func shot(label: String, focus: Vector3, offset: Vector3):
	var cam := root.get_camera_3d()
	cam.fov = 42
	cam.global_position = focus + offset
	cam.look_at(focus)
	for size in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = size
		for i in 3: await process_frame
		await RenderingServer.frame_post_draw
		if out.is_empty(): continue
		var im := root.get_texture().get_image()
		if im.get_size() != size or im.save_png(out.path_join("%s-%dx%d.png" % [label,size.x,size.y])) != OK:
			failures += 1
