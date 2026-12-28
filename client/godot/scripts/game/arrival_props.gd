## Fixed visual-only arrival framing, not relative to the player's login tile.
## Keep the x=40 approach, z=12 crossing and Raklion gate (44,12) open.
extends RefCounted

# mu_gen suffix, x, z, yaw, uniform scale
const ARRIVALS := {
	"raklion": [
		["icepine", 34, 6, 35, 5.6], ["icepine", 31, 8, 90, 3.7],
		["stone_a", 35, 8, 50, 1.7], ["icepine", 47, 4, 160, 6.2],
		["icepine", 50, 6, 20, 4.3], ["stone_b", 46, 6, 30, 1.6],
		["pillar", 36, 5, 0, 1.7], ["pillar", 44, 5, 0, 1.7],
		["pillar", 36, 16, 0, 1.1], ["pillar", 44, 16, 0, 1.1],
		["stone_b", 35, 16, 80, 1.2], ["icepine", 49, 17, 25, 4.8],
		["stone_a", 47, 16, 140, 1.8], ["icepine", 32, 16, 5, 3.8],
	],
	"elbeland": [
		["tree", 34, 6, 110, 6.2], ["tree_round", 30, 8, 45, 4.3],
		["flowerbed", 35, 8, 55, 1.3], ["stone_b", 32, 9, 0, 1.1],
		["landmark_tree", 47, 5, 85, 7.4], ["flowerbed", 45, 7, 20, 1.4],
		["stone_a", 49, 7, 50, 1.6], ["tree_round", 53, 8, 0, 5.1],
		["prop_lamp", 37, 8, 45, 2.5], ["prop_lamp", 43, 8, 135, 2.5],
		["tree", 48, 17, 40, 5.6], ["flowerbed", 46, 16, 35, 1.3],
		["prop_bench", 44, 16, -135, 1.5], ["stone_b", 36, 16, 70, 1.2],
		["tree_round", 32, 16, 90, 4.0], ["flowerbed", 34, 15, 80, 1.0],
	],
	"darkforest": [
		["tree_pine", 32, 7, 45, 6.8], ["deadtree", 36, 7, 30, 5.2],
		["stone_a", 35, 8, 25, 1.9], ["stone_b", 34, 9, 0, 0.9],
		["tree_pine", 45, 4, 45, 6.4], ["tree_pine", 49, 3, 0, 7.7],
		["deadtree", 47, 8, 90, 6.1], ["stone_b", 45, 8, 50, 1.6],
		["tree_pine", 52, 8, 180, 5.7], ["tree_pine", 49, 17, 60, 6.6],
		["deadtree", 45, 16, 50, 4.7], ["stone_a", 46, 15, 120, 1.4],
		["stone_b", 36, 16, 60, 1.4], ["deadtree", 32, 15, 15, 4.0],
	],
	"kanturu": [
		["pillar", 36, 6, 45, 2.3], ["pillar", 44, 6, -45, 2.3],
		["pillar", 33, 9, 45, 1.6], ["pillar", 47, 9, -45, 1.6],
		["stone_a", 34, 6, 90, 2.3], ["stone_b", 35, 8, 30, 1.3],
		["stone_b", 46, 6, 80, 2.1], ["stone_a", 49, 8, 105, 2.8],
		["pillar", 34, 16, 45, 1.2], ["pillar", 46, 16, -45, 1.2],
		["stone_b", 35, 17, 90, 1.1], ["stone_a", 48, 16, 30, 1.6],
	],
	"kalima": [
		["deadtree", 33, 6, 45, 5.6], ["stone_b", 34, 8, 15, 1.6],
		["pillar", 36, 6, 0, 1.8], ["pillar", 44, 6, 0, 1.8],
		["campfire", 36, 8, 40, 1.5], ["campfire", 44, 8, 70, 1.5],
		["stone_a", 46, 6, 80, 2.3], ["deadtree", 48, 7, 120, 6.3],
		["pillar", 47, 16, 0, 1.5], ["stone_b", 45, 16, 65, 1.4],
		["stone_a", 35, 16, 40, 1.7], ["deadtree", 32, 17, 90, 4.1],
	],
	"crywolf": [
		["pillar", 36, 7, 0, 1.9], ["pillar", 44, 7, 0, 1.9],
		["pillar", 32, 7, 0, 1.3], ["pillar", 48, 7, 0, 1.3],
		["stone_a", 34, 7, 60, 2.4], ["stone_b", 46, 7, 40, 2.1],
		["stone_b", 35, 8, 10, 0.9], ["deadtree", 50, 6, 70, 5.2],
		["lantern", 36, 8, 0, 1], ["lantern", 44, 8, 0, 1],
		["pillar", 36, 16, 0, 1.1], ["pillar", 44, 16, 0, 1.1],
		["campfire", 45.5, 15.5, 60, 1.4], ["cart_wood", 48, 16, 40, 2.4],
		["prop_crate", 47, 17, 0, 1.2], ["prop_barrel", 35, 16, 40, 1.1],
		["stone_b", 33, 16, 120, 1.6],
	],
}

static func place(world: Node3D, region: String) -> void:
	for row in ARRIVALS[region]:
		world._instance_env("mu_gen/mu_%s.glb" % row[0], row[1], row[2], row[3], row[4])
	var lights: Array[Vector3] = []
	var color := Color("ff923c")
	match region:
		"crywolf":
			lights = [Vector3(36, 1.8, 8), Vector3(44, 1.8, 8), Vector3(45.5, 1.1, 15.5)]
		"kanturu":
			lights = [Vector3(36, 1.6, 7), Vector3(44, 1.6, 7)]
			color = Color("44ffed")
		"kalima":
			lights = [Vector3(36, 1.1, 8), Vector3(44, 1.1, 8)]
			color = Color("ff6621")
	for pos in lights:
		var light := OmniLight3D.new()
		light.position = pos
		light.light_color = color
		light.light_energy = 4.0
		light.omni_range = 5.0
		world._props_root.add_child(light)
