extends Node

var failed := false
var output := OS.get_environment("MU_VERIFY_OUT")
const Region = preload("res://scripts/game/karutan_region.gd")

const EXPECTED := [
	{"key": "poisonous_scorpion", "name": "剧毒勾尾蝎", "level": 170, "hp": 10625, "tplId": 96, "boss": false},
	{"key": "bone_scorpion", "name": "白骨勾尾蝎", "level": 176, "hp": 11000, "tplId": 97, "boss": false},
	{"key": "orkus", "name": "黑暗独角猿", "level": 183, "hp": 11438, "tplId": 98, "boss": false},
	{"key": "golog", "name": "黑暗四臂猿", "level": 189, "hp": 11813, "tplId": 99, "boss": false},
	{"key": "crypta", "name": "金甲勇士", "level": 196, "hp": 12250, "tplId": 100, "boss": false},
	{"key": "crypos", "name": "黄蜂女王", "level": 202, "hp": 12625, "tplId": 101, "boss": false},
	{"key": "condra", "name": "幽灵石巨人", "level": 209, "hp": 13063, "tplId": 102, "boss": false},
	{"key": "nacondra", "name": "邪灵石巨人", "level": 215, "hp": 13438, "tplId": 103, "boss": false},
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
	check(Region.MIN_LEVEL == 170 and Region.FEE == 10000 and Region.S12_MAP_ID == -1, "region constants MIN_LEVEL/FEE/S12")
	check(Region.MAP_ID == "karutan" and Region.DISPLAY_NAME == "卡伦特", "region MAP_ID/DISPLAY_NAME")
	check(int(data.minLevel) == Region.MIN_LEVEL and int(data.fee) == Region.FEE, "json minLevel/fee match region constants")
	check(str(data.name) == "卡伦特" and data.s12MapId == null, "json name 卡伦特 / s12MapId null")
	var go_src := FileAccess.get_file_as_string("res://../../server/internal/game/karutan.go")
	check(go_src.contains("KarutanMinLevel = %d" % Region.MIN_LEVEL) and go_src.contains("KarutanFee      = %d" % Region.FEE) and go_src.contains("KarutanTplFirst = %d" % Region.TPL_FIRST) and go_src.contains("KarutanTplLast  = %d" % Region.TPL_LAST), "karutan.go constants match client")
	var server_yaml := FileAccess.get_file_as_string("res://../../server/configs/server.yaml")
	var line := yaml_map_line(server_yaml, "karutan")
	check(line.contains("minLevel: %d" % Region.MIN_LEVEL) and line.contains("fee: %d" % Region.FEE) and line.contains("name: 卡伦特"), "server.yaml karutan entry line: " + line.strip_edges())
	check(line.contains("safe: [[34, 4, 46, 16]]"), "server.yaml karutan safe rect")
	var ids: Dictionary = {}
	for l in server_yaml.split("\n"):
		var t := l.strip_edges()
		if t.begins_with("- {id: "):
			var id := t.substr(7, t.find(",") - 7)
			check(not ids.has(id), "map id unique: " + id)
			ids[id] = true
	check(ids.has("karutan"), "karutan registered in server.yaml")

func verify_monsters(data: Dictionary) -> void:
	check(data.monsters.size() == 8, "eight normal monsters (no boss)")
	var monsters_yaml := FileAccess.get_file_as_string("res://../../server/configs/monsters.yaml")
	# Every tplId in monsters.yaml must be unique (no collision with 1-95).
	var yaml_tpl: Dictionary = {}
	for l in monsters_yaml.split("\n"):
		var t := l.strip_edges()
		if t.begins_with("tplId: ") and l.begins_with("    tplId"):
			var id := int(t.substr(7))
			if yaml_tpl.has(id):
				check(false, "monsters.yaml tplId %d unique" % id)
			yaml_tpl[id] = true
	for id in range(1, 96):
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
		check(int(spec.count) == 2 and spec.previewPositions.size() == 2, "%s count/previewPositions" % expect.key)
		check(ResourceLoader.exists(str(spec.model)), "%s placeholder model exists" % expect.key)
	for tpl in range(Region.TPL_FIRST, Region.TPL_LAST + 1):
		check(seen_tpl.has(tpl), "tplId %d present" % tpl)
	check(seen_tpl.size() == 8 and Region.TPL_FIRST == 96 and Region.TPL_LAST == 103, "tplId 96-103 continuous unique")
	var min_level := 9999
	for spec in data.monsters:
		min_level = mini(min_level, int(spec.level))
		check(not bool(spec.get("boss", false)), "%s must not be boss" % spec.key)
	check(min_level == Region.MIN_LEVEL, "entry level equals lowest monster level")

func segment_distance(p: Vector2, a: Vector2, b: Vector2) -> float:
	return p.distance_to(a + (b - a) * clampf((p - a).dot(b - a) / a.distance_squared_to(b), 0.0, 1.0))

func verify_decor(world: Node3D, data: Dictionary) -> void:
	check(data.decor.roads.size() == 3, "three independent curved paths")
	for path in data.decor.roads:
		check(path.size() == 8, "path eight points matches shader road_points[24]")
	check(data.decor.ruinGroups.size() >= 5 and data.decor.ruinGroups.size() <= 7, "five to seven ruin groups")
	for spec in data.props:
		check(spec[0] != "mu_lantern", "no thin copper lanterns")
	var count := 0
	var types: Dictionary = {}
	var lights := 0
	var safe := Rect2(34, 4, 12, 12)
	var spawn := Vector2(float(data.spawn[0]), float(data.spawn[1]))
	for node in world._props_root.get_children():
		if node is OmniLight3D:
			lights += 1
			check(not node.shadow_enabled, "decor light shadows disabled")
		if node.has_meta("decor_glb"):
			count += 1
			types[node.get_meta("decor_glb")] = true
		if not node.has_meta("decor_radius"):
			continue
		var radius := float(node.get_meta("decor_radius"))
		var p := Vector2(node.position.x, node.position.z)
		# Expand the configured disk with actual mesh bounds, including rotated descendants.
		if node.has_meta("decor_glb"):
			var meshes: Array = []
			world._collect_mesh_instances(node, meshes)
			for mi in meshes:
				var box: AABB = mi.get_aabb()
				for k in range(8):
					var v: Vector3 = mi.global_transform * box.get_endpoint(k)
					radius = maxf(radius, Vector2(v.x, v.z).distance_to(p))
		var valid := p.distance_to(spawn) >= radius + 3.0
		var nearest := Vector2(clampf(p.x, safe.position.x, safe.end.x), clampf(p.y, safe.position.y, safe.end.y))
		valid = valid and p.distance_to(nearest) >= radius + 3.0
		for m in data.monsters:
			var center := Vector2(float(m.x), float(m.y))
			valid = valid and p.distance_to(center) >= radius + 5.0
			valid = valid and segment_distance(p, spawn, center) >= radius + 2.0
			for point in m.previewPositions:
				valid = valid and p.distance_to(Vector2(float(point[0]), float(point[1]))) >= radius + 3.0
		check(valid, "decor clearance %s at %s radius %.2f" % [node.name, p, radius])
	check(count == data.props.size() and count > 0 and count <= 30, "actual GLB count %d / configured %d <=30" % [count, data.props.size()])
	check(types.size() <= 6, "GLB types %d <=6" % types.size())
	check(lights == 4 and lights <= 8, "decor lights %d <=8" % lights)
	var flat := true
	for x in range(6, 75):
		for z in range(6, 75):
			flat = flat and is_zero_approx(Region.height_at(x, z))
	check(flat, "playable height_at 4761 samples ==0")
	check(world._walls.is_empty(), "collision walls unchanged empty")

func run() -> void:
	if output.is_empty():
		output = OS.get_environment("KARUTAN_OUTPUT")
	if output.is_empty():
		output = "/home/hatch/workspace/verification/karutan"
	DirAccess.make_dir_recursive_absolute(output)
	reparent(get_tree().root)
	get_tree().current_scene = null
	var app := get_tree().root.get_node("GameApp")
	app.offline = true
	app.map_id = "karutan"
	app.my_entity_id = 1
	# Offline staging observer only — not the real arrival spawn.
	app.my_pos = Vector2i(40, 9)
	app._apply_map_change({"mapId": "karutan", "entityId": 1, "x": 40, "y": 9})
	while app.transitioning:
		await get_tree().process_frame
	var world := get_tree().current_scene
	var data := Region.read_data()
	verify_constants(data)
	verify_monsters(data)
	verify_decor(world, data)
	check(GameApp.my_pos == Vector2i(40, 9), "observer at staging (40,9)")
	check(world._entities.size() == 17, "16 preview monsters + observer")
	check(world.ground.mesh is PlaneMesh, "PlaneMesh ground")
	check(world.ground.material_override is ShaderMaterial, "ShaderMaterial ground")
	check(world._region_data.get("offlinePreviewMonstersOnly", false), "preview monsters remain offline only")
	check(Vector2i(int(world._region_data.spawn[0]), int(world._region_data.spawn[1])) == Vector2i(40, 12), "real arrival (40,12)")
	check(world.map_display_name() == "卡伦特", "minimap title 卡伦特")
	check(world._region_data.get("id", "") == "karutan", "region data loaded")
	# No Lorencia town props on Karutan (darkforest lesson).
	# map.tscn ships OmniLight3D named TavernLight/FountainLight/StallLight — ignore those.
	var prop_names := ""
	var props_root: Node = world.get_node_or_null("Props")
	if props_root:
		for child in props_root.get_children():
			var n := str(child.name).to_lower()
			if "tavern" in n or "fountain" in n or "windmill" in n or "stall" in n or "house" in n:
				prop_names += child.name + ","
	check(prop_names.is_empty(), "no town props residual: " + prop_names)
	world.get_node("UI").hide()
	world._me.hide()
	# main stages model loading across frames (build_visual_step); flush like darkforest_verify / elbeland_verify.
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
		check(spec.has("attackClip") and not str(spec.attackClip).is_empty(), str(spec.key) + " attackClip pinned to placeholder clip")
		var attack_pick := ev._pick_clip([str(spec.get("attackClip", "attack"))])
		check(not attack_pick.is_empty(), str(spec.key) + " resolves attackClip: " + attack_pick)
		ev._anim.play(ev._pick_clip(["idle"]), 0)
		ev._anim.advance(0)
		ev._anim.seek(0, true)
		ev._update_region_grounding()
		ev._anim.pause()
		ev.set_process(false)
	var top_spec: Dictionary = data.monsters[data.monsters.size() - 1]
	var top_h := float(top_spec.scale) * 0.98 + float(top_spec.yOffset)
	check(top_h < 2.45, "highest placeholder top %.2f below nameplate y=2.45" % top_h)
	var camera := Camera3D.new()
	world.add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.current = true
	get_window().size = Vector2i(1280, 720)
	get_tree().root.content_scale_size = Vector2i(1280, 720)
	await shot(world, camera, Vector3(40, 90, 108), Vector3(40, 0, 40), 91, "decor-1280x720.png")
	get_window().size = Vector2i(844, 390)
	get_tree().root.content_scale_size = Vector2i(844, 390)
	await shot(world, camera, Vector3(40, 90, 108), Vector3(40, 0, 40), 91, "decor-844x390.png")
	await shot(world, camera, Vector3(40, 21, 30), Vector3(40, 0, 10), 32, "decor-spawn-close.png")
	# Original monster framing assertions retained.
	await shot(world, camera, Vector3(40, 90, 108), Vector3(40, 0, 44), 76, "staging-wide.png")
	for spec in data.monsters:
		for i in range(int(spec.count)):
			var ev2: EntityView = world._entities[Region.preview_id(spec, i)]
			check(camera.is_position_in_frustum(ev2.global_position + Vector3.UP * 2.4), str(spec.key) + " instance %d inside wide frame" % i)
	await shot(world, camera, Vector3(40, 19, 16.01), Vector3(40, 0, 16), 12, "ground-close.png")
	# 出生点近景（安全区中心附近）。
	await shot(world, camera, Vector3(40, 12, 20.01), Vector3(40, 0, 12), 10, "spawn-close.png")
	# 最高怪邪灵石巨人。
	await shot(world, camera, Vector3(45, 6, 70), Vector3(40, 1.6, 62), 7, "nacondra-close.png")
	# Actual follow camera, default middle preset; no synthetic overview camera.
	get_window().size = Vector2i(1280, 720)
	get_tree().root.content_scale_size = Vector2i(1280, 720)
	world._me.show()
	world._me.set_process(false)
	var rig: CameraFollow = world.camera_rig
	rig.set_process(false)
	rig.apply_height_preset(1, false)
	rig.distance = 22.0
	rig.pitch_deg = 50.0
	rig.yaw_deg = -45.0
	rig._cam.current = true
	check(rig.height_preset_index == 1 and rig._cam.projection == Camera3D.PROJECTION_PERSPECTIVE, "default gameplay middle camera perspective")
	var locations := {"spawn": Vector3(40, 0, 12), "monsters": Vector3(40, 0, 40), "boundary": Vector3(72, 0, 65)}
	for label in locations:
		world._me.position = locations[label]
		rig.global_position = world._me.global_position
		rig._update_rig(1.0)
		for frame in range(4):
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		check(get_viewport().get_texture().get_image().save_png(output + "/gameplay-" + label + "-1280x720.png") == OK, "default camera " + label)
	print("KARUTAN_VERIFY ", "FAIL" if failed else "PASS")
	get_tree().quit(1 if failed else 0)
