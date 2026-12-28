extends Node

# Offline only. Optional CAMERA_GROUND_OUTPUT and candidate camera overrides.
var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		print("FAIL: ", GameApp.map_id, " ", message)

func _ready() -> void:
	call_deferred("run")

func run() -> void:
	reparent(get_tree().root)
	get_tree().current_scene = null
	var app := get_tree().root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_name = "镜头地面验收"
	var output := OS.get_environment("CAMERA_GROUND_OUTPUT")
	if output.is_empty():
		output = "user://camera_ground"
	check(DirAccess.make_dir_recursive_absolute(output) == OK, "create output directory")
	var report: Array = []
	for map_id in ["lorencia", "devias", "raklion"]:
		app._apply_map_change({"mapId": map_id, "entityId": 1})
		# Loading, first draw and reveal are asynchronous. A single frame can
		# still have no world (or the previous map's disabled world).
		while app.transitioning:
			await get_tree().process_frame
		var world := get_tree().current_scene
		if not world or not world.camera_rig or not world._me:
			check(false, "map did not initialize")
			break
		var rig = world.camera_rig
		if not OS.get_environment("CAMERA_DISTANCE").is_empty():
			rig.distance = float(OS.get_environment("CAMERA_DISTANCE"))
			rig._target_distance = rig.distance
			rig.pitch_deg = float(OS.get_environment("CAMERA_PITCH"))
			rig._target_pitch = rig.pitch_deg
		RenderingServer.render_loop_enabled = false
		await get_tree().create_timer(3.0).timeout
		RenderingServer.render_loop_enabled = true
		var count := 0
		var batches := 0
		var details := world.get_node_or_null("GroundDetails")
		if details:
			check(details.get_parent() == world and details != world._props_root, "ground parent")
			for batch in details.get_children():
				if not batch is MultiMeshInstance3D or not batch.multimesh:
					check(false, "invalid ground batch")
					continue
				check(batch.get_child_count() == 0, "ground batch must be a leaf")
				count += batch.multimesh.instance_count
				batches += 1
		check(count > 0, "ground instances")
		# Measure visible ground footprint via the real camera's screen rays.
		var plane := Plane(Vector3.UP, world._me.position.y)
		var footprint: Array = []
		for uv in [Vector2(0.1, 0.25), Vector2(0.9, 0.25), Vector2(0.9, 0.8), Vector2(0.1, 0.8)]:
			var screen: Vector2 = uv * get_viewport().get_visible_rect().size
			var hit: Variant = plane.intersects_ray(rig._cam.project_ray_origin(screen), rig._cam.project_ray_normal(screen))
			if hit != null:
				footprint.append(hit)
		var footprint_area := 0.0
		for i in range(footprint.size()):
			var a: Vector3 = footprint[i]
			var b: Vector3 = footprint[(i + 1) % footprint.size()]
			footprint_area += a.x * b.z - b.x * a.z
		check(footprint.size() == 4 and absf(footprint_area) > 0, "visible ground footprint")
		check(rig.move_axes().forward.is_normalized(), "forward axis")
		check(rig.move_axes().right.is_normalized(), "right axis")
		check(world._hud != null and world._controller != null, "HUD and controller")
		var row := {"ground_footprint_area": absf(footprint_area) * 0.5, "map": map_id, "distance": rig.distance, "pitch": rig.pitch_deg,
			"fov": rig._cam.fov, "instances": count, "batches": batches,
			"spawn": str(world._me.tile), "camera_height": rig._cam.position.y}
		report.append(row)
		print("CAMERA_GROUND ", JSON.stringify(row))
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			check(get_viewport().get_texture().get_image().save_png(output + "/" + map_id + ".png") == OK, "save PNG")
		# Exercise actual wheel/orbit handlers without changing the captured defaults.
		var wheel := InputEventMouseButton.new()
		wheel.pressed = true
		wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
		for i in range(30):
			rig._unhandled_input(wheel)
		check(is_equal_approx(rig._target_distance, rig.max_distance), "wheel max")
		wheel.button_index = MOUSE_BUTTON_WHEEL_UP
		for i in range(30):
			rig._unhandled_input(wheel)
		check(is_equal_approx(rig._target_distance, rig.min_distance), "wheel min")
		wheel.button_index = MOUSE_BUTTON_RIGHT
		rig._unhandled_input(wheel)
		var motion := InputEventMouseMotion.new()
		motion.relative = Vector2(0, 1000)
		rig._unhandled_input(motion)
		check(is_equal_approx(rig._target_pitch, rig.max_pitch), "orbit max")
		motion.relative.y = -1000
		rig._unhandled_input(motion)
		check(is_equal_approx(rig._target_pitch, rig.min_pitch), "orbit min")
		# Pinch zoom: 10% magnify == one wheel notch (1.2). factor>1 zooms in.
		rig._target_distance = 16.0
		var mag := InputEventMagnifyGesture.new()
		mag.factor = 1.1
		rig._unhandled_input(mag)
		check(is_equal_approx(rig._target_distance, 14.8), "pinch in")
		mag.factor = 0.9
		rig._unhandled_input(mag)
		check(is_equal_approx(rig._target_distance, 16.0), "pinch out")
		rig._target_distance = rig.min_distance
		mag.factor = 1.5
		rig._unhandled_input(mag)
		check(is_equal_approx(rig._target_distance, rig.min_distance), "pinch min")
		rig._target_distance = rig.max_distance
		mag.factor = 0.5
		rig._unhandled_input(mag)
		check(is_equal_approx(rig._target_distance, rig.max_distance), "pinch max")
		# Touch lock: yaw/pitch stay fixed even if orbit events arrive.
		var yaw0: float = rig._target_yaw
		var pitch0: float = rig._target_pitch
		rig.lock_orbit = true
		rig._orbiting = true
		motion.relative = Vector2(400, 400)
		rig._unhandled_input(motion)
		check(is_equal_approx(rig._target_yaw, yaw0), "locked yaw")
		check(is_equal_approx(rig._target_pitch, pitch0), "locked pitch")
		var right := InputEventMouseButton.new()
		right.pressed = true
		right.button_index = MOUSE_BUTTON_RIGHT
		rig._unhandled_input(right)
		check(rig._orbiting == false, "orbit lock")
		rig.lock_orbit = false
	var file := FileAccess.open(output + "/report.json", FileAccess.WRITE)
	check(file != null, "open report")
	if file:
		file.store_string(JSON.stringify(report, "  "))
		file.flush()
		check(file.get_error() == OK, "write report")
	print("camera_ground_verify: %s (%d maps, %d failures)" % ["PASS" if failures == 0 else "FAIL", report.size(), failures])
	get_tree().quit(0 if failures == 0 else 1)
