extends Node

var failed := false
var output := OS.get_environment("MU_VERIFY_OUT")
const Region = preload("res://scripts/game/crywolf_region.gd")

const EXPECTED := [
	{"key": "hammer_scout", "name": "刺锤侦察兵", "level": 97, "hp": 45000, "tplId": 68, "boss": false},
	{"key": "lance_scout", "name": "长矛侦察兵", "level": 97, "hp": 45000, "tplId": 69, "boss": false},
	{"key": "bow_scout", "name": "魔弓侦察兵", "level": 97, "hp": 45000, "tplId": 70, "boss": false},
	{"key": "dark_werewolf", "name": "暗黑血狼人", "level": 118, "hp": 110000, "tplId": 71, "boss": false},
	{"key": "dark_defender", "name": "暗黑防御者", "level": 132, "hp": 140000, "tplId": 72, "boss": false},
	{"key": "dark_sweeper", "name": "暗黑扫荡者", "level": 134, "hp": 164000, "tplId": 73, "boss": false},
	{"key": "hero_scout", "name": "英雄侦察兵", "level": 123, "hp": 120000, "tplId": 74, "boss": false},
	{"key": "hero_werewolf", "name": "英雄血狼人", "level": 127, "hp": 123000, "tplId": 75, "boss": false},
	{"key": "dark_sorcerer", "name": "暗黑咒术师", "level": 134, "hp": 95000, "tplId": 76, "boss": false},
	{"key": "dark_commander", "name": "暗黑指挥官", "level": 135, "hp": 1000000, "tplId": 77, "boss": false},
	{"key": "balgass", "name": "巴卡斯司令官", "level": 135, "hp": 400000, "tplId": 78, "boss": true},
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

func yaml_map_line(text: String, id: String) -> String:
	for line in text.split("\n"):
		if line.contains("{id: %s," % id):
			return line
	return ""

func verify_constants(data: Dictionary) -> void:
	check(Region.MIN_LEVEL == 97 and Region.FEE == 10000 and Region.S12_MAP_ID == 34 and Region.OFFICIAL_ENTRY_LEVEL == 10, "region constants MIN_LEVEL/FEE")
	check(Region.MAP_ID == "crywolf" and Region.DISPLAY_NAME == "狼魂要塞", "region MAP_ID/DISPLAY_NAME")
	check(int(data.minLevel) == Region.MIN_LEVEL and int(data.fee) == Region.FEE, "json minLevel/fee match region constants")
	check(str(data.name) == "狼魂要塞" and int(data.s12MapId) == 34, "json name 狼魂要塞 / s12MapId 34")
	var go_src := FileAccess.get_file_as_string("res://../../server/internal/game/crywolf.go")
	check(go_src.contains("CrywolfMinLevel = %d" % Region.MIN_LEVEL) and go_src.contains("CrywolfFee      = %d" % Region.FEE) and go_src.contains("CrywolfTplFirst = %d" % Region.TPL_FIRST) and go_src.contains("CrywolfTplLast  = %d" % Region.TPL_LAST), "crywolf.go constants match client")
	var server_yaml := FileAccess.get_file_as_string("res://../../server/configs/server.yaml")
	var line := yaml_map_line(server_yaml, "crywolf")
	check(line.contains("minLevel: %d" % Region.MIN_LEVEL) and line.contains("fee: %d" % Region.FEE) and line.contains("name: 狼魂要塞"), "server.yaml crywolf entry line: " + line.strip_edges())
	check(line.contains("safe: [[34, 4, 46, 16]]"), "server.yaml crywolf safe rect")
	var ids: Dictionary = {}
	for l in server_yaml.split("\n"):
		var t := l.strip_edges()
		if t.begins_with("- {id: "):
			var id := t.substr(7, t.find(",") - 7)
			check(not ids.has(id), "map id unique: " + id)
			ids[id] = true
	check(ids.has("crywolf"), "crywolf registered in server.yaml")

func verify_monsters(data: Dictionary) -> void:
	check(data.monsters.size() == 11, "ten monsters + boss")
	var monsters_yaml := FileAccess.get_file_as_string("res://../../server/configs/monsters.yaml")
	# Every tplId in monsters.yaml must be unique (no collision with 1-67).
	var yaml_tpl: Dictionary = {}
	for l in monsters_yaml.split("\n"):
		var t := l.strip_edges()
		if t.begins_with("tplId: ") and l.begins_with("    tplId"):
			var id := int(t.substr(7))
			if yaml_tpl.has(id):
				check(false, "monsters.yaml tplId %d unique" % id)
			yaml_tpl[id] = true
	for id in range(1, 68):
		if not yaml_tpl.has(id):
			check(false, "pre-existing tplId %d still present" % id)
	check(yaml_tpl.size() == 109, "monsters.yaml has 109 unique tplIds")
	var seen_tpl: Dictionary = {}
	var seen_name: Dictionary = {}
	for i in range(EXPECTED.size()):
		var expect: Dictionary = EXPECTED[i]
		var spec: Dictionary = data.monsters[i]
		check(spec.key == expect.key and spec.name == expect.name and int(spec.level) == int(expect.level) and int(spec.hp) == int(expect.hp), "%s name/level/hp" % expect.key)
		check(int(spec.tplId) == int(expect.tplId), "%s tplId %d" % [expect.key, expect.tplId])
		check(bool(spec.get("boss", false)) == bool(expect.boss), "%s boss flag" % expect.key)
		check(int(spec.level) >= Region.MIN_LEVEL, "%s level >= entry level" % expect.key)
		check(not seen_tpl.has(int(spec.tplId)), "%s tplId unique" % expect.key)
		check(not seen_name.has(str(spec.name)), "%s name unique" % expect.key)
		seen_tpl[int(spec.tplId)] = true
		seen_name[str(spec.name)] = true
		check(RegEx.create_from_string("(?m)^    tplId: %d\\n(?:    [^\\n]*\\n)*?    name: %s\\n    level: %d\\n" % [int(expect.tplId), expect.name, int(expect.level)]).search(monsters_yaml) != null, "%s present in monsters.yaml" % expect.key)
		var want_count := 1 if expect.boss else 2
		check(int(spec.count) == want_count and spec.previewPositions.size() == want_count, "%s count/previewPositions" % expect.key)
		check(ResourceLoader.exists(str(spec.model)), "%s placeholder model exists" % expect.key)
	for tpl in range(Region.TPL_FIRST, Region.TPL_LAST + 1):
		check(seen_tpl.has(tpl), "tplId %d present" % tpl)
	check(seen_tpl.size() == 11 and Region.TPL_FIRST == 68 and Region.TPL_LAST == 78 and Region.BOSS_TPL == 78, "tplId 68-78 continuous unique")
	var min_level := 9999
	for spec in data.monsters:
		min_level = mini(min_level, int(spec.level))
	check(min_level == Region.MIN_LEVEL, "entry level equals lowest monster level")

func run() -> void:
	if output.is_empty():
		output = "/home/hatch/workspace/verification/crywolf"
	DirAccess.make_dir_recursive_absolute(output)
	reparent(get_tree().root)
	get_tree().current_scene = null
	var app := get_tree().root.get_node("GameApp")
	app.offline = true
	app.map_id = "crywolf"
	app.my_entity_id = 1
	# Offline staging observer only — not the real arrival spawn.
	app.my_pos = Vector2i(40, 9)
	app._apply_map_change({"mapId": "crywolf", "entityId": 1, "x": 40, "y": 9})
	while app.transitioning:
		await get_tree().process_frame
	var world := get_tree().current_scene
	var data := Region.read_data()
	verify_constants(data)
	verify_monsters(data)
	check(GameApp.my_pos == Vector2i(40, 9), "observer at staging (40,9)")
	check(world._entities.size() == 22, "21 preview monsters + observer")
	check(world.ground.mesh is PlaneMesh, "PlaneMesh ground")
	check(world.ground.material_override is ShaderMaterial, "ShaderMaterial ground")
	check(world._region_data.get("offlinePreviewMonstersOnly", false), "preview monsters remain offline only")
	check(Vector2i(int(world._region_data.spawn[0]), int(world._region_data.spawn[1])) == Vector2i(40, 12), "real arrival (40,12)")
	check(world.map_display_name() == "狼魂要塞", "minimap title 狼魂要塞")
	check(world._region_data.get("id", "") == "crywolf", "region data loaded")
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
	var boss_spec: Dictionary = data.monsters[data.monsters.size() - 1]
	var boss_top := float(boss_spec.scale) * 0.98 + float(boss_spec.yOffset)
	check(boss_top < 2.45, "boss placeholder top %.2f below nameplate y=2.45" % boss_top)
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
	await shot(world, camera, Vector3(21, 5, 32), Vector3(16, 1.2, 24), 5, "scout-close.png")
	await shot(world, camera, Vector3(45, 6, 74), Vector3(40, 1.6, 66), 7, "boss-close.png")
	print("CRYWOLF_VERIFY ", "FAIL" if failed else "PASS")
	get_tree().quit(1 if failed else 0)
