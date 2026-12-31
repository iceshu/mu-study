extends RefCounted

const ZONES := [
	{"name": "沉柱浅滩·暗影骑士", "x": 32, "y": 27},
	{"name": "十字古道·暗影武士", "x": 32, "y": 38},
	{"name": "巨人海沟", "x": 32, "y": 54},
]

static func build_ground(world: Node3D) -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(world._map_w, world._map_h)
	world.ground.mesh = plane
	world.ground.position = Vector3(plane.size.x / 2, 0, plane.size.y / 2)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://assets/shaders/atlans_ground.gdshader")
	mat.set_shader_parameter("sand", preload("res://assets/textures/dirt.png"))
	mat.set_shader_parameter("paving", preload("res://assets/textures/stone_tiles.png"))
	world.ground.material_override = mat

static func place_props(world: Node3D) -> void:
	# Follow the actual collision rectangles, keeping tall ruins off walkable tiles.
	var rng := RandomNumberGenerator.new()
	rng.seed = 155
	for rect in world._region_data.walls:
		for z in range(int(rect[1]), int(rect[3]) + 1, 3):
			for x in range(int(rect[0]), int(rect[2]) + 1, 3):
				var ruin := x > 12 and x < 52 and z > 8 and z < 60
				var rock := "rock_largeA.glb" if rng.randf() < 0.5 else "rock_largeB.glb"
				world._instance_env(rock, x + 0.6, z + 0.6, rng.randf_range(0, 360), rng.randf_range(2.3, 3.2))
				if ruin and (x + z) % 2 == 1:
					world._instance_env("mu_gen/mu_pillar.glb", x + 1, z + 1, 45, rng.randf_range(1.1, 1.8))
				elif rng.randf() < 0.3:
					world._instance_env("mu_gen/mu_flowerbed.glb", x, z, 90, 1.2)
	for tile in [Vector2(24, 13), Vector2(40, 13), Vector2(27, 50), Vector2(37, 50)]:
		var light := OmniLight3D.new()
		light.position = Vector3(tile.x, 2, tile.y)
		light.light_color = Color("48ffe4")
		light.light_energy = 3.0
		light.omni_range = 7.0
		world._props_root.add_child(light)

# Local anchors mirror spawns.yaml; catalog first-spawns still point at Calmness.
const PACKS := {
	45: [[32, 27], [16, 18], [48, 18]],
	46: [[32, 38], [10, 33], [54, 33]],
	48: [[16, 48], [48, 48]],
	49: [[32, 54]],
}

static func spawn_preview(world: Node3D) -> void:
	world._add_entity(9301, "深海传送使者", 35, 10, 2, 1)
	var id := 9400
	for spec in world.Calmness.read_data().monsters:
		for tile in PACKS.get(int(spec.tplId), []):
			world._add_entity(id, spec.name, tile[0], tile[1], 1, 1)
			world._entities[id].set_server_hp(int(spec.hp), int(spec.hp))
			id += 1
