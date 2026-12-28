## Shared Loren terrain. Teleport arrival is server-authored; monsters below are offline previews only.
extends RefCounted

## Entry gates — must stay in sync with server/internal/game/loren.go.
## 魔炼之地原版名称/等级；普通数值锚定 dungeon_guard，首领锚定 kanturu_curse_lord，全部 half-up。
const MIN_LEVEL := 70
const FEE := 5000
const S12_MAP_ID := -1 # unknown: no S12 map number found (json s12MapId null)
const MAP_ID := "loren"
const DISPLAY_NAME := "罗兰峡谷"
const TPL_FIRST := 104
const TPL_LAST := 109
# Siege-map scaffold uses Land of Trials monsters; Erohim is the boss.

static var _data: Dictionary = {}

static func read_data() -> Dictionary:
	if StaticGameData.is_ready:
		return StaticGameData.table("res://assets/loren_region.json")
	if _data.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/loren_region.json"))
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
	mat.shader = preload("res://assets/shaders/loren_ground.gdshader")
	mat.set_shader_parameter("tex_stone", preload("res://assets/textures/stone_tiles.png"))
	mat.set_shader_parameter("tex_dirt", preload("res://assets/textures/dirt.png"))
	mat.set_shader_parameter("tex_cobble", preload("res://assets/textures/cobble.png"))
	world.ground.material_override = mat

## Purely visual props: no collision, no terrain displacement, all under the occlusion root.
static func place_props(world: Node3D) -> void:
	var data := read_data()
	for p in data.props:
		world._instance_env(str(p[0]), float(p[1]), float(p[2]), float(p[3]), float(p[4]))
		var node: Node3D = world._props_root.get_child(world._props_root.get_child_count() - 1)
		node.set_meta("loren_glb", str(p[0]))
		node.set_meta("decor_radius", float(data.decor.footprintRadii[p[0]]) * float(p[4]))
	var rock := ShaderMaterial.new()
	rock.shader = preload("res://assets/shaders/loren_ridge.gdshader")
	var border: Dictionary = data.decor.boundary
	for edge in range(4):
		for i in range(8):
			var along := float(border.min) + i * (float(border.max) - float(border.min)) / 7.0
			var p := Vector2(along, float(border.min) if edge == 0 else float(border.max))
			if edge >= 2:
				p = Vector2(float(border.min) if edge == 2 else float(border.max), along)
			# Two overlapping chunky masses per slot (64 total).
			for piece in range(2):
				var r := float(border.radius) * (1.0 if piece == 0 else 0.72)
				var offset := Vector2(1.8, 0.25) if edge < 2 else Vector2(0.25, 1.8)
				var center := p + offset * (float(piece) - 0.5)
				var node := MeshInstance3D.new()
				node.name = "TrialRidge_%d_%d_%d" % [edge, i, piece]
				node.mesh = _ridge_mesh(edge * 80 + i * 2 + piece, r, r)
				node.material_override = rock
				node.position = Vector3(center.x, 0, center.y)
				node.rotation.y = sin(float(edge * 39 + i * 7 + piece)) * PI
				node.set_meta("decor_radius", r)
				world._props_root.add_child(node)
	var lava := ShaderMaterial.new()
	lava.shader = preload("res://assets/shaders/loren_lava.gdshader")
	for p in data.decor.lavaPools:
		# Flat irregular fan, world Y stays exactly zero.
		var vertices := PackedVector3Array()
		var uvs := PackedVector2Array()
		for i in range(24):
			var a := TAU * i / 24.0
			var b := TAU * (i + 1) / 24.0
			# Bounded perturbation keeps the declared conservative footprint valid.
			var ra := 0.85 + 0.08 * sin(a * 5.0 + float(p[0])) + 0.06 * cos(a * 7.0 + float(p[1]))
			var rb := 0.85 + 0.08 * sin(b * 5.0 + float(p[0])) + 0.06 * cos(b * 7.0 + float(p[1]))
			uvs.append(Vector2.ZERO)
			uvs.append(Vector2(cos(b), sin(b)))
			uvs.append(Vector2(cos(a), sin(a)))
			vertices.append(Vector3.ZERO)
			vertices.append(Vector3(cos(b) * float(p[2]) * rb, 0, sin(b) * float(p[3]) * rb))
			vertices.append(Vector3(cos(a) * float(p[2]) * ra, 0, sin(a) * float(p[3]) * ra))
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var pool := MeshInstance3D.new()
		pool.name = "TrialLava_%d" % world._props_root.get_child_count()
		pool.set_meta("loren_lava", true)
		pool.mesh = mesh
		pool.material_override = lava
		pool.position = Vector3(float(p[0]), 0, float(p[1]))
		pool.set_meta("decor_radius", maxf(float(p[2]), float(p[3])))
		world._props_root.add_child(pool)
	for p in data.decor.lights:
		var light := OmniLight3D.new()
		light.name = "TrialEmberLight"
		light.position = Vector3(float(p[0]), float(p[2]), float(p[1]))
		light.light_color = Color(1.0, 0.3, 0.045)
		light.light_energy = 0.70
		light.omni_range = 5.5
		light.light_specular = 0.0
		light.shadow_enabled = false
		world._props_root.add_child(light)

## Six irregular rings, broad broken plateau; no needle/cone silhouette.
static func _ridge_mesh(seed_value: int, radius: float, _base_height: float) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7103 + seed_value * 97
	var h := radius * rng.randf_range(0.8, 1.3)
	var sides := 11
	var levels := 6
	var rings: Array = []
	for level in range(levels):
		var ring := PackedVector3Array()
		for i in range(sides):
			var angle := TAU * i / float(sides)
			var t := float(level) / float(levels - 1)
			var r := radius * lerpf(0.92, 0.46, t) * rng.randf_range(0.88, 1.06)
			ring.append(Vector3(cos(angle) * r, h * t * rng.randf_range(0.92, 1.04), sin(angle) * r))
		rings.append(ring)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_smooth_group(-1)
	for level in range(levels - 1):
		for i in range(sides):
			var j := (i + 1) % sides
			for v in [rings[level][i], rings[level + 1][i], rings[level][j], rings[level][j], rings[level + 1][i], rings[level + 1][j]]:
				surface.add_vertex(v)
	for i in range(1, sides - 1):
		for v in [rings[levels - 1][0], rings[levels - 1][i + 1], rings[levels - 1][i]]:
			surface.add_vertex(v)
	surface.generate_normals()
	return surface.commit()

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
