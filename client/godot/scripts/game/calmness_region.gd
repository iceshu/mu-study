## Shared Calmness terrain. Teleport arrival is server-authored; monsters below are offline previews only.
extends RefCounted

static var _data: Dictionary = {}

static func read_data() -> Dictionary:
	if StaticGameData.is_ready:
		return StaticGameData.table("res://assets/calmness_region.json")
	if _data.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/calmness_region.json"))
		_data = parsed if parsed is Dictionary else {}
	return _data

static func height_at(_x: float, _z: float) -> float:
	return 0.0

static func build_ground(world: Node3D) -> void:
	# Same inclusive rectangle encoding as Lorencia map_data; source may have zero walls.
	# The preview dispatch clears _walls before calling us; do not alter map_world.
	world._walls.clear()
	for rect in read_data().get("walls", []):
		for y in range(int(rect[1]), int(rect[3]) + 1):
			for x in range(int(rect[0]), int(rect[2]) + 1):
				world._walls["%d,%d" % [x, y]] = true
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(80, 80)
	mesh.subdivide_width = 80
	mesh.subdivide_depth = 80
	world.ground.mesh = mesh
	world.ground.position = Vector3(40, 0, 40)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://assets/shaders/calmness_ground.gdshader")
	# Reuse Lorencia texture PNGs; all swamp colouring happens in the splat shader.
	mat.set_shader_parameter("tex_moss", preload("res://assets/textures/grass.png"))
	mat.set_shader_parameter("tex_mud", preload("res://assets/textures/dirt.png"))
	mat.set_shader_parameter("tex_stone", preload("res://assets/textures/cobble.png"))
	world.ground.material_override = mat

# Visual banks only. Leave the staging strip (34–46, 4–14), the south
# approach to the first pack and the SW camera sightline open.
const BANKS := [
	# model suffix, x, z, yaw, scale
	["tree_round", 31, 7, 32, 4.6], ["tree", 33, 4, 148, 3.2],
	["stone_b", 33, 8, 84, 1.2], ["flowerbed", 33, 10, 30, 0.86],
	["lantern", 33, 12, 45, 0.82], ["stone_b", 31, 13, 0, 0.75],
	["tree_blossom", 38, 2, 80, 4.1], ["flowerbed", 36, 3, 15, 1.0],
	["stone_b", 40, 3, 67, 0.94], ["tree_round", 44, 2, 95, 3.4],
	["tree", 49, 6, 5, 4.8], ["stone_b", 47, 7, 117, 1.3],
	["flowerbed", 47, 8.5, 42, 0.95], ["lantern", 47, 10, 15, 0.84],
	["tree_blossom", 49, 13, 135, 3.9], ["flowerbed", 47, 13, 70, 1.1],
	["stone_b", 48, 15, 30, 0.85], ["tree_round", 46, 18, 47, 3.6],
	["lantern", 44, 17, 65, 0.78], ["flowerbed", 44, 18.5, 108, 0.84],
	["stone_b", 36, 16, 14, 0.64], ["flowerbed", 35, 16, 25, 0.8],
	["lantern", 36, 19, 52, 0.8], ["tree", 32, 21, 115, 3.3],
	["stone_b", 34, 21, 66, 1.1], ["flowerbed", 35, 20, 9, 0.72],
]

static func place_props(world: Node3D) -> void:
	for row in BANKS:
		world._instance_env("mu_gen/mu_%s.glb" % row[0], row[1], row[2], row[3], row[4])

static func preview_id(monster: Dictionary, index: int) -> int:
	# Keep original species IDs; reserve a separate range for additional instances.
	return int(monster.previewId) if index == 0 else int(monster.previewId) + index * 100

static func spawn_preview(world: Node3D) -> void:
	if not GameApp.offline:
		return
	for monster in read_data().get("monsters", []):
		for i in range(int(monster.count)):
			var tile: Array = monster.previewPositions[i]
			var id := preview_id(monster, i)
			world._add_entity(id, monster.name, int(tile[0]), int(tile[1]), 1, 1)
			var ev: EntityView = world._entities[id]
			ev.set_server_hp(int(monster.hp), int(monster.hp))
			ev.set_meta("placeholder_stats", monster)
