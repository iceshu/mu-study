extends SceneTree

# --headless --path client/godot --script res://tests/env_swap4_verify.gd
# Verifies Tripo swap of green stall / plain stall / campfire / wood cart.

const ENV := "res://assets/models/env/"
const MAP_WORLD := "res://scripts/game/map_world.gd"
const OUT := "/home/hatch/workspace/verification/env-swap-4"

# Expected placements relative to town center (my_pos), matching prior Kenney spots.
const EXPECTED := [
	{"model": "mu_gen/mu_stall_green.glb", "dx": -3.5, "dz": 4.0, "yaw": 110.0, "scl": 2.15},
	{"model": "mu_gen/mu_stall_plain.glb", "dx": 3.0, "dz": -4.0, "yaw": 40.0, "scl": 2.58},
	{"model": "mu_gen/mu_campfire.glb", "dx": -1.5, "dz": 5.5, "yaw": 15.0, "scl": 0.64},
	{"model": "mu_gen/mu_cart_wood.glb", "dx": 5.5, "dz": 2.5, "yaw": 60.0, "scl": 1.51},
	{"model": "mu_gen/mu_cart_wood.glb", "dx": -5.5, "dz": -2.5, "yaw": -50.0, "scl": 1.51},
]

const FORBIDDEN_KENNEY := [
	"stall-green.glb",
	"\"stall.glb\"",
	"campfire_logs.glb",
	"\"cart.glb\"",
	"cart-high.glb",
]

var failures := 0

func check(ok: bool, message: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", message])
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)

	# 1) New GLBs exist and load as PackedScene.
	var unique_models := {}
	for spec in EXPECTED:
		unique_models[spec.model] = true
	for model in unique_models.keys():
		var path: String = ENV + str(model)
		check(FileAccess.file_exists(path), "file exists " + str(model))
		check(ResourceLoader.exists(path), "ResourceLoader.exists " + str(model))
		var packed = load(path)
		check(packed != null and packed is PackedScene, "loads as PackedScene " + str(model))

	# 2) Source: Kenney names gone from _place_env_props; new names + scl present.
	var src: String = FileAccess.get_file_as_string(MAP_WORLD)
	var place_fn_start: int = src.find("func _place_env_props()")
	check(place_fn_start >= 0, "_place_env_props present")
	var place_fn_end: int = src.find("\nfunc ", place_fn_start + 1)
	if place_fn_end < 0:
		place_fn_end = src.length()
	var place_body: String = src.substr(place_fn_start, place_fn_end - place_fn_start)
	for kenney in FORBIDDEN_KENNEY:
		check(place_body.find(kenney) < 0, "Kenney gone from _place_env_props: " + kenney)
	check(place_body.find("mu_gen/mu_stall_green.glb") >= 0 and place_body.find("2.15") >= 0, "green stall scl 2.15 in source")
	check(place_body.find("mu_gen/mu_stall_plain.glb") >= 0 and place_body.find("2.58") >= 0, "plain stall scl 2.58 in source")
	check(place_body.find("mu_gen/mu_campfire.glb") >= 0 and place_body.find("0.64") >= 0, "campfire scl 0.64 in source")
	check(place_body.find("mu_gen/mu_cart_wood.glb") >= 0 and place_body.find("1.51") >= 0, "cart scl 1.51 in source")
	# Red stall untouched.
	check(place_body.find("mu_gen/mu_stall.glb") >= 0, "red mu_stall kept")

	# 3) Runtime placements: position/yaw/scl match table (relative to spawn).
	var app = root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_name = "EnvSwap4"
	app.map_id = "lorencia"
	app.my_pos = Vector2i(50, 55)
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	for i in range(12):
		await process_frame

	var sx: float = float(app.my_pos.x)
	var sz: float = float(app.my_pos.y)
	var found := {}
	for child in world._props_root.get_children():
		var prop := child as Node3D
		if prop == null or prop.scene_file_path.is_empty():
			continue
		var rel: String = prop.scene_file_path.trim_prefix(ENV)
		var key: String = "%s@%.2f,%.2f" % [rel, prop.position.x - sx, prop.position.z - sz]
		found[key] = prop

	for spec in EXPECTED:
		var want_key: String = "%s@%.2f,%.2f" % [spec.model, spec.dx, spec.dz]
		var prop = found.get(want_key, null)
		check(prop != null, "placed " + want_key)
		if prop == null:
			continue
		check(absf(prop.rotation_degrees.y - float(spec.yaw)) < 0.01, "%s yaw=%.1f" % [want_key, prop.rotation_degrees.y])
		check(absf(prop.scale.x - float(spec.scl)) < 0.001, "%s scl=%.3f (want %.2f)" % [want_key, prop.scale.x, spec.scl])
		check(absf(prop.position.y) < 2.5, "%s not floating/sunk wildly y=%.3f" % [want_key, prop.position.y])

	var manifest: Array = []
	for spec in EXPECTED:
		var want_key: String = "%s@%.2f,%.2f" % [spec.model, spec.dx, spec.dz]
		var prop = found.get(want_key, null)
		if prop != null:
			manifest.append({
				"model": spec.model,
				"position": [prop.position.x, prop.position.y, prop.position.z],
				"yaw": prop.rotation_degrees.y,
				"scale": prop.scale.x,
			})
	var mf: FileAccess = FileAccess.open(OUT + "/placements.json", FileAccess.WRITE)
	mf.store_string(JSON.stringify(manifest, "\t"))

	print("ENV_SWAP4 failures=%d" % failures)
	quit(1 if failures else 0)
