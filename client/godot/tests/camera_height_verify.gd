extends SceneTree

# Run under xvfb with gl_compatibility. Uses an isolated user-data directory:
# XDG_DATA_HOME=<test-dir> godot --path client/godot --script res://tests/camera_height_verify.gd
const OUT := "/home/hatch/workspace/verification/camera-height"
var failures := 0

func check(ok: bool, message: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", message])
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	var app := root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_name = "镜头高度"
	app.my_class = 1
	app.map_id = "lorencia"
	app.my_pos = Vector2i(50, 55)
	# Preserve any pre-existing user settings, including unrelated keys.
	var path := ProjectSettings.globalize_path(CameraFollow.SETTINGS_PATH)
	var existed := FileAccess.file_exists(path)
	var original := FileAccess.get_file_as_bytes(path) if existed else PackedByteArray()
	var config := ConfigFile.new()
	config.load(CameraFollow.SETTINGS_PATH)
	config.set_value("camera", "height_preset", 1)
	config.set_value("camera_height_test", "keep", "untouched")
	config.save(CameraFollow.SETTINGS_PATH)
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await create_timer(2.0).timeout
	var rig = world.camera_rig
	var hud = world._hud
	var button: Button = hud.get_node("CameraHeightButton")
	check(button.text == "中", "default remains mid")
	for index in [2, 0, 1, 2, 0]:
		var distance_before: float = rig.distance
		var pitch_before: float = rig.pitch_deg
		button.pressed.emit()
		var preset: Dictionary = CameraFollow.HEIGHT_PRESETS[index]
		check(button.text == preset.label, "cycle label " + str(preset.label))
		check(rig._target_distance == preset.distance and rig._target_pitch == preset.pitch, "preset targets " + str(index))
		check(rig.distance == distance_before and rig.pitch_deg == pitch_before, "no snap on tap")
		await create_timer(0.8).timeout
		check(absf(rig.distance - preset.distance) < 0.01 and absf(rig.pitch_deg - preset.pitch) < 0.01, "smoothing reaches preset")
		var wheel := InputEventMouseButton.new()
		wheel.pressed = true
		wheel.button_index = MOUSE_BUTTON_WHEEL_UP
		rig._unhandled_input(wheel)
		check(is_equal_approx(rig._target_distance, preset.distance - 1.2), "wheel overrides preset")
		var pinch := InputEventMagnifyGesture.new()
		pinch.factor = 1.1
		rig._unhandled_input(pinch)
		check(is_equal_approx(rig._target_distance, preset.distance - 2.4), "pinch overrides preset")
		await create_timer(0.3).timeout
		check(is_equal_approx(rig._target_distance, preset.distance - 2.4), "manual zoom is not reset by process")
	# Last chosen near persists independently of manual zoom.
	config.load(CameraFollow.SETTINGS_PATH)
	check(config.get_value("camera", "height_preset") == 0, "preset saved")
	check(config.get_value("camera_height_test", "keep") == "untouched", "unrelated settings preserved")
	var restored := CameraFollow.new()
	restored._load_height_preset()
	check(restored.height_preset_index == 0 and restored._target_distance == 14.0 and restored._target_pitch == 56.0, "saved preset restored")
	restored.free()
	button.pressed.emit()
	check(button.text == "中" and rig._target_distance == 22.0 and rig._target_pitch == 50.0, "tap after manual zoom selects next preset")
	for resolution in [Vector2i(1280, 720), Vector2i(844, 390)]:
		root.size = resolution
		root.content_scale_size = resolution
		hud._test_vp = Vector2(resolution)
		hud._layout_touch_ui()
		await process_frame
		var rect := Rect2(button.position, button.size)
		check(button.visible and button.size.x >= 44 and button.size.y >= 44, "visible 44px+ button")
		check(Rect2(Vector2.ZERO, Vector2(resolution)).encloses(rect), "button inside viewport")
		var occupied := [hud._minimap_rect(Vector2(resolution)), hud._menu_button_rect(), hud._hp_bar_rect(Vector2(resolution)), hud._mp_bar_rect(Vector2(resolution)), hud._skill_cluster_rect(Vector2(resolution))]
		if hud._auto_battle_button:
			occupied.append(Rect2(hud._auto_battle_button.position, hud._auto_battle_button.size))
		for other in occupied:
			check(not rect.intersects(other), "button avoids occupied HUD area")
		for index in range(3):
			rig.apply_height_preset(index, false)
			await create_timer(1.0).timeout
			await RenderingServer.frame_post_draw
			var filename := "%s/%dx%d_%s.png" % [OUT, resolution.x, resolution.y, ["near", "mid", "far"][index]]
			var image := root.get_texture().get_image()
			check(image.get_size() == resolution and image.save_png(filename) == OK, "screenshot " + filename)
	world.queue_free()
	await process_frame
	if existed:
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_buffer(original)
		file.close()
	else:
		DirAccess.remove_absolute(path)
	print("camera_height_verify: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)
