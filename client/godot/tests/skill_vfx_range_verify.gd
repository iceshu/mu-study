extends SceneTree

var failures := 0
func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var controller = load("res://scripts/game/player_controller.gd").new()
	var stage := Node3D.new()
	root.add_child(stage)
	stage.add_child(controller)
	controller.map_world = stage
	for class_id in ServerRules.class_ids():
		root.get_node("GameApp").my_class = class_id
		for id in ServerRules.class_skill_ids(class_id):
			if id <= 1:
				continue
			var cast_range := float(ServerRules.skill_range(id)) * GameConfig.TILE
			var radius := float(ServerRules.skill(id).get("aoeRadius", ServerRules.skill_range(id))) * GameConfig.TILE
			var spec: Dictionary = controller.call("skill_vfx_spec", id)
			check(is_equal_approx(float(spec.get("radius", -1)), radius), "skill %d radius matches catalog" % id)
			var kind := ServerRules.skill_kind(id)
			var aoe := bool(ServerRules.skill(id).get("aoe", false))
			var expected := "aura" if kind in ["buff", "heal", "dash"] else ("ring" if aoe else ("slash" if kind == "phys" and ServerRules.skill_range(id) <= 2 else "projectile"))
			check(spec.effect == expected, "skill %d selects by data" % id)
			controller.call("play_skill_vfx", id, Vector3.ZERO, Vector3(cast_range, 0, 0))
			var count := 0
			for child in stage.get_children():
				if child is CombatEffect:
					count += 1
					if id == 302:
						check((child.basis * Vector3.BACK).is_equal_approx(Vector3.RIGHT), "arrow fan faces resolved target")
					if aoe:
						var center_x := 0.0 if ServerRules.skill_range(id) <= 2 else cast_range
						check(is_equal_approx(child.position.x, center_x), "AOE center matches cast type")
						check(child.get_child(1) is CPUParticles3D, "AOE has particle burst")
						var torus := child.get_child(0).mesh as TorusMesh
						check(torus != null and is_equal_approx(torus.outer_radius, radius), "actual AOE mesh outer radius equals hit range")
			check(count == 1, "one skill effect, including single projectile")
			for tween in get_processed_tweens():
				tween.pause()
				tween.custom_step(0.42)
			for child in stage.get_children():
				if child is CombatEffect:
					if expected in ["ring", "aura"]:
						var mat := child.get_child(0).get_active_material(0) as StandardMaterial3D
						check(mat.albedo_color.a < 0.5, "range ring fades instead of cutting off")
					if expected == "projectile":
						check(child.position.is_equal_approx(Vector3(radius, 1.1, 0)), "single projectile reaches selected target, not fixed 9 units")
					check(int(child.get_meta("skill_id", -1)) == id, "effect belongs to skill")
					check(is_equal_approx(float(child.get_meta("range_radius", -1)), radius), "effect range comes from catalog")
			for tween in get_processed_tweens():
				tween.kill()
			for child in stage.get_children():
				if child is CombatEffect:
					child.free()
	controller.play_skill_vfx(99999, Vector3.ZERO, Vector3.RIGHT)
	var fallback := stage.get_child(-1) as CombatEffect
	check(fallback != null and fallback.get_meta("skill_id") == 99999 and not fallback._materials.is_empty(), "uncatalogued skill has visible fallback with original id")
	stage.free()
	print("skill_vfx_range_verify: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)
