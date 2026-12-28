extends SceneTree
## Capture swordman (and elf if importable) attack swing frame sequence.
## Output: ~/workspace/verification/anim-attack/

const OUT := "/home/hatch/workspace/verification/anim-attack"
const SUBJECTS := [
	{"class_id": 1, "label": "knight", "model": "res://assets/models/characters/warrior.glb"},
	{"class_id": 3, "label": "elf", "model": "res://assets/models/characters/elf.glb"},
]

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
	environment.environment.background_color = Color(0.12, 0.23, 0.4)
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color.WHITE
	environment.environment.ambient_light_energy = 0.85
	root.add_child(environment)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-45, -30, 0)
	light.light_energy = 1.5
	root.add_child(light)
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.mesh = PlaneMesh.new()
	floor_mesh.scale = Vector3(24, 1, 24)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.18, 0.4, 0.58)
	floor_mesh.material_override = mat
	root.add_child(floor_mesh)
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.current = true
	root.size = Vector2i(1280, 720)

	for subject in SUBJECTS:
		var view = load("res://scripts/game/entity_view.gd").new()
		root.add_child(view)
		view.set_process(false)
		var class_id: int = subject.class_id
		view.entity_id = class_id
		view._class_id = class_id
		var loaded: bool = view._try_instance_glb(subject.model)
		if not loaded:
			print("ATTACK_SHOT_SKIP %s model missing import: %s" % [subject.label, subject.model])
			view.queue_free()
			continue
		check(loaded, "%s model loads" % subject.label)
		if view._anim == null:
			view.queue_free()
			continue
		view._anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		view.position = Vector3(0, 0, 0)
		var cfg: Dictionary = ClassVisuals.attack(class_id)
		var clip: String = str(cfg.get("clip", ""))
		var from_t: float = float(cfg.get("from", 0.0))
		var to_t: float = float(cfg.get("to", 0.0))
		var duration: float = float(cfg.get("duration", 0.6))
		view.play_attack_towards(Vector3(2, 0, 0))
		await process_frame
		var playing: String = view._anim.current_animation
		check(playing != "" and playing != "RESET", "%s attack clip playing=%s" % [subject.label, playing])
		if clip != "" and view._anim.has_animation(clip):
			check(playing == clip, "%s current_animation=%s want=%s" % [subject.label, playing, clip])
		var length: float = view._anim.current_animation_length
		var scale: float = view._anim.speed_scale
		var section_len: float = to_t - from_t if to_t > from_t else length
		if section_len <= 0.0:
			section_len = length
		var peak_phase := 0.5
		print("ATTACK_SHOT %s clip=%s from=%.3f to=%.3f duration=%.3f speed_scale=%.3f section=%.3f peak_abs=%.3f" % [
			subject.label, playing, from_t, to_t, duration, scale, section_len,
			from_t + peak_phase * section_len
		])
		# 3/4 front so the swing arc reads clearly.
		camera.position = Vector3(3.2, 2.0, 3.8)
		camera.look_at(Vector3(0, 1.2, 0))
		var frames := 5
		for frame in range(frames):
			var phase := float(frame) / float(frames - 1)
			var anim_t: float
			if to_t > from_t:
				anim_t = from_t + phase * (to_t - from_t)
			else:
				anim_t = phase * length
			view._anim.seek(anim_t, true)
			view._anim.advance(0.0)
			await process_frame
			if DisplayServer.get_name() != "headless":
				await RenderingServer.frame_post_draw
				var path := "%s/%s_attack_%02d.png" % [OUT, subject.label, frame]
				var err := root.get_texture().get_image().save_png(path)
				check(err == OK, "saved %s (t=%.3f phase=%.2f)" % [path, anim_t, phase])
		view.queue_free()
		await process_frame

	print("ATTACK_CLIP_SHOTS ", "PASS" if failures == 0 else "FAIL", " out=", OUT)
	quit(1 if failures else 0)
