## Shared Kalima terrain. Teleport arrival is server-authored; monsters below are offline previews only.
extends RefCounted

## Entry gates — must stay in sync with server/internal/game/kalima.go.
## 定稿 2026-11-13（锚定灰熊队长 + 卡利马公式）。
const MIN_LEVEL := 175 # lowest monster working level (守护者 Lv175)
const FEE := 10000
const S12_MAP_ID := -1 # unknown: no S12 map number found (json s12MapId null)
const MAP_ID := "kalima"
const DISPLAY_NAME := "卡利马"
const TPL_FIRST := 88
const TPL_LAST := 95
const BOSS_TPL := 95

static var _data: Dictionary = {}

static func read_data() -> Dictionary:
	if StaticGameData.is_ready:
		return StaticGameData.table("res://assets/kalima_region.json")
	if _data.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/kalima_region.json"))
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
	mat.shader = preload("res://assets/shaders/kalima_ground.gdshader")
	mat.set_shader_parameter("tex_stone", preload("res://assets/textures/stone_tiles.png"))
	mat.set_shader_parameter("tex_dirt", preload("res://assets/textures/dirt.png"))
	mat.set_shader_parameter("tex_cobble", preload("res://assets/textures/cobble.png"))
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
