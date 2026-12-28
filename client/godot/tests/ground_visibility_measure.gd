extends SceneTree

## O10: frame_observer + draw-call sample on lorencia mid preset.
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
	var FrameObserver = preload("res://scripts/game/frame_observer.gd")
	FrameObserver.enabled = true
	var app := root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_name = "O10测帧"
	app.my_class = 1
	app.map_id = "lorencia"
	app.my_pos = Vector2i(50, 55)
	app.set_graphics_quality("high")
	root.size = Vector2i(844, 390)
	root.content_scale_size = Vector2i(844, 390)
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await create_timer(2.0).timeout
	var details: Node = world.get_node_or_null("GroundDetails")
	var batch_count := 0 if details == null else details.get_child_count()
	world.camera_rig.apply_height_preset(1, false)
	world.camera_rig.distance = world.camera_rig._target_distance
	world.camera_rig.pitch_deg = world.camera_rig._target_pitch
	for _i in range(60):
		FrameObserver.sample()
		await process_frame
	var snap: Dictionary = FrameObserver.snapshot(root)
	var avg := 0.0
	if not FrameObserver.frames.is_empty():
		for ms in FrameObserver.frames:
			avg += ms
		avg /= float(FrameObserver.frames.size())
	var draw_calls := int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	var objects := int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME))
	var GroundDetails = load("res://scripts/game/ground_details.gd")
	var report := {
		"batches": batch_count,
		"chunk": int(GroundDetails.CHUNK),
		"avg_frame_ms": avg,
		"p95_ms": snap.get("p95_ms", 0.0),
		"p99_ms": snap.get("p99_ms", 0.0),
		"frames": FrameObserver.frames.size(),
		"draw_calls": draw_calls,
		"objects": objects,
		"renderer": snap.get("renderer", ""),
	}
	var f := FileAccess.open("%s/frame_measure.json" % out, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(report))
	print("O10_MEASURE %s" % JSON.stringify(report))
	var player: Node3D = world.get("_me") as Node3D
	var walk_dir := Vector3(1, 0, 0)
	var frames_dir := "%s/walk_frames" % out
	DirAccess.make_dir_recursive_absolute(frames_dir)
	var captured := 0
	var shots := 0
	var t0 := Time.get_ticks_msec()
	# Wall-clock 5s is unreliable under llvmpipe; capture a fixed stride instead.
	while shots < 16:
		if player != null:
			player.global_position += walk_dir * 1.2
			if world.camera_rig != null:
				world.camera_rig.target = player
		FrameObserver.sample()
		await process_frame
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s/frame_%03d.png" % [frames_dir, shots])
			shots += 1
		captured += 1
	print("O10_WALK frames_captured=%d shots=%d elapsed_ms=%d" % [captured, shots, Time.get_ticks_msec() - t0])
	check(batch_count > 0, "batches=%d" % batch_count)
	print("GROUND_VISIBILITY_MEASURE failures=%d" % failures)
	quit(1 if failures else 0)
