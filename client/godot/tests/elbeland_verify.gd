extends Node

var failed := false
var output := OS.get_environment("ELBELAND_OUTPUT")
const Region = preload("res://scripts/game/elbeland_region.gd")

const EXPECTED := [
	{"key": "spider", "name": "蜘蛛", "level": 110, "hp": 1650, "tplId": 51},
	{"key": "strange_rabbit", "name": "奇怪的兔子", "level": 112, "hp": 1680, "tplId": 52},
	{"key": "polluted_butterfly", "name": "污染蝴蝶", "level": 120, "hp": 2123, "tplId": 53},
	{"key": "hideous_rabbit", "name": "丑陋的兔子", "level": 125, "hp": 3421, "tplId": 54},
	{"key": "werewolf", "name": "狼人", "level": 129, "hp": 3870, "tplId": 55},
	{"key": "cursed_lich", "name": "诅咒巫妖", "level": 134, "hp": 4020, "tplId": 56},
	{"key": "totem_golem", "name": "图腾魔像", "level": 140, "hp": 4667, "tplId": 57},
	{"key": "grizzly", "name": "灰熊", "level": 146, "hp": 8149, "tplId": 58},
	{"key": "grizzly_captain", "name": "灰熊队长", "level": 150, "hp": 9375, "tplId": 59},
]

func _ready() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	print(("PASS " if ok else "FAIL ") + message)
	failed = failed or not ok

func skeletons(node: Node) -> Array:
	var found: Array = []
	if node is Skeleton3D:
		found.append(node)
	for child in node.get_children():
		found.append_array(skeletons(child))
	return found

func shot(world: Node3D, camera: Camera3D, eye: Vector3, focus: Vector3, size: float, filename: String) -> void:
	camera.position = eye
	camera.look_at(focus)
	camera.size = size
	await get_tree().process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		check(get_viewport().get_texture().get_image().save_png(output + "/" + filename) == OK, filename)

func verify_constants(data: Dictionary) -> void:
	check(Region.MIN_LEVEL == 110 and Region.FEE == 10000, "region constants MIN_LEVEL/FEE")
	check(int(data.minLevel) == Region.MIN_LEVEL and int(data.fee) == Region.FEE, "json minLevel/fee match region constants")
	var server_yaml := FileAccess.get_file_as_string("res://../../server/configs/server.yaml")
	check(server_yaml.contains("id: elbeland") and server_yaml.contains("minLevel: 110") and server_yaml.contains("fee: 10000"), "server.yaml elbeland minLevel/fee")
	var elbeland_line := ""
	for line in server_yaml.split("\n"):
		if line.contains("id: elbeland"):
			elbeland_line = line
			break
	check(elbeland_line.contains("minLevel: 110") and elbeland_line.contains("fee: 10000"), "server.yaml elbeland entry line: " + elbeland_line.strip_edges())

func verify_monsters(data: Dictionary) -> void:
	check(data.monsters.size() == 9, "nine monster species")
	var monsters_yaml := FileAccess.get_file_as_string("res://../../server/configs/monsters.yaml")
	var seen_tpl: Dictionary = {}
	for i in range(EXPECTED.size()):
		var expect: Dictionary = EXPECTED[i]
		var spec: Dictionary = data.monsters[i]
		check(spec.key == expect.key and spec.name == expect.name and int(spec.level) == int(expect.level) and int(spec.hp) == int(expect.hp), "%s name/level/hp" % expect.key)
		check(int(spec.tplId) == int(expect.tplId), "%s tplId %d" % [expect.key, expect.tplId])
		check(not bool(spec.get("boss", false)), "%s is not boss" % expect.key)
		check(not seen_tpl.has(int(spec.tplId)), "%s tplId unique" % expect.key)
		seen_tpl[int(spec.tplId)] = true
		check(monsters_yaml.contains("tplId: %d" % int(expect.tplId)) and monsters_yaml.contains("name: %s" % expect.name), "%s present in monsters.yaml" % expect.key)
		check(int(spec.count) == 2 and spec.previewPositions.size() == 2, "%s count/previewPositions" % expect.key)
	for tpl in range(Region.TPL_FIRST, Region.TPL_LAST + 1):
		check(seen_tpl.has(tpl), "tplId %d present" % tpl)
	check(seen_tpl.size() == 9, "tplId 51-59 continuous unique")

func run() -> void:
	if output.is_empty():
		output = "/home/hatch/workspace/verification/elbeland"
	DirAccess.make_dir_recursive_absolute(output)
	reparent(get_tree().root)
	get_tree().current_scene = null
	var app := get_tree().root.get_node("GameApp")
	app.offline = true
	app.map_id = "elbeland"
	app.my_entity_id = 1
	# Offline staging observer only — not the real arrival spawn.
	app.my_pos = Vector2i(40, 9)
	app._apply_map_change({"mapId": "elbeland", "entityId": 1, "x": 40, "y": 9})
	while app.transitioning:
		await get_tree().process_frame
	var world := get_tree().current_scene
	var data := Region.read_data()
	verify_constants(data)
	verify_monsters(data)
	check(GameApp.my_pos == Vector2i(40, 9), "observer at staging (40,9)")
	check(world._entities.size() == 19, "18 preview monsters + observer")
	check(world.ground.mesh is PlaneMesh, "PlaneMesh ground")
	check(world.ground.material_override is ShaderMaterial, "ShaderMaterial ground")
	check(world._region_data.get("offlinePreviewMonstersOnly", false), "preview monsters remain offline only")
	check(Vector2i(int(world._region_data.spawn[0]), int(world._region_data.spawn[1])) == Vector2i(40, 12), "real arrival (40,12)")
	world.get_node("UI").hide()
	world._me.hide()
	# main stages model loading across frames (build_visual_step); flush like playable_smoke.gd.
	for spec in data.monsters:
		for i in range(int(spec.count)):
			var staged = world._entities[Region.preview_id(spec, i)]
			var steps := 0
			while not staged.visuals_ready and steps < 5000:
				var stage: int = staged._visual_stage
				var attach: int = staged._attach_phase
				staged.build_visual_step()
				steps += 1
				if not staged.visuals_ready and staged._visual_stage == stage and staged._attach_phase == attach:
					await get_tree().process_frame
			check(staged.visuals_ready, "%s instance %d visuals ready" % [spec.key, i])
	for spec in data.monsters:
		var ev: EntityView = world._entities[int(spec.previewId)]
		var rigs := skeletons(ev._model)
		check(rigs.size() == 1 and rigs[0].get_bone_count() == 65, str(spec.key) + " 65 bones")
		check(ev._anim != null, str(spec.key) + " AnimationPlayer")
		if not ev._anim:
			continue
		var clips: Array = []
		for clip in ev._anim.get_animation_list():
			if clip != "RESET":
				clips.append(clip)
		check(clips.size() == 4, str(spec.key) + " four clips")
		for category in ["idle", "walk", "defeat"]:
			var prefer: Array[String] = [category]
			var picked := ev._pick_clip(prefer)
			check(not picked.is_empty(), str(spec.key) + " resolves " + category + ": " + picked)
		# Attack clips on placeholder models are not named "attack"
		# (Bite_Front / SwordSlash / box_01 / "charges forward"); the game
		# plays them via spec.attackClip (see play_attack_towards), so the
		# test must resolve the same way instead of guessing "attack".
		check(spec.has("attackClip") and not str(spec.attackClip).is_empty(), str(spec.key) + " attackClip pinned to placeholder clip")
		var attack_pick := ev._pick_clip([str(spec.get("attackClip", "attack"))])
		check(not attack_pick.is_empty(), str(spec.key) + " resolves attackClip: " + attack_pick)
		ev._anim.play(ev._pick_clip(["idle"]), 0)
		ev._anim.advance(0)
		ev._anim.seek(0, true)
		ev._update_region_grounding()
		ev._anim.pause()
		ev.set_process(false)
	var camera := Camera3D.new()
	world.add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.current = true
	await shot(world, camera, Vector3(40, 90, 108), Vector3(40, 0, 44), 76, "staging-wide.png")
	for spec in data.monsters:
		for i in range(int(spec.count)):
			var ev2: EntityView = world._entities[Region.preview_id(spec, i)]
			check(camera.is_position_in_frustum(ev2.global_position + Vector3.UP * 2.4), str(spec.key) + " instance %d inside wide frame" % i)
	await shot(world, camera, Vector3(40, 19, 16.01), Vector3(40, 0, 16), 12, "ground-close.png")
	await shot(world, camera, Vector3(23, 5, 32), Vector3(18, 1.2, 24), 5, "spider-close.png")
	await shot(world, camera, Vector3(67, 5, 62), Vector3(62, 1.2, 56), 5, "grizzly-captain-close.png")
	print("ELBELAND_VERIFY ", "FAIL" if failed else "PASS")
	get_tree().quit(1 if failed else 0)
