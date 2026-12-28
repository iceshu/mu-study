extends "res://tests/rootmotion_verify.gd"

# Offline-only regression: imported resources, all track keys, then real loop playback.
const SUBJECTS := ["mu_raklion_queen.glb", "mu_raklion_hound.glb", "mu_raklion_mammoth.glb"]

func should_lock(clip: String, first: Vector3, last: Vector3) -> bool:
	var low := clip.to_lower()
	return ("walk" in low or "run" in low or "idle" in low) and not ("attack" in low or "death" in low or "die" in low or "defeat" in low) and absf(last.y - first.y) > 0.25

func verify_model(path: String, view: EntityView) -> void:
	var source := (load(path) as PackedScene).instantiate()
	var source_player := view._find_anim(source)
	if source_player == null:
		print("Y_AUDIT %s NO ANIMATION PLAYER" % path.get_file())
		source.free()
		return
	var original := snapshot(source_player)
	prepare_model(view, path)
	for clip in view._anim.get_animation_list():
		var animation := view._anim.get_animation(clip)
		for track in range(animation.get_track_count()):
			var is_hips := animation.track_get_type(track) == Animation.TYPE_POSITION_3D and "hips" in str(animation.track_get_path(track)).to_lower()
			var count := animation.track_get_key_count(track)
			var lock := false
			if is_hips and count > 0:
				var first: Vector3 = original[clip][track][0]
				var last: Vector3 = original[clip][track][count - 1]
				lock = should_lock(clip, first, last)
				print("Y_AUDIT %s | %s | delta_y=%.6f | %s" % [path.get_file(), clip, last.y - first.y, "LOCKED" if lock else "PRESERVED"])
			for key in range(count):
				var expected: Variant = original[clip][track][key]
				if is_hips:
					expected.x = original[clip][track][0].x
					expected.z = original[clip][track][0].z
					if lock:
						expected.y = original[clip][track][0].y
				check(animation.track_get_key_value(track, key) == expected, "%s %s track %d key %d preservation" % [path, clip, track, key])
	check(snapshot(source_player) == original, "shared import unchanged: " + path)
	var fixed := snapshot(view._anim)
	view._neutralize_hips_motion()
	check(snapshot(view._anim) == fixed, "idempotent: " + path)
	source.free()

func synthetic_checks() -> void:
	var view := EntityView.new()
	view._neutralize_hips_motion()
	view._anim = AnimationPlayer.new()
	view.add_child(view._anim)
	var library := AnimationLibrary.new()
	for clip in ["WALK", "Run", "Idle", "walk_attack", "run_death", "idle_defeat", "walk_die", "Attack", "Death", "Defeated", "custom", "walk_threshold", "idle_periodic", "no_hips", "empty_hips"]:
		var animation := Animation.new()
		var track := animation.add_track(Animation.TYPE_POSITION_3D)
		animation.track_set_path(track, NodePath("Model:Root" if clip == "no_hips" else "Model:Hips"))
		if clip != "empty_hips":
			animation.track_insert_key(track, 0, Vector3(1, 2, 3))
			animation.track_insert_key(track, 0.5, Vector3(4, 3, 6))
			animation.track_insert_key(track, 1, Vector3(7, 2.25 if clip == "walk_threshold" else (2.0 if clip == "idle_periodic" else 4.0), 9))
		library.add_animation(clip, animation)
	view._anim.add_animation_library("", library)
	var original := snapshot(view._anim)
	view._neutralize_hips_motion()
	for clip in view._anim.get_animation_list():
		var animation := view._anim.get_animation(clip)
		var count := animation.track_get_key_count(0)
		for key in range(count):
			var expected: Vector3 = original[clip][0][key]
			if clip != "no_hips":
				expected.x = 1
				expected.z = 3
				if should_lock(clip, original[clip][0][0], original[clip][0][count - 1]):
					expected.y = 2
			check(animation.track_get_key_value(0, key) == expected, "synthetic " + clip)
	view.free()

func _ready() -> void:
	output = OS.get_environment("HIPS_Y_OUTPUT")
	if output.is_empty():
		output = "/home/hatch/workspace/verification/anim-yfix"
	DirAccess.make_dir_recursive_absolute(output)
	synthetic_checks()
	var paths: Array[String] = [WARRIOR, EntityView.MU_CHAR_DIR + "mu_mage.glb", "res://assets/models/characters/elf.glb"]
	for region in ["icewind", "raklion"]:
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/%s_region.json" % region))
		for monster in data.get("monsters", []):
			var path := str(monster.model)
			if not path in paths:
				paths.append(path)
	for path in paths:
		var audit_view := EntityView.new()
		add_child(audit_view)
		audit_view.set_process(false)
		verify_model(path, audit_view)
		audit_view.free()
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color(0.12, 0.23, 0.4)
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color.WHITE
	environment.environment.ambient_light_energy = 0.8
	add_child(environment)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-45, -30, 0)
	light.light_energy = 1.5
	add_child(light)
	var camera := Camera3D.new()
	add_child(camera)
	camera.current = true
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.mesh = PlaneMesh.new()
	floor_mesh.scale = Vector3(16, 1, 16)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.18, 0.4, 0.58)
	floor_mesh.material_override = mat
	add_child(floor_mesh)
	for subject in SUBJECTS:
		var view := EntityView.new()
		add_child(view)
		view.set_process(false)
		prepare_model(view, EntityView.MU_CHAR_DIR + subject)
		var player := view._anim
		player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		view._play_walk()
		var clip := player.current_animation
		check("walk" in clip.to_lower(), "must test walk")
		var animation := player.get_animation(clip)
		var length := animation.length
		var skeleton := find_skeleton(view._model)
		var hips_path := animation.track_get_path(hips_track(animation))
		var bone := skeleton.find_bone(str(hips_path.get_subname(0)))
		check(bone >= 0, "Hips exists")
		# Frame the full deformed subject using its render bounds.
		camera.position = Vector3(6, 4, 8)
		camera.look_at(Vector3(0, 1.3, 0))
		var elapsed := play_to_boundary(player, length)
		skeleton.force_update_all_bone_transforms()
		var before := skeleton.global_transform * skeleton.get_bone_global_pose(bone).origin
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(output.path_join(subject.get_basename() + "_before.png"))
		cross_boundary(player)
		elapsed += 0.02
		skeleton.force_update_all_bone_transforms()
		var after := skeleton.global_transform * skeleton.get_bone_global_pose(bone).origin
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(output.path_join(subject.get_basename() + "_after.png"))
		var horizontal := Vector2(after.x - before.x, after.z - before.z).length()
		var vertical := absf(after.y - before.y)
		check(elapsed > length, "must play more than full period")
		check(vertical < 0.05 and horizontal < 0.05, "boundary Y and XZ < 0.05: " + subject)
		print("Y_BOUNDARY %s clip=%s length=%.6f elapsed=%.6f before=%s after=%s vertical=%.9f horizontal=%.9f" % [subject, clip, length, elapsed, before, after, vertical, horizontal])
		view.free()
	print("HIPS_Y_VERIFY %s failures=%d" % ["PASS" if failures == 0 else "FAIL", failures])
	get_tree().quit(0 if failures == 0 else 1)
