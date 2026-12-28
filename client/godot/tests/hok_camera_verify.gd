extends SceneTree

# A/B Honor-of-Kings camera capture + hero screen-height measurement.
# xvfb-run -a godot --path client/godot --audio-driver Dummy --rendering-method gl_compatibility --resolution 1280x720 --script res://tests/hok_camera_verify.gd
const OUT_DIR := "/home/hatch/workspace/verification/hok-camera"
var failures := 0

func check(ok: bool, message: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", message])
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	root.size = Vector2i(1280, 720)
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	var app := root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_name = "镜头对照"
	app.my_class = 1
	app.map_id = "lorencia"
	app.my_pos = Vector2i(50, 55)
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	for _i in range(12):
		await process_frame
	await create_timer(2.0).timeout

	var rig = world.camera_rig
	check(rig != null and rig._cam != null, "camera rig present")
	check(is_equal_approx(rig.yaw_deg, -45.0), "yaw stays -45")
	check(is_equal_approx(rig.distance, 22.0), "default distance 22")
	check(is_equal_approx(rig.pitch_deg, 50.0), "default pitch 50")
	check(is_equal_approx(rig._cam.fov, 45.0), "default FOV 45")
	check(is_equal_approx(rig.max_distance, 26.0), "max_distance 26")
	check(is_equal_approx(rig.min_distance, 6.0), "min_distance 6")
	check(is_equal_approx(rig.look_ahead, 2.0), "look_ahead 2 tiles")
	check(not DisplayServer.is_touchscreen_available() or rig.lock_orbit, "lock_orbit matches touchscreen")

	# Before: old 16 / 38° / FOV 30, no look-ahead (true previous framing).
	_apply_framing(rig, 16.0, 38.0, 30.0, 0.0)
	await create_timer(1.2).timeout
	await RenderingServer.frame_post_draw
	var before_path := OUT_DIR.path_join("camera_before.png")
	check(root.get_texture().get_image().save_png(before_path) == OK, "before screenshot: " + before_path)
	var before := _measure_hero(rig._cam, world._me)
	print("HERO_BEFORE ", JSON.stringify(before))

	# After: new 22 / 50° / FOV 45, look_ahead 2.
	_apply_framing(rig, 22.0, 50.0, 45.0, 2.0)
	await create_timer(1.2).timeout
	await RenderingServer.frame_post_draw
	var after_path := OUT_DIR.path_join("camera_after.png")
	check(root.get_texture().get_image().save_png(after_path) == OK, "after screenshot: " + after_path)
	var after := _measure_hero(rig._cam, world._me)
	print("HERO_AFTER ", JSON.stringify(after))

	check(after["fraction"] > 0.08 and after["fraction"] < 0.28, "after hero fraction in a MOBA-readable band")
	check(after["fraction"] < before["fraction"] - 0.05, "after hero is smaller than before")
	check(after["center_y"] > 0.50, "hero sits below screen center")

	# Pinch does not require a mouse and stays inside zoom limits.
	var mag := InputEventMagnifyGesture.new()
	rig._target_distance = 22.0
	mag.factor = 1.1
	rig._unhandled_input(mag)
	check(is_equal_approx(rig._target_distance, 20.8), "pinch-in 10% == one wheel notch")
	rig.lock_orbit = true
	var yaw0: float = rig._target_yaw
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(500, 500)
	rig._orbiting = true
	rig._unhandled_input(motion)
	check(is_equal_approx(rig._target_yaw, yaw0), "locked orbit ignores mouse motion")
	rig.lock_orbit = false

	world.queue_free()
	await process_frame
	print("hok_camera_verify: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)

func _apply_framing(rig, dist: float, pitch: float, fov: float, ahead: float) -> void:
	rig.look_ahead = ahead
	rig.distance = dist
	rig._target_distance = dist
	rig.pitch_deg = pitch
	rig._target_pitch = pitch
	rig.yaw_deg = -45.0
	rig._target_yaw = -45.0
	rig.fov_deg = fov
	rig._cam.fov = fov
	rig._update_rig(0.0)

func _measure_hero(cam: Camera3D, hero: Node3D) -> Dictionary:
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(hero, meshes)
	var vp: Vector2 = root.get_visible_rect().size
	var min_y := INF
	var max_y := -INF
	var min_x := INF
	var max_x := -INF
	var used := 0
	for mesh in meshes:
		if not is_instance_valid(mesh) or mesh.mesh == null or not mesh.is_visible_in_tree():
			continue
		# Skip the foot ring / non-body overlays: only the character model.
		if mesh.name.begins_with("Foot") or mesh == hero.get_node_or_null("_foot_ring"):
			continue
		var local: AABB = mesh.get_aabb()
		for i in range(8):
			var corner: Vector3 = mesh.global_transform * local.get_endpoint(i)
			if cam.is_position_behind(corner):
				continue
			var s: Vector2 = cam.unproject_position(corner)
			min_y = minf(min_y, s.y)
			max_y = maxf(max_y, s.y)
			min_x = minf(min_x, s.x)
			max_x = maxf(max_x, s.x)
			used += 1
	var height: float = 0.0 if used == 0 else max_y - min_y
	var fraction: float = 0.0 if vp.y <= 0.0 else height / vp.y
	var center_y: float = 0.5 if used == 0 else ((min_y + max_y) * 0.5) / vp.y
	return {
		"fraction": fraction,
		"px_height": height,
		"center_y": center_y,
		"min_y": min_y,
		"max_y": max_y,
		"vp": [vp.x, vp.y],
		"corners": used,
	}

func _collect_meshes(node: Node, out: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		out.append(node)
	for child in node.get_children():
		_collect_meshes(child, out)
