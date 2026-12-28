extends Node3D

# Offline only: no boot/login scene, no server connection.
const WARRIOR := "res://assets/models/characters/mu_gen/mu_warrior.glb"
var output := OS.get_environment("ROOTMOTION_OUTPUT")
var failures: int = 0

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

# Like EntityView.setup(), but select a specific GLB and stop after stage 1.
# Instancing alone leaves the raw shared animation library attached.
func prepare_model(view: EntityView, path: String) -> void:
	check(view._try_instance_glb(path), "model must load: " + path)
	view._visual_stage = 1
	while view._visual_stage == 1:
		view.build_visual_step()

# Elapsed is clip time; advance() takes wall time and applies playback speed.
func play_to_boundary(player: AnimationPlayer, length: float) -> float:
	var speed := player.get_playing_speed()
	check(speed > 0.0, "forward walk playback")
	player.advance(0.0)
	var elapsed := 0.0
	while elapsed < length - 0.01:
		var step := minf(1.0 / 60.0, length - 0.01 - elapsed)
		player.advance(step / speed)
		elapsed += step
	check(absf(player.current_animation_position - (length - 0.01)) < 0.0001, "just before wrap")
	return elapsed

func cross_boundary(player: AnimationPlayer) -> void:
	player.advance(0.02 / player.get_playing_speed())
	check(absf(player.current_animation_position - 0.01) < 0.0001, "just after wrap")

func hips_track(animation: Animation) -> int:
	for track in range(animation.get_track_count()):
		if animation.track_get_type(track) == Animation.TYPE_POSITION_3D and "hips" in str(animation.track_get_path(track)).to_lower():
			return track
	return -1

func snapshot(player: AnimationPlayer) -> Dictionary:
	var data := {}
	for clip in player.get_animation_list():
		var animation := player.get_animation(clip)
		var tracks := []
		for track in range(animation.get_track_count()):
			var keys := []
			for key in range(animation.track_get_key_count(track)):
				keys.append(animation.track_get_key_value(track, key))
			tracks.append(keys)
		data[clip] = tracks
	return data

func find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node
	for child in node.get_children():
		var found := find_skeleton(child)
		if found:
			return found
	return null

func audit(view: EntityView) -> void:
	var paths: Array[String] = [WARRIOR, EntityView.MU_CHAR_DIR + "mu_mage.glb", EntityView.MU_CHAR_DIR + "mu_elf.glb"]
	for region in ["icewind", "raklion"]:
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/%s_region.json" % region))
		for monster in data.get("monsters", []):
			var path := str(monster.model)
			if not path in paths:
				paths.append(path)
	for path in paths:
		if not ResourceLoader.exists(path):
			print("AUDIT missing: ", path)
			if path.ends_with("mu_elf.glb"):
				path = "res://assets/models/characters/elf.glb"
			else:
				continue
		var model := (load(path) as PackedScene).instantiate()
		var player := view._find_anim(model)
		var found := false
		if player:
			for clip in player.get_animation_list():
				if not ("walk" in clip.to_lower() or "run" in clip.to_lower()):
					continue
				found = true
				var animation := player.get_animation(clip)
				var track := hips_track(animation)
				if track < 0:
					print("AUDIT %s %s: NO HIPS POSITION TRACK" % [path.get_file(), clip])
					continue
				var count := animation.track_get_key_count(track)
				var first: Vector3 = animation.track_get_key_value(track, 0)
				var last: Vector3 = animation.track_get_key_value(track, count - 1)
				var max_drift := 0.0
				for key in range(count):
					var value: Vector3 = animation.track_get_key_value(track, key)
					max_drift = maxf(max_drift, Vector2(value.x - first.x, value.z - first.z).length())
				print("AUDIT %s | %s | %.4fs | %s | end_delta=%s | max_horizontal=%.6f" % [path.get_file(), clip, animation.length, animation.track_get_path(track), last - first, max_drift])
		if not found:
			print("AUDIT %s: NO WALK/RUN CLIP" % path.get_file())
		model.free()

func _ready() -> void:
	if output.is_empty():
		output = "/home/hatch/workspace/verification/anim-rootmotion"
	DirAccess.make_dir_recursive_absolute(output)
	var view := EntityView.new()
	add_child(view)
	audit(view)
	var source := (load(WARRIOR) as PackedScene).instantiate()
	var source_player := view._find_anim(source)
	var original := snapshot(source_player)
	prepare_model(view, WARRIOR)
	var fixed := snapshot(view._anim)
	var hips_count := 0
	for clip in view._anim.get_animation_list():
		var animation := view._anim.get_animation(clip)
		for track in range(animation.get_track_count()):
			var is_hips := animation.track_get_type(track) == Animation.TYPE_POSITION_3D and "hips" in str(animation.track_get_path(track)).to_lower()
			if is_hips:
				hips_count += 1
			for key in range(animation.track_get_key_count(track)):
				if is_hips:
					var value: Vector3 = fixed[clip][track][key]
					var first: Vector3 = original[clip][track][0]
					var before: Vector3 = original[clip][track][key]
					check(value.x == first.x and value.z == first.z and value.y == before.y, "%s key %d hips XZ locked / Y preserved" % [clip, key])
				else:
					check(fixed[clip][track][key] == original[clip][track][key], "non-hips track unchanged")
	check(hips_count > 0, "must actually test hips tracks")
	check(snapshot(source_player) == original, "shared imported animations must remain unchanged")
	view._neutralize_hips_motion()
	check(snapshot(view._anim) == fixed, "neutralization must be idempotent")
	source.free()
	var empty_view := EntityView.new()
	empty_view._neutralize_hips_motion() # No AnimationPlayer: silent no-op.
	empty_view._anim = AnimationPlayer.new()
	empty_view.add_child(empty_view._anim)
	var no_hips_library := AnimationLibrary.new()
	var no_hips := Animation.new()
	var track := no_hips.add_track(Animation.TYPE_POSITION_3D)
	no_hips.track_set_path(track, NodePath("Model:Root"))
	no_hips.track_insert_key(track, 0.0, Vector3(1, 2, 3))
	no_hips_library.add_animation("no_hips", no_hips)
	empty_view._anim.add_animation_library("", no_hips_library)
	var no_hips_before := snapshot(empty_view._anim)
	empty_view._neutralize_hips_motion()
	check(snapshot(empty_view._anim) == no_hips_before, "no Hips track: unchanged")
	empty_view.free()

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
	camera.position = Vector3(4, 2.7, 5)
	camera.look_at(Vector3(0, 1.1, 0))
	camera.current = true
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.mesh = PlaneMesh.new()
	floor_mesh.scale = Vector3(5, 1, 5)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.18, 0.4, 0.58)
	floor_mesh.material_override = mat
	add_child(floor_mesh)
	view.set_process(false)
	var player := view._anim
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	view._play_walk()
	var clip := player.current_animation
	var length := player.get_animation(clip).length
	var skeleton := find_skeleton(view._model)
	var animation := player.get_animation(clip)
	var hips_path := animation.track_get_path(hips_track(animation))
	var bone := skeleton.find_bone(str(hips_path.get_subname(0)))
	check(bone >= 0, "Hips bone must exist")
	var elapsed := play_to_boundary(player, length)
	var before := skeleton.global_transform * skeleton.get_bone_global_pose(bone).origin
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(output.path_join("walk_before_wrap.png"))
	cross_boundary(player)
	elapsed += 0.02
	var after := skeleton.global_transform * skeleton.get_bone_global_pose(bone).origin
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(output.path_join("walk_after_wrap.png"))
	var horizontal_jump := Vector2(after.x - before.x, after.z - before.z).length()
	check(elapsed > length, "must cross full walk period")
	check(horizontal_jump < 0.05, "loop horizontal jump must be < 0.05")
	print("BOUNDARY clip=%s duration=%.6f elapsed=%.6f before=%s after=%s horizontal_jump=%.9f" % [clip, length, elapsed, before, after, horizontal_jump])
	print("CHECKS hips_tracks=%d preservation=all_keys (see failures for assertions)" % hips_count)
	print("ROOTMOTION_VERIFY %s failures=%d" % ["PASS" if failures == 0 else "FAIL", failures])
	get_tree().quit(0 if failures == 0 else 1)
