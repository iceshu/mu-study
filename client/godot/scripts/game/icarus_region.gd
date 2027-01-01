extends RefCounted

const ZONES := [
	{"name": "羽卫云桥", "x": 36, "y": 60},
	{"name": "星魂庭院", "x": 36, "y": 36},
	{"name": "飞龙圣殿", "x": 36, "y": 12},
]

# Local navigation and preview anchors; retain the original codex first spawns.
const PACKS := {
	57: [[36, 60], [12, 60], [60, 60]],
	65: [[36, 36], [12, 36], [60, 36]],
	58: [[36, 12], [12, 12], [60, 12]],
}

static func monsters() -> Array:
	var rows := []
	for region in [preload("res://scripts/game/elbeland_region.gd"), preload("res://scripts/game/darkforest_region.gd")]:
		for spec in region.read_data().monsters:
			if PACKS.has(int(spec.tplId)):
				rows.append(spec)
	return rows

static func _slab(parent: Node3D, mat: Material, x: float, z: float, w: float, h: float) -> void:
	var slab := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(w, 1.6, h)
	slab.mesh = box
	slab.material_override = mat
	slab.position = Vector3(x, -0.8, z)
	parent.add_child(slab)

static func build_ground(world: Node3D) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://assets/shaders/icarus_ground.gdshader")
	mat.set_shader_parameter("paving", preload("res://assets/textures/stone_tiles.png"))
	var base: MeshInstance3D = world.ground
	base.mesh = null
	base.position = Vector3.ZERO
	# Tile centres are integral; slab edges sit half a tile beyond the last walkable cell.
	for z in [12, 36, 60]:
		for x in [12, 36, 60]:
			_slab(base, mat, x, z, 17, 13)
			for side in [-1, 1]:
				_slab(base, mat, x, z + side * 7.5, 13, 2)
			if x < 60:
				_slab(base, mat, x + 12, z, 7, 5)
			if z < 60:
				_slab(base, mat, x, z + 12, 5, 7)
	_slab(base, mat, 36, 71, 5, 5)
	_slab(base, mat, 36, 80, 15, 13)

static func place_props(world: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 165
	var puff := SphereMesh.new()
	puff.radial_segments = 12
	puff.rings = 6
	var white := StandardMaterial3D.new()
	white.albedo_color = Color("e3f4ff")
	puff.material = white
	var clouds := MultiMeshInstance3D.new()
	clouds.name = "CloudSea"
	clouds.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = puff
	batch.instance_count = 58 * 5
	for i in range(58):
		var center := Vector3(rng.randf_range(-15, 88), rng.randf_range(-14, -6), rng.randf_range(-15, 104))
		for j in range(5):
			var size := Vector3(10, rng.randf_range(3, 7), 7)
			var pos := center + Vector3(j * 2.8, 0, rng.randf_range(-2, 2))
			batch.set_instance_transform(i * 5 + j, Transform3D(Basis.from_scale(size), pos))
	clouds.multimesh = batch
	world._props_root.add_child(clouds)
	for row in PACKS.values():
		for tile in row:
			for dx in [-5, 5]:
				for dz in [-6, 6]:
					world._instance_env("kaykit/pillar_decorated.glb", tile[0] + dx, tile[1] + dz, 0, 1.6)
	for x in [30, 42]:
		world._instance_env("kaykit/pillar_decorated.glb", x, 75, 0, 1.6)

static func spawn_preview(world: Node3D) -> void:
	world._add_entity(9501, "云端传送使者", 39, 80, 2, 1)
	var id := 9600
	for spec in monsters():
		for tile in PACKS[int(spec.tplId)]:
			world._add_entity(id, spec.name, tile[0], tile[1], 1, 1)
			world._entities[id].set_server_hp(int(spec.hp), int(spec.hp))
			id += 1
