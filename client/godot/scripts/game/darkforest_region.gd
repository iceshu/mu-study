## Shared Dark Forest terrain. Teleport arrival is server-authored; monsters below are offline previews only.
extends RefCounted

## Entry gates — must stay in sync with server/internal/game/darkforest.go.
## 定稿 2026-11-13（锚定灰熊队长 + 卡利马公式）。
const MIN_LEVEL := 110
const FEE := 10000
const MAP_ID := "darkforest"
const DISPLAY_NAME := "幽暗森林"
const TPL_FIRST := 61
const TPL_LAST := 67
const BOSS_TPL := 67

static var _data: Dictionary = {}

static func read_data() -> Dictionary:
	if StaticGameData.is_ready:
		return StaticGameData.table("res://assets/darkforest_region.json")
	if _data.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/darkforest_region.json"))
		_data = parsed if parsed is Dictionary else {}
	return _data

static func height_at(_x: float, _z: float) -> float:
	return 0.0

static func build_ground(world: Node3D) -> void:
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
	mat.shader = preload("res://assets/shaders/darkforest_ground.gdshader")
	mat.set_shader_parameter("tex_moss", preload("res://assets/textures/grass.png"))
	mat.set_shader_parameter("tex_mud", preload("res://assets/textures/dirt.png"))
	mat.set_shader_parameter("tex_stone", preload("res://assets/textures/cobble.png"))
	world.ground.material_override = mat

static func preview_id(monster: Dictionary, index: int) -> int:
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
