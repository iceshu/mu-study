extends RefCounted
## Spawn-relative, map-specific scenery. No collision, terrain or portal edits.
## Scales reuse map_world's measured GLB convention (target height / GLB height):
## house_a 4.16/.8801=4.727; house_b 3.875/.9758=3.971;
## landmark 12/.980=12.245; pine 6/.978=6.135; round/blossom 6/.979=6.129;
## tree 5/.979=5.108; deadtree 5/.976=5.123; stones 2/.977=2.047,
## 1.6/.983=1.627; flowers 1.2/.977=1.228; bench 1/.8924=1.121.
## Pillar .85, chest 1 and lantern 1 retain the established Lorencia scales.
## Rows: model basename, dx, dz, yaw degrees, uniform scale.
const SETS := {
	"noria": [
		["mu_house_a", -7, 1, 70, 4.727], ["mu_house_b", 7, 4, -60, 3.971],
		["mu_landmark_tree", -10, 10, 0, 12.245],
		["mu_tree_pine", -12, 0, 20, 6.135], ["mu_tree_pine", 12, 10, 60, 6.135],
		["mu_tree_round", -8, 17, 0, 6.129], ["mu_tree_round", 11, -5, 30, 6.129],
		["mu_tree", -13, -5, 0, 5.108], ["mu_tree", 14, 17, 75, 5.108],
		["mu_tree_blossom", 6, 15, 40, 6.129],
		["mu_flowerbed", -5, 7, 0, 1.228], ["mu_flowerbed", 5, 10, 45, 1.228],
		["mu_flowerbed", -6, -3, 15, 1.228],
		["mu_prop_bench", -4, 4, 90, 1.121], ["mu_prop_bench", 4, 7, -90, 1.121],
	],
	"dungeon": [
		# First room: x=4..16, z=5..14. Keep its central cross and exit x=10 open.
		["mu_pillar", -2, -2.5, 0, .85], ["mu_pillar", 6, -1, 0, .85],
		["mu_pillar", -2, 5, 0, .85], ["mu_pillar", 6, 5, 0, .85],
		["mu_stone_a", -3, 3, 15, 2.047], ["mu_stone_b", 7, 3, 0, 1.627],
		["mu_deadtree", 7, 0, 30, 5.123],
		["mu_chest", -3, 5, 90, 1], ["mu_chest", 7, 5, -90, 1],
		# Along second room's edges, not in the narrow connecting corridor.
		["mu_pillar", 18, -2, 0, .85], ["mu_pillar", 26, 5, 0, .85],
		["mu_stone_b", 18, 5, 20, 1.627], ["mu_chest", 26, -2, 0, 1],
	],
	"bloodcastle": [
		# Narrow castle approach: side ornament leaves x=12..18 clear for combat.
		["mu_pillar", -5, 3, 0, .85], ["mu_pillar", 5, 3, 0, .85],
		["mu_pillar", -5, 11, 0, .85], ["mu_pillar", 5, 11, 0, .85],
		["mu_pillar", -5, 19, 0, .85], ["mu_pillar", 5, 19, 0, .85],
		["mu_stone_a", -5, 6, 15, 2.047], ["mu_stone_b", 5, 14, 20, 1.627],
		["mu_deadtree", -5, 16, 0, 5.123],
		["mu_chest", 5, 6, -90, 1], ["mu_chest", -5, 21, 90, 1],
	],
	"devilsquare": [
		# Arena rim only: world centre (20,20) has no scenery within 10m.
		["mu_pillar", -12, 4, 0, .85], ["mu_pillar", 12, 4, 0, .85],
		["mu_pillar", -12, 22, 0, .85], ["mu_pillar", 12, 22, 0, .85],
		["mu_stone_a", -15, 10, 20, 2.047], ["mu_stone_b", 15, 18, 40, 1.627],
		["mu_stone_b", -10, 28, 0, 1.627], ["mu_stone_a", 10, 28, 30, 2.047],
		["mu_deadtree", -15, 19, 30, 5.123], ["mu_deadtree", 15, 9, -30, 5.123],
	],
}

const LANTERNS := {
	"noria": [Vector2(-4, 0), Vector2(4, 3), Vector2(-4, 11), Vector2(4, 13)],
	"dungeon": [Vector2(-3, -2), Vector2(7, -2), Vector2(-3, 1), Vector2(7, 1),
		Vector2(-3, 6), Vector2(7, 6), Vector2(18, -2), Vector2(26, -2),
		Vector2(18, 6), Vector2(26, 6), Vector2(1, 10), Vector2(3, 15)],
	"bloodcastle": [Vector2(-5, 1), Vector2(5, 1), Vector2(-5, 8), Vector2(5, 8),
		Vector2(-5, 14), Vector2(5, 17), Vector2(-5, 20), Vector2(5, 21)],
	"devilsquare": [Vector2(-10, 2), Vector2(10, 2), Vector2(-15, 7), Vector2(15, 7),
		Vector2(-15, 23), Vector2(15, 23), Vector2(-8, 28), Vector2(8, 28)],
}

static func handles(map_id: String) -> bool:
	return SETS.has(map_id)

static func place(world: Node3D, map_id: String, spawn: Vector2) -> void:
	for row in SETS[map_id]:
		world._instance_env("mu_gen/%s.glb" % row[0], spawn.x + row[1], spawn.y + row[2], row[3], row[4])

static func light_map(world: Node3D, map_id: String, spawn: Vector2) -> void:
	for offset in LANTERNS[map_id]:
		var coord: Vector2 = spawn + offset
		world._instance_env("mu_gen/mu_lantern.glb", coord.x, coord.y, 0, 1)
		var light := OmniLight3D.new()
		light.position = Vector3(coord.x, world.height_at(coord.x, coord.y) + 2.2, coord.y)
		light.light_color = Color(1.0, .68, .3)
		light.light_energy = 3.8
		light.omni_range = 8.0
		if map_id == "bloodcastle":
			light.light_color = Color("ff4833")
			light.light_energy = 3.0
			light.omni_range = 5.5
		elif map_id == "devilsquare":
			light.light_color = Color("ac78ff")
			light.omni_range = 6.0
		light.shadow_enabled = false
		world._props_root.add_child(light)
