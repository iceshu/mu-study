extends Node
## Isolated offline stage. Calls real presentation hooks, never request_skill /
## send_attack. Fixed camera, actual character GLBs, no server or map loading.
var stage: Node3D
var controller: PlayerController
var fighter: Node3D
var out_dir := OS.get_environment("COMBAT_FX_OUTPUT")

func _ready() -> void:
	call_deferred("run")

func run() -> void:
	GameApp.offline = true
	if out_dir.is_empty():
		out_dir = "/home/hatch/workspace/combat-vfx-verification"
	DirAccess.make_dir_recursive_absolute(out_dir)
	get_tree().root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	get_tree().root.size = Vector2i(1280, 844)
	stage = Node3D.new()
	get_tree().root.add_child(stage)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.045, 0.075, 0.16)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.7, 0.8, 1)
	env.environment.ambient_light_energy = 0.8
	stage.add_child(env)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-50, -35, 0)
	light.light_energy = 1.7
	stage.add_child(light)
	var camera := Camera3D.new()
	stage.add_child(camera)
	camera.position = Vector3(9, 10, 13)
	camera.look_at(Vector3(0, 0.8, 0))
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 12.5
	camera.current = true
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.mesh = PlaneMesh.new()
	(floor_mesh.mesh as PlaneMesh).size = Vector2(30, 30)
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.09, 0.16, 0.24)
	floor_mat.metallic = 0.3
	floor_mesh.material_override = floor_mat
	stage.add_child(floor_mesh)
	fighter = (load("res://assets/models/characters/mu_gen/mu_warrior.glb") as PackedScene).instantiate()
	stage.add_child(fighter)
	fighter.scale = Vector3.ONE * 2.4 # EntityView._scale_for(mu_warrior)
	controller = PlayerController.new()
	stage.add_child(controller)
	controller.map_world = stage
	await get_tree().process_frame
	await snap("00_character_reference")
	for entry in [["01_warrior_single", 1, 101], ["02_warrior_aoe", 1, 102], ["03_mage_shield", 2, 203], ["04_elf_arrow", 3, 301], ["05_mage_projectile", 2, 201], ["06_mage_aoe", 2, 202], ["09_elf_heal", 3, 303], ["10_elf_aoe", 3, 302], ["11_fallback", 7, 99999]]:
		GameApp.my_class = entry[1]
		fighter.visible = entry[1] != 2
		var mage: Node3D
		if entry[1] == 2:
			mage = (load("res://assets/models/characters/mu_gen/mu_mage.glb") as PackedScene).instantiate()
			stage.add_child(mage)
			mage.scale = Vector3.ONE * 2.9
		controller.play_skill_vfx(entry[2], Vector3.ZERO, Vector3(ServerRules.skill_range(entry[2]) * GameConfig.TILE, 0, 0))
		freeze_at(0.16)
		await snap(entry[0])
		if mage:
			mage.queue_free()
		clear_fx()
	fighter.visible = true
	CombatEffect.slash(stage, Vector3.ZERO, Vector3(2, 0, 1))
	freeze_at(0.1)
	await snap("07_basic_attack")
	clear_fx()
	# Hit reaction exercises the actual EntityView hook with no gameplay damage.
	var hit_target := EntityView.new()
	stage.add_child(hit_target)
	hit_target._play_hit_reaction()
	freeze_at(0.08)
	await snap("07_hit_reaction")
	hit_target.queue_free()
	await get_tree().process_frame
	# Assets without a current skill ID: preview only, no new casting semantics.
	var fire := CombatEffect.make("fireball")
	stage.add_child(fire)
	fire.position = Vector3(1.8, 1.2, 0)
	await snap("08_fireball_asset_only")
	fire.queue_free()
	await get_tree().process_frame
	# Lifetime regression: every class skill uses its actual presentation hook.
	for class_id in ServerRules.class_ids():
		GameApp.my_class = class_id
		for id in ServerRules.CLASS_SKILL_ORDER[class_id]:
			controller.play_skill_vfx(id, Vector3.ZERO, Vector3(ServerRules.skill_range(id) * GameConfig.TILE, 0, 0))
	# Keep the optional asset preview timelines covered too.
	controller._vfx_twisting_slash(Vector3.ZERO, 2.0 * GameConfig.TILE)
	controller._vfx_evil_spirit(Vector3.ZERO, 3.0 * GameConfig.TILE)
	await get_tree().create_timer(1.0).timeout
	for child in stage.get_children():
		if child is CombatEffect or child.has_meta("beam_shader_mats"):
			push_error("Effect leaked after lifetime: " + child.name)
			get_tree().quit(1)
			return
	print("PASS combat effects: real hooks, screenshots, no surviving effects")
	get_tree().quit(0)

func freeze_at(seconds: float) -> void:
	for tween in get_tree().get_processed_tweens():
		tween.pause()
		tween.custom_step(seconds)

func clear_fx() -> void:
	for tween in get_tree().get_processed_tweens():
		tween.kill()
	for child in stage.get_children():
		if child is CombatEffect or child.has_meta("beam_shader_mats"):
			child.free()

func snap(filename: String) -> void:
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_tree().root.get_texture().get_image().save_png(out_dir.path_join(filename + ".png"))
	print("CAPTURE " + filename)
