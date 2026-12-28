## Shared Karutan terrain. Teleport arrival is server-authored; monsters below are offline previews only.
extends RefCounted

## Entry gates — must stay in sync with server/internal/game/karutan.go.
## 定稿 2026-11-13（锚定灰熊队长 + 卡利马公式）。
const MIN_LEVEL := 170 # lowest monster working level; PC entry 170 from Dark Forest
const FEE := 10000
const S12_MAP_ID := -1 # unknown: no S12 map number found (json s12MapId null)
const MAP_ID := "karutan"
const DISPLAY_NAME := "卡伦特"
const TPL_FIRST := 96
const TPL_LAST := 103
# No boss — official/Fandom pages have no Boss column; do not promote Nacondra.

static var _data: Dictionary = {}

static func read_data() -> Dictionary:
	if StaticGameData.is_ready:
		return StaticGameData.table("res://assets/karutan_region.json")
	if _data.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/karutan_region.json"))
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
	mat.shader = preload("res://assets/shaders/karutan_ground.gdshader")
	mat.set_shader_parameter("tex_stone", preload("res://assets/textures/stone_tiles.png"))
	mat.set_shader_parameter("tex_dirt", preload("res://assets/textures/dirt.png"))
	mat.set_shader_parameter("tex_cobble", preload("res://assets/textures/cobble.png"))
	var roads := PackedVector2Array()
	for path in read_data().decor.roads:
		for point in path:
			roads.append(Vector2(float(point[0]), float(point[1])))
	mat.set_shader_parameter("road_points", roads)
	world.ground.material_override = mat

## Everything is visual-only, parented to the occlusion root. All materials shared.
static func _material(color: Color, glow: float = 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.7
	mat.emission_enabled = glow > 0.0
	mat.emission = color
	mat.emission_energy_multiplier = glow
	return mat

static func _mesh(world: Node3D, mesh: Mesh, mat: Material, pos: Vector3, radius: float, label: String) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = mesh
	node.material_override = mat
	node.position = pos
	node.set_meta("decor_radius", radius)
	world._props_root.add_child(node)
	return node

## Thick chamfered mesa blocks: coherent vertical faces, stepped shoulders, planar cap.
static func _canyon_mesh(seed_value: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var rings: Array[PackedVector3Array] = []
	var footprint := PackedVector2Array()
	for j in range(8):
		var angle := TAU * float(j) / 8.0 + PI / 8.0
		footprint.append(Vector2(cos(angle), sin(angle)) * rng.randf_range(0.91, 1.0))
	for level in range(4):
		var ring := PackedVector3Array()
		var setback: float = [1.0, 0.98, 0.94, 0.87][level]
		for p in footprint:
			ring.append(Vector3(p.x * setback, float(level) / 3.0, p.y * setback))
		rings.append(ring)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for level in range(3):
		for j in range(8):
			var k := (j + 1) % 8
			for v in [rings[level][j], rings[level + 1][j], rings[level][k], rings[level][k], rings[level + 1][j], rings[level + 1][k]]:
				st.set_smooth_group(-1)
				st.add_vertex(v)
	for j in range(8):
		for v in [Vector3(0, 1, 0), rings[3][(j + 1) % 8], rings[3][j]]:
			st.set_smooth_group(-1)
			st.add_vertex(v)
	st.generate_normals()
	return st.commit()

static func place_props(world: Node3D) -> void:
	var data := read_data()
	var gold := _material(Color(1.0, 0.65, 0.08), 0.45)
	var sandstone := ShaderMaterial.new()
	sandstone.shader = preload("res://assets/shaders/karutan_sandstone.gdshader")
	var water := ShaderMaterial.new()
	water.shader = preload("res://assets/shaders/karutan_oasis.gdshader")
	# _instance_env grades GLBs once per source; only the gold bands are local.
	for spec in data.props:
		world._instance_env("mu_gen/%s.glb" % spec[0], float(spec[1]), float(spec[2]), float(spec[3]), float(spec[4]))
		var node: Node3D = world._props_root.get_child(world._props_root.get_child_count() - 1)
		node.set_meta("decor_glb", str(spec[0]))
		# Conservative bounding disk; verified against instantiated mesh world AABBs.
		node.set_meta("decor_radius", float(spec[4]) * 0.8)
		if spec[0] == "mu_pillar":
			var ratio := float(spec[4]) / 1.65
			for y in [0.18 * ratio, 3.45 * ratio]:
				var band := CylinderMesh.new()
				band.top_radius = 0.54 * ratio
				band.bottom_radius = 0.54 * ratio
				band.height = 0.13
				band.radial_segments = 8
				_mesh(world, band, gold, Vector3(float(spec[1]), y, float(spec[2])), 0.54 * ratio, "RelicGoldBand")
	var decor: Dictionary = data.decor
	# Offset, broken sandstone shelves outside the playable region; shared material.
	var rng := RandomNumberGenerator.new()
	rng.seed = int(decor.cliffSeed)
	var cliffs: Array[ArrayMesh] = []
	for i in range(6):
		cliffs.append(_canyon_mesh(421 + i))
	for side in range(4):
		for i in range(16):
			if i == 5 or i == 12:
				continue
			var along := -3.5 + float(i) * float(decor.cliffStep) + rng.randf_range(-1.3, 1.3)
			var edge := float(decor.cliffInset) if side % 2 == 0 else 80.0 - float(decor.cliffInset)
			edge += rng.randf_range(-0.7, 0.7)
			var pos := Vector3(edge, 0, along) if side < 2 else Vector3(along, 0, edge)
			var radius := float(decor.cliffRadius)
			var rock := _mesh(world, cliffs[(i + side) % 6], sandstone, pos, radius, "CanyonRim")
			rock.scale = Vector3(radius, rng.randf_range(4.0, 9.5), radius)
			rock.rotation.y = rng.randf_range(0, TAU)
	# Group plinths and fallen masonry are visual-only; height_at and walls stay untouched.
	for point in decor.ruinGroups:
		var center := Vector3(float(point[0]), 0.24, float(point[1]))
		var base := BoxMesh.new()
		base.size = Vector3(5.4, 0.48, 2.6)
		_mesh(world, base, sandstone, center, 3.0, "RuinPlinth")
		var fallen := BoxMesh.new()
		fallen.size = Vector3(1.7, 0.9, 1.1)
		var block := _mesh(world, fallen, sandstone, center + Vector3(0, 0.25, 2.1), 1.05, "FallenSandstone")
		block.rotation = Vector3(0.12, 0.4, 0.18)
	# One continuous irregular fan: UV radius drives depth, shallow edge and fading wet sand.
	for spec in decor.oases:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in range(32):
			st.set_uv(Vector2.ZERO)
			st.add_vertex(Vector3.ZERO)
			for j in [i + 1, i]:
				var angle := TAU * float(j) / 32.0
				var unit := Vector2(cos(angle), sin(angle))
				var radius := float(spec[2]) * (0.90 + 0.065 * sin(angle * 3.0 + 0.7) + 0.035 * sin(angle * 7.0))
				st.set_uv(unit)
				st.add_vertex(Vector3(unit.x * radius, 0, unit.y * radius))
		st.generate_normals()
		_mesh(world, st.commit(), water, Vector3(float(spec[0]), 0.035, float(spec[1])), float(spec[2]), "Oasis")
	for point in decor.lights:
		var lamp := OmniLight3D.new()
		lamp.name = "KarutanLanternLight"
		lamp.position = Vector3(float(point[0]), 2.4, float(point[1]))
		lamp.light_color = Color(1.0, 0.72, 0.22)
		lamp.light_energy = 1.4
		lamp.omni_range = 5.0
		lamp.shadow_enabled = false
		world._props_root.add_child(lamp)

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
