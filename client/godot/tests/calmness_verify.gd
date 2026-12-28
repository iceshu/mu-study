extends Node

var failed := false
var output := OS.get_environment("CALMNESS_OUTPUT")
const Region = preload("res://scripts/game/calmness_region.gd")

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

# Actual skinned vertices: bind AABBs cannot detect a tail displaced by idle pose.
func lowest_vertex(node: Node, origin: Node3D) -> float:
	var low := INF
	if node is MeshInstance3D and node.mesh:
		var mi := node as MeshInstance3D
		var sk := mi.get_node_or_null(mi.skeleton) as Skeleton3D
		if sk:
			sk.force_update_all_bone_transforms()
		for surface in range(mi.mesh.get_surface_count()):
			var arrays := mi.mesh.surface_get_arrays(surface)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var bones: Variant = arrays[Mesh.ARRAY_BONES]
			var weights: Variant = arrays[Mesh.ARRAY_WEIGHTS]
			for i in range(verts.size()):
				var v := verts[i]
				if sk and mi.skin and bones != null and weights != null:
					v = Vector3.ZERO
					var stride: int = bones.size() / verts.size()
					for k in range(stride):
						var slot := i * stride + k
						if weights[slot] == 0:
							continue
						var bind: int = bones[slot]
						var bone := mi.skin.get_bind_bone(bind)
						if bone < 0:
							bone = sk.find_bone(mi.skin.get_bind_name(bind))
						v += (sk.get_bone_global_pose(bone) * mi.skin.get_bind_pose(bind) * verts[i]) * weights[slot]
				low = minf(low, (origin.global_transform.affine_inverse() * mi.global_transform * v).y)
	for child in node.get_children():
		low = minf(low, lowest_vertex(child, origin))
	return low

func shot(world: Node3D, camera: Camera3D, eye: Vector3, focus: Vector3, size: float, filename: String) -> void:
	camera.position = eye
	camera.look_at(focus)
	camera.size = size
	await get_tree().process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		check(get_viewport().get_texture().get_image().save_png(output + "/" + filename) == OK, filename)

func verify_map(world: Node3D) -> void:
	var data := Region.read_data()
	check(data.minLevel == 150, "minimum level 150")
	check(Vector2i(int(data.layout.previewCameraStart[0]), int(data.layout.previewCameraStart[1])) == Vector2i(40, 9) and GameApp.my_pos == Vector2i(40, 9), "observer starts inside draft staging area, not real spawn")
	# Read the repository source, not a second expected collision copy.
	var source := ProjectSettings.globalize_path("res://../../" + str(data.wallSource.path))
	var tmj: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(source))
	var collision: Array = []
	for layer in tmj.layers:
		if layer.name == "collision":
			collision = layer.data
	check(collision.size() == 6400, "source collision 80 x 80")
	var mismatch := 0
	var blocked := 0
	for y in range(80):
		for x in range(80):
			var expected := int(collision[y * 80 + x]) != 0
			blocked += int(expected)
			if world.is_blocked(x, y) != expected:
				mismatch += 1
	check(mismatch == 0, "all 6400 wall cells match TMJ; blocked=%d" % blocked)
	check(blocked == int(data.wallSource.blockedCells) and world._walls.size() == blocked, "wall count matches metadata")
	check(world.is_blocked(-1, 40) and world.is_blocked(80, 40) and world.is_blocked(40, -1) and world.is_blocked(40, 80), "map bounds blocked")
	var draft_path := "/home/hatch/workspace/mu-game-work/calmness_region_draft.json"
	var draft: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(draft_path))
	var total := 0
	for i in range(data.monsters.size()):
		var spec: Dictionary = data.monsters[i]
		var expected: Dictionary = draft.monsters[i]
		check(spec.key == expected.key and spec.x == expected.x and spec.y == expected.y and spec.count == expected.count, str(spec.key) + " draft centre/count")
		check(spec.previewPositions.size() == int(spec.count), str(spec.key) + " explicit placement count")
		for j in range(int(spec.count)):
			var ev: EntityView = world._entities[Region.preview_id(spec, j)]
			var pos: Array = spec.previewPositions[j]
			check(ev.tile == Vector2i(int(pos[0]), int(pos[1])) and Vector2(ev.tile).distance_to(Vector2(float(expected.x), float(expected.y))) <= float(expected.radius) and not world.is_blocked(ev.tile.x, ev.tile.y), str(spec.key) + " instance %d at draft centre/radius" % j)
			total += 1
	check(total == 25 and data.monsters[-1].previewPositions.size() == 1 and world._entities[int(data.monsters[-1].previewId)].tile == Vector2i(40, 70), "24 normals + solo Medusa (40,70)")
	var mat := world.ground.material_override as ShaderMaterial
	check(mat != null, "splat ShaderMaterial")
	if mat:
		for slot in ["tex_moss", "tex_mud", "tex_stone"]:
			check(mat.get_shader_parameter(slot) is Texture2D, "bound texture " + slot)

func run() -> void:
	if output.is_empty():
		output = "/home/hatch/workspace/verification/calmness-map"
	DirAccess.make_dir_recursive_absolute(output)
	reparent(get_tree().root)
	get_tree().current_scene = null
	var app := get_tree().root.get_node("GameApp")
	app.offline = true
	app.map_id = "calmness"
	app.my_entity_id = 1
	# This is only a test observer, NOT a region entry/spawn definition.
	app.my_pos = Vector2i(40, 9)
	app._apply_map_change({"mapId":"calmness", "entityId":1, "x":40, "y":9})
	while app.transitioning:
		await get_tree().process_frame
	var world := get_tree().current_scene
	check(world._entities.size() == 26, "25 monsters + test observer")
	verify_map(world)
	check(world.ground.mesh is PlaneMesh, "PlaneMesh ground")
	check(world._region_data.get("offlinePreviewMonstersOnly", false), "preview monsters remain offline only")
	check(Vector2i(int(world._region_data.spawn[0]), int(world._region_data.spawn[1])) == Vector2i(40, 12) and world._region_data.get("portals", []).is_empty(), "real arrival (40,12); entry via existing teleport NPC, no portals")
	world.get_node("UI").hide()
	world._me.hide()
	# main stages model loading across frames (build_visual_step); flush like elbeland_verify / darkforest_verify.
	for spec in Region.read_data().monsters:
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
	var report: Array = []
	for spec in Region.read_data().monsters:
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
		for category in ["idle", "walk", "attack", "defeat"]:
			var prefer: Array[String] = [category]
			var picked := ev._pick_clip(prefer)
			check(not picked.is_empty(), str(spec.key) + " resolves " + category + ": " + picked)
			if spec.key == "poison_tree_spirit":
				check(picked.begins_with("PoisonTreeSpirit "), "named poison export")
		ev._anim.play(ev._pick_clip(["idle"]), 0)
		ev._anim.advance(0)
		ev._anim.seek(0, true)
		ev._update_region_grounding()
		var baseline := lowest_vertex(ev._model, ev)
		report.append({"key":spec.key, "lowestY":baseline, "scale":spec.scale, "yOffset":spec.yOffset, "clips":clips})
		print("GROUND ", spec.key, " ", baseline)
		if OS.get_environment("CALMNESS_CALIBRATE") != "1":
			check(absf(baseline) < 0.025, str(spec.key) + " idle tail/feet on ground")
		ev._anim.pause()
		ev.set_process(false)
	var file := FileAccess.open(output + "/models.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "  "))
	file.close()
	var camera := Camera3D.new()
	world.add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.current = true
	await shot(world, camera, Vector3(40, 90, 108), Vector3(40, 0, 44), 76, "staging-wide.png")
	for spec in Region.read_data().monsters:
		for i in range(int(spec.count)):
			var ev: EntityView = world._entities[Region.preview_id(spec, i)]
			for height in [0.0, 3.8 if spec.boss else 2.4]:
				check(camera.is_position_in_frustum(ev.global_position + Vector3.UP * height), str(spec.key) + " instance %d inside wide frame" % i)
	await shot(world, camera, Vector3(46, 7, 79), Vector3(40, 1.8, 70), 7, "medusa-close.png")
	await shot(world, camera, Vector3(23, 5, 32), Vector3(18, 1.2, 24), 5, "tree-spirit-close.png")
	await shot(world, camera, Vector3(40, 19, 16.01), Vector3(40, 0, 16), 12, "ground-close.png")
	if DisplayServer.get_name() != "headless":
		# Vertical camera sees only ground here: centre ROI cannot include models/sky/UI.
		var image := get_viewport().get_texture().get_image()
		var colors := {}
		var low := 1.0
		var high := 0.0
		for y in range(image.get_height() / 3, image.get_height() * 2 / 3, 2):
			for x in range(image.get_width() / 3, image.get_width() * 2 / 3, 2):
				var c := image.get_pixel(x, y)
				colors[c.to_html(false)] = true
				var luminance := c.get_luminance()
				low = minf(low, luminance)
				high = maxf(high, luminance)
		check(colors.size() > 128 and high - low > 0.05, "textured ground pixels: %d colours; luminance span %.3f" % [colors.size(), high - low])
	else:
		print("SKIP ground pixel check: requires rendered run")
	print("CALMNESS_VERIFY ", "FAIL" if failed else "PASS")
	get_tree().quit(1 if failed else 0)
