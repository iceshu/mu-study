extends SceneTree

## O10: grass visibility follows camera height preset + fade; low keeps hard 38 m.
var failures := 0

func check(ok: bool, message: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", message])
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var out := OS.get_environment("O10_OUT")
	if out.is_empty():
		out = "/home/hatch/workspace/verification/opt/O10/after"
	DirAccess.make_dir_recursive_absolute(out)
	var GroundDetails = load("res://scripts/game/ground_details.gd")
	check(GroundDetails.CHUNK == 8, "chunk is 8 m")
	check(is_equal_approx(GroundDetails.visibility_end(0, "high"), 32.0), "near = 32")
	check(is_equal_approx(GroundDetails.visibility_end(1, "high"), 52.0), "mid = 52")
	check(is_equal_approx(GroundDetails.visibility_end(2, "medium"), 72.0), "far = 72")
	check(is_equal_approx(GroundDetails.visibility_end(1, "low"), 38.0), "low quality keeps 38")
	var app := root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_name = "O10草可见"
	app.my_class = 1
	app.map_id = "lorencia"
	app.my_pos = Vector2i(50, 55)
	app.set_graphics_quality("high")
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await create_timer(2.0).timeout
	GroundDetails.flush(world)
	var details: Node = world.get_node_or_null("GroundDetails")
	check(details != null and details.get_child_count() > 0, "GroundDetails built")
	var batches_mid: int = details.get_child_count()
	var sample: MultiMeshInstance3D = details.get_child(0)
	check(is_equal_approx(sample.visibility_range_end, 52.0), "default mid end=52")
	check(is_equal_approx(sample.visibility_range_end_margin, 8.0), "fade margin 8")
	check(sample.visibility_range_fade_mode == GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF, "fade self")
	world.camera_rig.apply_height_preset(0, false)
	await process_frame
	check(is_equal_approx(sample.visibility_range_end, 32.0), "near updates batches")
	world.camera_rig.apply_height_preset(2, false)
	await process_frame
	check(is_equal_approx(sample.visibility_range_end, 72.0), "far updates batches")
	# Low quality: hard cut at 38, no fade.
	app.set_graphics_quality("low")
	await process_frame
	check(is_equal_approx(sample.visibility_range_end, 38.0), "low end=38")
	check(is_equal_approx(sample.visibility_range_end_margin, 0.0), "low no margin")
	check(sample.visibility_range_fade_mode == GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED, "low no fade")
	app.set_graphics_quality("high")
	world.camera_rig.apply_height_preset(1, false)
	await process_frame
	check(is_equal_approx(sample.visibility_range_end, 52.0), "restore mid after low")
	check(batches_mid > 0, "batches=%d (8m chunks)" % batches_mid)
	# Screenshots at 844×390 for mid/far/near.
	root.size = Vector2i(844, 390)
	root.content_scale_size = Vector2i(844, 390)
	for preset in [1, 2, 0]:
		world.camera_rig.apply_height_preset(preset, false)
		world.camera_rig.distance = world.camera_rig._target_distance
		world.camera_rig.pitch_deg = world.camera_rig._target_pitch
		await create_timer(0.6).timeout
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			var label: String = ["near", "mid", "far"][preset]
			root.get_texture().get_image().save_png("%s/%s_844x390.png" % [out, label])
			print("SHOT %s/%s_844x390.png" % [out, label])
	print("GROUND_VISIBILITY failures=%d batches=%d" % [failures, batches_mid])
	quit(1 if failures else 0)
