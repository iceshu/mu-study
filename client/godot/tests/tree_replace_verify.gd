extends SceneTree

# --headless --script res://tests/tree_replace_verify.gd
# Authored Lorencia layout (2482a99), not a snapshot of runtime output.
# No interior walls/scatter. Inner grove and accents are native mu_gen props.
# Outer slots 1,2,4,5,7,9,11,12,13 survive the avenue/spacing guards;
# even slots also place rocks. Store their pre-conversion models + base scales
# so 8d29a34's Blender height ratios remain an independent oracle.
const DATA := "res://tests/tree_replace_baseline.json"
var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL: " + message)

func _initialize() -> void:
	call_deferred("run")

func collision_count(node: Node) -> int:
	var count := 1 if node is CollisionObject3D or node is CollisionShape3D else 0
	for child in node.get_children():
		count += collision_count(child)
	return count

func props(world: Node) -> Array:
	var out: Array = []
	for node in world._props_root.get_children():
		if node is Node3D and node.scene_file_path.begins_with("res://assets/models/env/"):
			out.append({"model": node.scene_file_path.trim_prefix("res://assets/models/env/"),
				"position": [node.position.x, node.position.y, node.position.z],
				"yaw": node.rotation_degrees.y, "scale": node.scale.x,
				"collisions": collision_count(node)})
	return out

func run() -> void:
	var app := root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_pos = Vector2i(50, 55)
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	for i in range(10):
		await process_frame
	var current := props(world)
	var baseline: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	var measurements: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/tree_replace_heights.json"))
	var mapping: Dictionary = measurements.mapping
	var heights: Dictionary = measurements.heights
	var regex := RegEx.new()
	regex.compile('"(tree[_-][^"/]*\\.glb)"')
	var sources := ["res://scripts/game/map_world.gd"]
	for dir in ["res://scripts/game", "res://assets"]:
		for filename in DirAccess.get_files_at(dir):
			if "region" in filename and filename.get_extension() in ["gd", "json"]:
				sources.append(dir + "/" + filename)
	for source in sources:
		check(regex.search(FileAccess.get_file_as_string(source)) == null, "Kenney tree reference in " + source)
	check(world._walls.size() == int(baseline.wall_count), "wall count unchanged")
	check(current.size() == baseline.props.size(), "exact authored prop count")
	var replaced := 0
	var trees := 0
	var used := {}
	for i in range(baseline.props.size()):
		var old: Dictionary = baseline.props[i]
		var old_pos := Vector3(old.position[0], old.position[1], old.position[2])
		# The fountain/path and chest/fence share positions. Match by GLB too.
		var expected: String = mapping[old.model].model if mapping.has(old.model) else old.model
		var best := -1
		var best_d := 0.01
		for j in range(current.size()):
			if used.has(j) or current[j].model != expected:
				continue
			var now_pos: Vector3 = Vector3(current[j].position[0], current[j].position[1], current[j].position[2])
			var d := now_pos.distance_to(old_pos)
			if d < best_d:
				best_d = d
				best = j
		var label := "%d %s" % [i, old.model]
		check(best != -1, label + " present at baseline position")
		if best == -1:
			continue
		used[best] = true
		var now: Dictionary = current[best]
		check(absf(float(now.yaw) - float(old.yaw)) < 0.001, label + " yaw unchanged")
		check(now.collisions == old.collisions, label + " collisions unchanged")
		if mapping.has(old.model):
			var spec: Dictionary = mapping[old.model]
			check(now.model == spec.model, label + " mapped model")
			var before := float(old.scale) * float(heights[old.model].height)
			var after := float(now.scale) * float(heights.get(now.model, {"height": 0.0}).height)
			check(absf(after / before - 1.0) < 0.10, label + " height within 10%")
			check(absf(float(now.scale) / (float(old.scale) * float(spec.factor)) - 1.0) < 0.0001, label + " measured scale factor")
			replaced += 1
		else:
			check(now.model == old.model and absf(float(now.scale) - float(old.scale)) < 0.00001, label + " unrelated prop unchanged")
		if "tree" in str(now.model):
			check(str(now.model).begins_with("mu_gen/") and FileAccess.file_exists("res://assets/models/env/" + str(now.model)), label + " tree resolves to mu_gen GLB")
			trees += 1
	check(replaced == 12, "nine outer trees and three rocks use measured conversions")
	check(trees == 16, "landmark, six grove trees and nine outer trees")
	for j in range(current.size()):
		if used.has(j):
			continue
		check(false, "unexpected prop: " + str(current[j]))
	print("tree_replace_verify: %s (%d failures, %d replacements, %d trees, %d props, %d baseline)" % ["PASS" if failures == 0 else "FAIL", failures, replaced, trees, current.size(), baseline.props.size()])
	quit(0 if failures == 0 else 1)
