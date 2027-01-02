extends RefCounted

const ZONES := [
	{"name": "机蜂南庭", "x": 32, "y": 56},
	{"name": "西熔炉", "x": 14, "y": 40},
	{"name": "东熔炉", "x": 50, "y": 40},
	{"name": "北闸卫士", "x": 32, "y": 25},
	{"name": "熔核霸主", "x": 32, "y": 9},
]
const PACKS := {
	111: [[32, 56], [14, 56], [50, 56]],
	112: [[14, 40], [50, 40], [14, 25], [50, 25]],
	113: [[32, 25]],
	114: [[32, 9]],
}
const DIR := "res://assets/models/monsters/"
const MONSTERS := [
	{"tplId": 111, "name": "巡弋机蜂", "level": 160, "hp": 10000, "rank": "normal", "scale": 2.1, "model": DIR + "armabee_evolved_593.glb", "tint": "ffd698"},
	{"tplId": 112, "name": "熔炉石像", "level": 166, "hp": 10375, "rank": "normal", "scale": 2.4, "model": DIR + "goleling_576.glb", "tint": "ffc48a"},
	{"tplId": 113, "name": "北闸机甲卫士", "level": 172, "hp": 32250, "rank": "elite", "scale": 3.1, "model": DIR + "goleling_evolved_578.glb", "tint": "9deaff"},
	{"tplId": 114, "name": "熔核霸主", "level": 180, "hp": 180000, "rank": "boss", "boss": true, "scale": 4.3, "model": DIR + "dragon_evolved_584.glb", "tint": "ff9766"},
]

static func build_ground(world: Node3D) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://assets/shaders/ruins_ground.gdshader")
	mat.set_shader_parameter("paving", preload("res://assets/textures/stone_tiles.png"))
	var base: MeshInstance3D = world.ground
	var pool := PlaneMesh.new()
	pool.size = Vector2(180, 180)
	base.mesh = pool
	base.material_override = mat
	base.position = Vector3(32, -2, 40)
	# Inclusive tile bounds from tools/mapgen/kanturu_ruins.go, split at bridge mouths.
	var rectangles := [[22,2,42,16], [29,17,35,18], [7,19,57,31], [7,50,57,62], [29,63,35,66], [24,67,40,79]]
	for x in [14, 50]:
		rectangles.append_array([[x-3,32,x+3,34], [x-7,35,x+7,45], [x-3,46,x+3,49]])
	for r in rectangles:
		var slab := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(r[2]-r[0]+1, 2, r[3]-r[1]+1)
		slab.mesh = box
		slab.material_override = mat
		slab.position = Vector3((r[0]+r[2])*0.5-32, 1, (r[1]+r[3])*0.5-40)
		base.add_child(slab)

static func place_props(world: Node3D) -> void:
	for x in [14, 50]:
		for z in [20, 30, 36, 44, 51, 61]:
			for side in [-1, 1]:
				world._instance_env("kaykit/pillar_decorated.glb", x + side*5, z, 0, 1.35)
				world._instance_env("kaykit/rubble_large.glb", x + side*6, z, z*13, 0.8)
	for z in [4, 14, 20, 30, 51, 61, 68, 77]:
		for x in [26, 38]:
			world._instance_env("kaykit/pillar_decorated.glb", x, z, 0, 1.7)
	for z in [9, 25, 56, 73]:
		var light := OmniLight3D.new()
		light.name = "CoreLight"
		light.position = Vector3(32, 4, z)
		light.light_color = Color("ff7335") if z == 9 else Color("57ddff")
		light.omni_range = 10
		light.light_energy = 3.5
		world._props_root.add_child(light)

static func spawn_preview(world: Node3D) -> void:
	world._add_entity(9601, "遗迹传送使者", 35, 73, 2, 1)
	var id := 9700
	for spec in MONSTERS:
		for tile in PACKS[spec.tplId]:
			world._add_entity(id, spec.name, tile[0], tile[1], 1, 1)
			world._entities[id].set_server_hp(spec.hp, spec.hp)
			id += 1
