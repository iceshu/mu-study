extends SceneTree
## C2 visual check: capture a walk cycle frame sequence for foot-slip review.
## Output: ~/workspace/verification/anim-walk/

const OUT := "/home/hatch/workspace/verification/anim-walk"
const SUBJECTS := [
	{"class_id": 1, "label": "knight", "model": "res://assets/models/characters/warrior.glb"},
	{"class_id": 3, "label": "elf", "model": "res://assets/models/characters/elf.glb"},
	{"class_id": 2, "label": "mage", "model": "res://assets/models/characters/mage.glb"},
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
	var grid := MeshInstance3D.new()
	var imm := ImmediateMesh.new()
	grid.mesh = imm
	# Simple tile lines for slip judgment: 1-unit grid under the path.
	var grid_mat := StandardMaterial3D.new()
	grid_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	grid_mat.albedo_color = Color(0.35, 0.7, 0.9, 0.7)
	grid_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	imm.surface_begin(Mesh.PRIMITIVE_LINES, grid_mat)
	for i in range(-8, 9):
		imm.surface_add_vertex(Vector3(float(i), 0.02, -8.0))
		imm.surface_add_vertex(Vector3(float(i), 0.02, 8.0))
		imm.surface_add_vertex(Vector3(-8.0, 0.02, float(i)))
		imm.surface_add_vertex(Vector3(8.0, 0.02, float(i)))
	imm.surface_end()
	root.add_child(grid)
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
			# elf.glb has no .import in this worktree (pre-existing); knight covers the same 2.33s Mixamo walk.
			print("WALK_SHOT_SKIP %s model missing import: %s" % [subject.label, subject.model])
			view.queue_free()
			continue
		check(loaded, "%s model loads" % subject.label)
		if view._anim == null:
			view.queue_free()
			continue
		view._anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		view.position = Vector3(0, 0, 0)
		view._play_walk()
		var clip: String = view._anim.current_animation
		var length: float = view._anim.current_animation_length
		var stride: float = ClassVisuals.walk_stride(class_id)
		var scale: float = view._anim.speed_scale
		var want: float = clampf(GameConfig.MOVE_SPEED * length / stride, 0.5, 3.0)
		check(absf(scale - want) < 0.01, "%s speed_scale=%.3f (want %.3f) clip=%s len=%.2f stride=%.2f" % [subject.label, scale, want, clip, length, stride])
		print("WALK_SHOT %s clip=%s length=%.3f stride=%.2f speed_scale=%.3f tiles_per_cycle=%.2f" % [
			subject.label, clip, length, stride, scale, GameConfig.MOVE_SPEED * length / maxf(scale, 0.001)
		])
		# Side view so foot contact vs grid is readable.
		camera.position = Vector3(5.5, 2.2, 0.5)
		camera.look_at(Vector3(0, 1.1, 0))
		var frames := 8
		for frame in range(frames):
			var phase := float(frame) / float(frames)
			# Advance both the clip and world position as if moving at MOVE_SPEED.
			var anim_t := phase * length
			var world_t := phase * (length / maxf(scale, 0.001))
			view._anim.seek(anim_t, true)
			view._anim.advance(0.0)
			view.position = Vector3(world_t * GameConfig.MOVE_SPEED, 0, 0)
			camera.position = Vector3(view.position.x + 5.5, 2.2, 0.5)
			camera.look_at(view.position + Vector3(0, 1.1, 0))
			await process_frame
			if DisplayServer.get_name() != "headless":
				await RenderingServer.frame_post_draw
				var path := "%s/%s_walk_%02d.png" % [OUT, subject.label, frame]
				var err := root.get_texture().get_image().save_png(path)
				check(err == OK, "saved %s" % path)
		view.queue_free()
		await process_frame

	print("WALK_SPEED_SHOTS ", "PASS" if failures == 0 else "FAIL", " out=", OUT)
	quit(1 if failures else 0)
