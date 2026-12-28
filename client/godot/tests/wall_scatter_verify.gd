extends SceneTree

const OUT := "/home/hatch/workspace/verification/wall-scatter"
const BASELINE := "res://tests/wall_scatter_baseline.json"
const MAPS := ["dungeon", "bloodcastle", "devilsquare", "lorencia", "noria"]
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

# 2482a99 opened both forests. Exercise the sparse pine palette on a separate
# ten-tile strip spanning all ten hash slots, never mixed into live counts.
func check_forest_strip(world, mid: String, spawn: Vector2i) -> void:
	var walls: Dictionary = world._walls
	var original: Node3D = world._props_root
	var strip := Node3D.new()
	world.add_child(strip)
	world._props_root = strip
	world._walls = {}
	for dx in range(10, 20):
		world._walls["%d,%d" % [spawn.x + dx, spawn.y + 10]] = true
	if mid == "lorencia":
		world._walls["%d,%d" % [spawn.x + 12, spawn.y + 3]] = true
	world._build_fallback_wall_visuals()
	world._props_root = original
	world._walls = walls
	check(strip.get_child_count() == 10, mid + " forest strip count / crossroads clearance")
	var pines := 0
	for prop in strip.get_children():
		var model: String = prop.scene_file_path.get_file().get_basename()
		check(prop.position.z == spawn.y + 10 and model in ["mu_tree_pine", "mu_stone_a", "mu_stone_b"], mid + " forest strip palette and row")
		if model == "mu_tree_pine":
			pines += 1
	check(pines == 1, mid + " one pine per ten hash slots")
	strip.free()

func run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var capture := "--baseline" in OS.get_cmdline_user_args()
	var baseline: Dictionary = {} if capture else JSON.parse_string(FileAccess.get_file_as_string(BASELINE))
	var recorded := {}
	var app := root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_name = "Wall scatter preview"
	for mid in MAPS:
		app.map_id = mid
		app.my_pos = Vector2i(1, 1)
		var world = load("res://scenes/map.tscn").instantiate()
		root.add_child(world)
		await settle()
		# Invoke ONLY wall scatter into a separate root: authored props are not part
		# of this assertion, and neither are other ground builders' decorations.
		var original: Node3D = world._props_root
		var isolated := Node3D.new()
		world.add_child(isolated)
		world._props_root = isolated
		world._build_fallback_wall_visuals()
		world._props_root = original
		var manifest: Array = []
		var counts := {}
		var dead := 0
		var seen := {}
		if mid != "lorencia":
			var mat: ShaderMaterial = world.ground.material_override
			check(world._town_center == Vector2(app.my_pos) and world._town_center == mat.get_shader_parameter("town_center"), mid + " CPU and shader heights centered at spawn")
		for prop in isolated.get_children():
			var model: String = prop.scene_file_path.get_file().get_basename()
			counts[model] = int(counts.get(model, 0)) + 1
			manifest.append([model, str(prop.position), str(prop.rotation_degrees), str(prop.scale)])
			var dx: int = abs(int(prop.position.x) - app.my_pos.x)
			var dz: int = abs(int(prop.position.z) - app.my_pos.y)
			check(dx <= 32 and dz <= 32 and (dx >= 10 or dz >= 10), mid + " tile bounds/spawn clearance")
			check(ResourceLoader.exists(prop.scene_file_path), mid + " model resolves")
			var tile := Vector2i(prop.position.x, prop.position.z)
			check(not seen.has(tile) and world._walls.has("%d,%d" % [tile.x, tile.y]) and world.is_blocked(tile.x, tile.y), mid + " distinct collision tile " + str(tile))
			seen[tile] = true
			if model == "mu_deadtree":
				dead += 1
			if not capture and mid in ["dungeon", "bloodcastle", "devilsquare"]:
				check(model in ["mu_stone_a", "mu_stone_b", "mu_deadtree"], mid + " no living trees/pines")
		if mid in ["lorencia", "noria"]:
			check(world._walls.is_empty() and manifest.is_empty(), mid + " open map has no collision walls or wall props")
			check_forest_strip(world, mid, app.my_pos)
		else:
			check(manifest.size() == 220, mid + " eligible walls fill cap 220")
		if not capture:
			var old: Array = baseline[mid]
			check(old.size() == manifest.size(), mid + " placement count unchanged")
			if mid in ["lorencia", "noria"]:
				check(old == manifest, mid + " open-map manifest unchanged")
			else:
				check(dead > 0 and dead * 6 <= manifest.size(), mid + " dead trees minority <= 1/6")
				for i in range(min(old.size(), manifest.size())):
					check(old[i][1] == manifest[i][1] and old[i][2] == manifest[i][2], mid + " tile/height/yaw unchanged")
		recorded[mid] = manifest
		print("WALL_COUNTS %s %s" % [mid, JSON.stringify(counts)])
		isolated.queue_free()
		await settle()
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
				root.get_texture().get_image().save_png(OUT + "/%s_%s_%dx%d.png" % ["before" if capture else "after", mid, size.x, size.y])
		world.queue_free()
		await settle()
	if capture:
		var file := FileAccess.open(BASELINE, FileAccess.WRITE)
		file.store_string(JSON.stringify(recorded, "\t"))
	print("wall_scatter_verify: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)
