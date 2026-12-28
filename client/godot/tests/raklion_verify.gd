extends Node

var output := OS.get_environment("RAKLION_OUTPUT")
var failed := false

func _ready() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	print(("PASS " if ok else "FAIL ") + message)
	failed = failed or not ok

# CPU skinning of actual vertices, not bind-pose AABB / Skeleton proxy boxes.
func lowest_vertex(node: Node, origin: Node3D) -> float:
	var low := INF
	if node is MeshInstance3D and node.is_visible_in_tree() and node.mesh:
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

func run() -> void:
	if output.is_empty():
		output = "/home/hatch/workspace/raklion-verification"
	reparent(get_tree().root)
	get_tree().current_scene = null
	var app := get_tree().root.get_node("GameApp")
	app.offline = true
	app.map_id = "raklion"
	app.my_entity_id = 1
	app.my_name = "离线验收"
	await app._apply_map_change({"mapId":"raklion", "entityId":1, "x":40, "y":12})
	var world := get_tree().current_scene
	check(world._entities.size() == 7, "six monsters + player")
	var report: Array = []
	for spec in preload("res://scripts/game/raklion_region.gd").read_data().monsters:
		var ev = world._entities[int(spec.previewId)]
		# Scene entry and model attachment are now staged across frames.
		while not ev.visuals_ready:
			if not ev.build_visual_step():
				await get_tree().process_frame
		check(ev._anim != null, str(spec.key) + " rig animation player")
		var attack: Array[String] = [str(spec.get("attackClip", "attack")), "slash"]
		for category in [["idle"], ["walk"], attack, ["defeat"]]:
			var prefer: Array[String] = []
			prefer.assign(category)
			check(ev._pick_clip(prefer) != "", str(spec.key) + " clip " + str(prefer))
		var idle_prefer: Array[String] = ["idle"]
		var idle: String = ev._pick_clip(idle_prefer)
		ev._anim.play(idle, 0)
		ev._anim.advance(0)
		ev._anim.seek(0, true)
		var baseline := lowest_vertex(ev._model, ev)
		var samples: Array = []
		for step in range(129):
			var t := float(step) / 128.0
			ev._anim.seek(ev._anim.get_animation(idle).length * t, true)
			ev._update_region_grounding()
			samples.append(lowest_vertex(ev._model, ev))
		var min_y: float = samples.min()
		var max_y: float = samples.max()
		check(min_y > -0.06 and max_y < 0.06, str(spec.key) + " idle grounded [-0.06, 0.06]")
		print("FEET ", spec.key, " offset=", spec.yOffset, " min=", min_y, " max=", max_y)
		report.append({"key":spec.key,"yOffset":spec.yOffset,"idleMinY":baseline,"samples":samples})
		ev._anim.seek(0, true)
		ev._update_region_grounding()
		ev._anim.pause()
	var f := FileAccess.open(output + "/feet.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(report, "  "))
	f.close()
	# Render all six using the actual world, neutral verification camera.
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.position = Vector3(40, 44, 78)
	cam.look_at(Vector3(40, 0, 40))
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 48
	cam.current = true
	await get_tree().process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(output + "/six-monsters.png")
	# Exercise walk-on trigger and real deferred scene swap both ways.
	await app._apply_map_change({"mapId":"devias", "entityId":1})
	for target in ["raklion", "devias"]:
		world = get_tree().current_scene
		var portal: Dictionary = {}
		for p in world._region_data.get("portals", []):
			if p.target == target:
				portal = p
		check(not portal.is_empty(), "portal to " + target)
		check(not world.is_blocked(int(portal.x), int(portal.y)), "portal tile walkable " + target)
		world._me.tile = Vector2i(portal.x, portal.y)
		await get_tree().process_frame
		await get_tree().process_frame
		while app.transitioning:
			await get_tree().process_frame
		check(app.map_id == target, "walk-on transition " + target)
		check(get_tree().current_scene._me.tile == app.my_pos, "spawn synced " + target)
	var maps: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/map_data.json")).maps
	check(maps.lorencia.portals[0].target == "devias", "Lorencia topology unchanged")
	get_tree().quit(1 if failed else 0)
