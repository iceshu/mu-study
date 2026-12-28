extends SceneTree

const OUT := "/home/hatch/workspace/verification/map-props"
var failures := 0

func check(ok: bool, message: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", message])
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func settle() -> void:
	for i in range(8):
		await process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw

func run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var baseline := "--baseline" in OS.get_cmdline_user_args()
	var app := root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_name = "Map props preview"
	for mid in ["noria", "dungeon", "bloodcastle", "devilsquare", "lorencia"]:
		app.map_id = mid
		app.my_pos = Vector2i(1, 1) # Actual spawn must come from map data.
		var world = load("res://scenes/map.tscn").instantiate()
		root.add_child(world)
		await settle()
		# Identify authored scenery independently: wall scatter now legitimately
		# includes dead trees, so model name alone cannot identify authored props.
		var actual_root: Node3D = world._props_root
		var authored_root := Node3D.new()
		world.add_child(authored_root)
		world._props_root = authored_root
		world._place_env_props()
		world._props_root = actual_root
		var authored := {}
		for node in authored_root.get_children():
			authored[str(node.scene_file_path) + str(node.position)] = true
		authored_root.queue_free()
		var counts := {}
		var manifest: Array = []
		for prop in world._props_root.get_children():
			if prop.scene_file_path.is_empty():
				continue # Lights and ambient particles are not model instances.
			var path: String = prop.scene_file_path
			var model := path.get_file().get_basename()
			counts[model] = int(counts.get(model, 0)) + 1
			manifest.append([path, str(prop.position), str(prop.rotation_degrees), str(prop.scale)])
			check(path.ends_with(".glb") and FileAccess.file_exists(path) and ResourceLoader.exists(path), mid + " resolves " + str(prop.name))
			if not baseline and mid != "lorencia":
				var forbidden := ["windmill", "stall", "cart", "campfire"]
				if mid != "noria":
					forbidden.append_array(["house", "tavern", "fountain", "flowerbed"])
				for word in forbidden:
					check(not word in model, mid + " excludes " + word + ": " + model)
				var spawn := Vector2(app.my_pos)
				check(Vector2(prop.position.x, prop.position.z).distance_to(spawn) >= 3.0, mid + " spawn clearance " + str(prop.name))
				# Ground builder has its own pre-existing scattered rocks/trees.
				# Check only this change's scenery, not that untouched terrain dressing.
				if mid == "devilsquare" and authored.has(path + str(prop.position)) and ("pillar" in model or "deadtree" in model or "lantern" in model):
					check(Vector2(prop.position.x, prop.position.z).distance_to(Vector2(20, 20)) >= 10.0, "Devil Square authored scenery keeps fighting centre open")
				for portal in world._region_data.get("portals", []):
					check(Vector2(prop.position.x, prop.position.z).distance_to(Vector2(portal.x, portal.y)) >= 3.0, mid + " portal clearance " + str(prop.name))
		if mid == "lorencia":
			check(counts.get("mu_windmill", 0) == 1 and counts.get("mu_fountain", 0) == 1, "Lorencia landmark counts")
			for stall in ["mu_stall", "mu_stall_green", "mu_stall_plain"]:
				check(counts.get(stall, 0) == 1, "Lorencia one " + stall)
			var houses := 0
			for model in counts:
				if "house" in model or "tavern" in model:
					houses += counts[model]
			# 2482a99 widened the crossroads: tavern, house2/3, one A and two B.
			check(houses == 6, "Lorencia six buildings incl tavern")
			var baseline_path := "res://tests/map_props_lorencia_baseline.json"
			if not baseline:
				check(FileAccess.file_exists(baseline_path), "Lorencia baseline manifest present")
				if FileAccess.file_exists(baseline_path):
					check(JSON.parse_string(FileAccess.get_file_as_string(baseline_path)) == manifest, "Lorencia every model/position/yaw/scale unchanged")
		var phase := "before" if baseline else "after"
		var file := FileAccess.open(OUT + "/%s_%s_manifest.json" % [phase, mid], FileAccess.WRITE)
		file.store_string(JSON.stringify(manifest, "\t"))
		print("PROP_COUNTS %s %s" % [mid, JSON.stringify(counts)])
		world.camera_rig.target = null
		world.camera_rig.set_process(false)
		var camera: Camera3D = world.camera_rig.get_node("Camera3D")
		var focus := Vector3(app.my_pos.x, 0, app.my_pos.y + 8)
		camera.global_position = focus + Vector3(-19, 34, 26)
		camera.look_at(focus)
		for size in [Vector2i(1280, 720), Vector2i(844, 390)]:
			root.size = size
			await settle()
			if DisplayServer.get_name() != "headless":
				root.get_texture().get_image().save_png(OUT + "/%s_%s_%dx%d.png" % [phase, mid, size.x, size.y])
		world.queue_free()
		await settle()
	print("MAP_PROPS failures=%d" % failures)
	quit(1 if failures else 0)
