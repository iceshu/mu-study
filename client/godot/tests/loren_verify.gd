extends Node

var failed := false
var output := OS.get_environment("MU_VERIFY_OUT")
const Region = preload("res://scripts/game/loren_region.gd")

const EXPECTED := [{"key": "axe_warrior", "name": "巨斧战士", "level": 75, "hp": 4688, "tplId": 104, "boss": false}, {"key": "lizard_warrior", "name": "冷血变异者", "level": 78, "hp": 4875, "tplId": 105, "boss": false}, {"key": "poison_golem", "name": "毒巨魔", "level": 84, "hp": 5250, "tplId": 106, "boss": false}, {"key": "queen_bee", "name": "嗜血蜂后", "level": 92, "hp": 5750, "tplId": 107, "boss": false}, {"key": "fire_golem", "name": "熔岩巨魔", "level": 102, "hp": 6375, "tplId": 108, "boss": false}, {"key": "erohim", "name": "炼狱魔王", "level": 128, "hp": 128000, "tplId": 109, "boss": true}]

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
	check(Region.MIN_LEVEL == 70 and Region.FEE == 5000 and Region.S12_MAP_ID == -1, "region constants MIN_LEVEL/FEE/S12")
	check(Region.MAP_ID == "loren" and Region.DISPLAY_NAME == "罗兰峡谷", "region MAP_ID/DISPLAY_NAME")
	check(int(data.minLevel) == Region.MIN_LEVEL and int(data.fee) == Region.FEE, "json minLevel/fee match region constants")
	check(str(data.name) == "罗兰峡谷" and data.s12MapId == null, "json name 罗兰峡谷 / s12MapId null")
	var go_src := FileAccess.get_file_as_string("res://../../server/internal/game/loren.go")
	check(go_src.contains("LorenMinLevel = %d" % Region.MIN_LEVEL) and go_src.contains("LorenFee      = %d" % Region.FEE) and go_src.contains("LorenTplFirst = %d" % Region.TPL_FIRST) and go_src.contains("LorenTplLast  = %d" % Region.TPL_LAST), "loren.go constants match client")
	var server_yaml := FileAccess.get_file_as_string("res://../../server/configs/server.yaml")
	var line := yaml_map_line(server_yaml, "loren")
	check(line.contains("minLevel: %d" % Region.MIN_LEVEL) and line.contains("fee: %d" % Region.FEE) and line.contains("name: 罗兰峡谷"), "server.yaml loren entry line: " + line.strip_edges())
	check(line.contains("safe: [[34, 4, 46, 16]]"), "server.yaml loren safe rect")
	var ids: Dictionary = {}
	for l in server_yaml.split("\n"):
		var t := l.strip_edges()
		if t.begins_with("- {id: "):
			var id := t.substr(7, t.find(",") - 7)
			check(not ids.has(id), "map id unique: " + id)
			ids[id] = true
	check(ids.has("loren"), "loren registered in server.yaml")

func verify_monsters(data: Dictionary) -> void:
	check(data.monsters.size() == 6, "five normal monsters and Erohim boss")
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
	for id in range(1, 104):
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
		check(monsters_yaml.contains("tplId: %d\n    name: %s\n    level: %d" % [int(expect.tplId), expect.name, int(expect.level)]), "%s present in monsters.yaml" % expect.key)
		check(int(spec.count) == (1 if bool(spec.boss) else 2) and spec.previewPositions.size() == int(spec.count), "%s count/previewPositions" % expect.key)
		check(ResourceLoader.exists(str(spec.model)), "%s placeholder model exists" % expect.key)
	for tpl in range(Region.TPL_FIRST, Region.TPL_LAST + 1):
		check(seen_tpl.has(tpl), "tplId %d present" % tpl)
	check(seen_tpl.size() == 6 and Region.TPL_FIRST == 104 and Region.TPL_LAST == 109, "tplId 104-109 continuous unique")
	var min_level := 9999
	for spec in data.monsters:
		min_level = mini(min_level, int(spec.level))
		check(bool(spec.boss) == (int(spec.tplId) == 109), "%s boss classification" % spec.key)
	check(min_level >= Region.MIN_LEVEL, "entry level does not exceed lowest monster level")

func verify_decor(world: Node3D, data: Dictionary) -> void:
	var count := 0
	var kinds := {}
	var lights := 0
	var clear := true
	var corridors := true
	var actual_bounds := true
	var spawn := Vector2(float(data.spawn[0]), float(data.spawn[1]))
	for child in world._props_root.get_children():
		if child is OmniLight3D:
			lights += 1
			check(not child.shadow_enabled, "decor light has no shadows")
		if child.has_meta("loren_glb"):
			count += 1
			kinds[child.get_meta("loren_glb")] = true
			var meshes: Array = []
			world._collect_mesh_instances(child, meshes)
			check(not meshes.is_empty(), "GLB meshes loaded: " + str(child.name))
			# Validate declared footprint against real transformed mesh vertices' AABBs.
			for mi in meshes:
				var bounds: AABB = mi.get_aabb()
				for corner in range(8):
					var local: Vector3 = child.global_transform.affine_inverse() * (mi.global_transform * bounds.get_endpoint(corner))
					var extent := Vector2(local.x * child.scale.x, local.z * child.scale.z).length()
					actual_bounds = actual_bounds and extent <= float(child.get_meta("decor_radius")) + 0.01
		if not child.has_meta("decor_radius"):
			continue
		var p := Vector2(child.position.x, child.position.z)
		var radius := float(child.get_meta("decor_radius"))
		clear = clear and p.distance_to(spawn) >= 3.0 + radius
		var to_safe := Vector2(maxf(maxf(34.0-p.x, p.x-46.0), 0), maxf(maxf(4.0-p.y, p.y-16.0), 0))
		clear = clear and to_safe.length() >= 3.0 + radius
		for spec in data.monsters:
			var center := Vector2(float(spec.x), float(spec.y))
			clear = clear and p.distance_to(center) >= 3.0 + float(spec.radius) + radius
			for pos in spec.previewPositions:
				clear = clear and p.distance_to(Vector2(float(pos[0]), float(pos[1]))) >= 3.0 + radius
			var closest := Geometry2D.get_closest_point_to_segment(p, spawn, center)
			corridors = corridors and p.distance_to(closest) >= 2.0 + radius
	check(count == data.props.size() and count > 0 and count <= 30, "decor actual GLB count=%d (1..30, matches JSON)" % count)
	check(kinds.size() <= 6, "decor GLB kinds=%d <=6" % kinds.size())
	check(lights == data.decor.lights.size() and lights <= 8, "decor lights=%d <=8" % lights)
	check(actual_bounds, "GLB footprints enclose actual transformed mesh bounds")
	check(clear, "all GLB/ridges/lava clear spawn, safe rect, server spawns+radius and previews by >=3")
	check(corridors, "all GLB/ridges/lava clear every spawn-to-monster corridor width >=4")
	var flat := true
	for x in range(6, 75):
		for z in range(6, 75):
			flat = flat and Region.height_at(x, z) == 0.0
	check(flat, "playable height_at all 4761 samples zero")
	check(world._walls.is_empty(), "collision walls unchanged empty")

func run() -> void:
	if output.is_empty():
		output = "/home/hatch/workspace/mu-game-work/loren-shots"
	DirAccess.make_dir_recursive_absolute(output)
	reparent(get_tree().root)
	get_tree().current_scene = null
	var app := get_tree().root.get_node("GameApp")
	app.offline = true
	app.map_id = "loren"
	app.my_entity_id = 1
	# Offline staging observer only — not the real arrival spawn.
	app.my_pos = Vector2i(40, 9)
	app._apply_map_change({"mapId": "loren", "entityId": 1, "x": 40, "y": 9})
	while app.transitioning:
		await get_tree().process_frame
	var world := get_tree().current_scene
	var data := Region.read_data()
	verify_constants(data)
	verify_monsters(data)
	verify_decor(world, data)
	check(GameApp.my_pos == Vector2i(40, 9), "observer at staging (40,9)")
	check(world._entities.size() == 12, "11 preview monsters + observer")
	check(world.ground.mesh is PlaneMesh, "PlaneMesh ground")
	check(world.ground.material_override is ShaderMaterial, "ShaderMaterial ground")
	check(world._region_data.get("offlinePreviewMonstersOnly", false), "preview monsters remain offline only")
	check(Vector2i(int(world._region_data.spawn[0]), int(world._region_data.spawn[1])) == Vector2i(40, 12), "real arrival (40,12)")
	check(world.map_display_name() == "罗兰峡谷", "minimap title 罗兰峡谷")
	check(world._region_data.get("id", "") == "loren", "region data loaded")
	# No Lorencia town props on Loren (darkforest lesson).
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
	var camera := Camera3D.new()
	world.add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.current = true
	# Capture both required viewport sizes after staged model construction.
	for resolution in [Vector2i(844, 390), Vector2i(1280, 720)]:
		get_window().size = resolution
		get_tree().root.content_scale_size = resolution
		await get_tree().process_frame
		await shot(world, camera, Vector3(40, 90, 108), Vector3(40, 0, 44), 76, "loren-%dx%d.png" % [resolution.x, resolution.y])
	await shot(world, camera, Vector3(51, 25, 37), Vector3(40, 0, 17), 31, "loren-spawn-close.png")
	# Use the real follow rig, its shipped medium preset, and a visible player.
	world._me.show()
	camera.current = false
	var rig: CameraFollow = world.camera_rig
	rig.apply_height_preset(1, false)
	rig._cam.current = true
	for point in [Vector2i(40, 12), Vector2i(56, 28), Vector2i(72, 40)]:
		GameApp.my_pos = point
		world._me.position = Vector3(point.x, 0, point.y)
		rig.global_position = world._me.global_position
		for frame in range(45):
			rig._update_rig(1.0 / 60.0)
			await get_tree().process_frame
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			var filename := "loren-default-%d-%d.png" % [point.x, point.y]
			check(get_viewport().get_texture().get_image().save_png(output + "/" + filename) == OK, filename)
		if point == Vector2i(40, 12):
			var visible_pools := 0
			for pool in world._props_root.get_children():
				if pool.has_meta("loren_lava") and not rig._cam.is_position_behind(pool.global_position):
					var pixel := rig._cam.unproject_position(pool.global_position)
					if Rect2(Vector2.ZERO, Vector2(1280, 720)).has_point(pixel):
						visible_pools += 1
			check(visible_pools >= 2, "default spawn camera sees >=2 lava pool centers: %d" % visible_pools)
	# R3 diagnostic: every pixel maps to playable [6,74] XZ ground.
	# Exclude props, lava pools, actors and sky from the red-pixel denominator.
	world._props_root.hide()
	for entity in world._entities.values():
		entity.hide()
	get_window().size = Vector2i(720, 720)
	get_tree().root.content_scale_size = Vector2i(720, 720)
	camera.current = true
	camera.position = Vector3(40, 100, 40)
	camera.look_at(Vector3(40, 0, 40), Vector3.FORWARD)
	camera.size = 68
	await get_tree().process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		check(get_viewport().get_texture().get_image().save_png(output + "/loren-playable-ground-mask.png") == OK, "playable ground diagnostic capture")
	print("LOREN_VERIFY ", "FAIL" if failed else "PASS")
	get_tree().quit(1 if failed else 0)
