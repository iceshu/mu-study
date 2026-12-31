extends RefCounted

const ZONES := [
	{"name": "毒蝶沙道", "x": 25, "y": 32},
	{"name": "刺客遗庭", "x": 39, "y": 21},
	{"name": "断柱狼巢", "x": 62, "y": 32},
]

# Local navigation and preview anchors; keep the codex's original first spawns.
const PACKS := {
	53: [[25, 32], [21, 17], [21, 47]],
	63: [[39, 32], [39, 21], [39, 43]],
	55: [[62, 32], [55, 13], [55, 51]],
}

static func monsters() -> Array:
	var rows := []
	for region in [preload("res://scripts/game/elbeland_region.gd"), preload("res://scripts/game/darkforest_region.gd")]:
		for spec in region.read_data().monsters:
			if PACKS.has(int(spec.tplId)):
				rows.append(spec)
	return rows

static func build_ground(world: Node3D) -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(world._map_w, world._map_h)
	world.ground.mesh = plane
	world.ground.position = Vector3(plane.size.x / 2, 0, plane.size.y / 2)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://assets/shaders/tarkan_ground.gdshader")
	mat.set_shader_parameter("sand", preload("res://assets/textures/dirt.png"))
	mat.set_shader_parameter("paving", preload("res://assets/textures/stone_tiles.png"))
	world.ground.material_override = mat

static func place_props(world: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 156
	for rect in world._region_data.walls:
		for z in range(int(rect[1]), int(rect[3]) + 1, 3):
			for x in range(int(rect[0]), int(rect[2]) + 1, 3):
				var rock := "rock_largeA.glb" if rng.randf() < 0.5 else "rock_largeB.glb"
				world._instance_env(rock, x + 1, z + 1, rng.randf_range(0, 360), rng.randf_range(2.3, 3.3))
				if x >= 17 and x <= 56 and z >= 14 and z <= 50:
					world._instance_env("mu_gen/mu_pillar.glb", x + 1, z + 1, 0, rng.randf_range(1.4, 2.3))
				elif rng.randf() < 0.12:
					world._instance_env("mu_gen/mu_deadtree.glb", x + 1, z + 1, rng.randf_range(0, 360), 1.4)
	for z in [27, 37]:
		world._instance_env("mu_gen/mu_campfire.glb", 16, z, 0, 1.2)

static func spawn_preview(world: Node3D) -> void:
	world._add_entity(9401, "沙海传送使者", 12, 35, 2, 1)
	var id := 9500
	for spec in monsters():
		for tile in PACKS[int(spec.tplId)]:
			world._add_entity(id, spec.name, tile[0], tile[1], 1, 1)
			world._entities[id].set_server_hp(int(spec.hp), int(spec.hp))
			id += 1
