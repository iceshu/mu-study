extends SceneTree
## O8: skeleton.glb clip lengths are real; Skeleton_Attack plays in offline preview.
## Output shots (when DisplayServer is not headless):
##   ~/workspace/mu-game-work/opt-o8-skeleton-attack/

const OUT := "/home/hatch/workspace/mu-game-work/opt-o8-skeleton-attack"
const MODEL := "res://assets/models/characters/skeleton.glb"
const EXPECTED := {
	"Skeleton_Attack": 0.93,
	"Skeleton_Death": 0.36,
	"Skeleton_Idle": 2.66,
	"Skeleton_Running": 1.00,
	"Skeleton_Spawn": 2.90,
}

var failures := 0

func check(ok: bool, message: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", message])
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var app = root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	DirAccess.make_dir_recursive_absolute(OUT)

	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color(0.1, 0.12, 0.16)
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color.WHITE
	environment.environment.ambient_light_energy = 0.9
	root.add_child(environment)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-48, -35, 0)
	light.light_energy = 1.6
	root.add_child(light)
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.mesh = PlaneMesh.new()
	floor_mesh.scale = Vector3(20, 1, 20)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.22, 0.28, 0.24)
	floor_mesh.material_override = mat
	root.add_child(floor_mesh)
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.current = true
	root.size = Vector2i(1280, 720)

	var view = load("res://scripts/game/entity_view.gd").new()
	root.add_child(view)
	view.set_process(false)
	view.entity_id = 90008
	view._class_id = 0
	var loaded: bool = view._try_instance_glb(MODEL)
	check(loaded, "skeleton.glb loads")
	if not loaded or view._anim == null:
		print("SKELETON_ATTACK failures=%d" % failures)
		quit(1)
		return

	view._anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var names: PackedStringArray = view._anim.get_animation_list()
	print("SKELETON_CLIPS %s" % ",".join(names))
	for clip_name in EXPECTED.keys():
		check(view._anim.has_animation(clip_name), "has clip %s" % clip_name)
		if not view._anim.has_animation(clip_name):
			continue
		var anim: Animation = view._anim.get_animation(clip_name)
		var length: float = anim.length
		var want: float = float(EXPECTED[clip_name])
		check(length > 0.05, "%s length > 0 (got %.4f)" % [clip_name, length])
		check(absf(length - want) < 0.05, "%s length≈%.2f (got %.4f)" % [clip_name, want, length])
		print("SKELETON_LEN %s=%.4fs" % [clip_name, length])

	# Fuzzy Attack prefer list must resolve to Skeleton_Attack (not a 0-length).
	var prefer: Array[String] = ["SwordSlash", "Punch", "Bite_Front", "Attack", "Shoot_OneHanded", "slash", "box_01", "fire"]
	var picked: String = view._pick_clip(prefer)
	check(picked == "Skeleton_Attack", "attack prefer picks Skeleton_Attack (got %s)" % picked)
	if picked != "":
		check(view._anim.get_animation(picked).length > 0.05, "picked attack length > 0")

	view.position = Vector3(0, 0, 0)
	view.play_attack_towards(Vector3(2, 0, 0))
	await process_frame
	var playing: String = view._anim.current_animation
	check(playing == "Skeleton_Attack", "play_attack_towards uses Skeleton_Attack (got %s)" % playing)
	check(view._attack_remaining > 0.0, "attack swing lock armed")
	var length_attack: float = view._anim.current_animation_length
	print("SKELETON_ATTACK_PLAY clip=%s length=%.4f remaining=%.3f" % [
		playing, length_attack, view._attack_remaining
	])

	# Raw skeleton.glb is ~5.1m tall (in-game scale ~2.35 is not applied here).
	camera.position = Vector3(6.5, 4.5, 8.0)
	camera.look_at(Vector3(0, 2.2, 0))
	var frames := 5
	for frame in range(frames):
		var phase := float(frame) / float(frames - 1)
		var anim_t: float = phase * length_attack
		view._anim.seek(anim_t, true)
		view._anim.advance(0.0)
		await process_frame
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			var path := "%s/skeleton_attack_%02d.png" % [OUT, frame]
			var err := root.get_texture().get_image().save_png(path)
			check(err == OK, "saved %s (t=%.3f)" % [path, anim_t])

	view.queue_free()
	await process_frame
	print("SKELETON_ATTACK failures=%d" % failures)
	quit(0 if failures == 0 else 1)
