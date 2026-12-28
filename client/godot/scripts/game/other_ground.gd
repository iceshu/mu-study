extends RefCounted

# Visual-only snapshot of server/configs/maps/{noria,dungeon,bloodcastle,devilsquare}.tmj
# ground layers (row-major [tile ID, run length]). These are the layouts produced
# by server/tools/mapgen/maps.go, not inferred roads from collision rectangles.
const LAYOUTS := preload("res://assets/other_ground_layouts.json")
const SHADER := preload("res://assets/shaders/other_ground.gdshader")

static func build(world: Node3D) -> void:
	var mid: String = GameApp.map_id
	var data: Dictionary = LAYOUTS.data[mid]
	var width := int(data.width)
	var depth := int(data.height)
	var image := Image.create(width, depth, false, Image.FORMAT_R8)
	var index := 0
	for run in data.runs:
		for i in range(int(run[1])):
			image.set_pixel(index % width, index / width, Color(float(run[0]) / 255.0, 0, 0))
			index += 1
	assert(index == width * depth)
	var plane := PlaneMesh.new()
	plane.size = Vector2(width, depth)
	plane.subdivide_width = 50
	plane.subdivide_depth = 50
	world.ground.mesh = plane
	world.ground.position = Vector3(width * 0.5, 0, depth * 0.5)
	world.ground.extra_cull_margin = 4.0
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	if mid == "bloodcastle":
		mat.set_shader_parameter("arena_tint", Vector3(0.155, 0.425, 0.36))
	elif mid == "devilsquare":
		mat.set_shader_parameter("arena_tint", Vector3(0.33, 0.415, 0.221))
	mat.set_shader_parameter("layout", ImageTexture.create_from_image(image))
	mat.set_shader_parameter("map_size", Vector2(width, depth))
	var spawn: Dictionary = world._region_data.spawn
	# Keep CPU height_at and the vertex shader pinned to the same map spawn.
	world._town_center = Vector2(float(spawn.x), float(spawn.y))
	mat.set_shader_parameter("town_center", world._town_center)
	mat.set_shader_parameter("forest", mid == "noria")
	for pair in [["tex_grass", "grass"], ["tex_dirt", "dirt"], ["tex_stone", "cobble"], ["tex_tiles", "stone_tiles"]]:
		mat.set_shader_parameter(pair[0], load("res://assets/textures/%s.png" % pair[1]))
	world.ground.material_override = mat
	world._road_mask.clear()
