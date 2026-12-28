## Visual-only markers on every blocked tile that borders walkable ground, so no
## collision cell is invisible. Reads world.is_blocked (same source as movement and
## pathfinding); never changes collision. Tiles already covered by an authored prop's
## mesh footprint are skipped. One MultiMesh per 16m chunk, no shadows, no Props child.
extends RefCounted

const CHUNK := 16

static func build(world: Node3D) -> void:
	var covered: Array[Rect2] = []
	for prop in world._props_root.get_children():
		_collect_bounds(prop, covered)
	var buckets: Dictionary = {}
	for y in range(world._map_h):
		for x in range(world._map_w):
			if not world.is_blocked(x, y) or not _borders_walkable(world, x, y):
				continue
			var centre := Vector2(x, y)
			var hidden := false
			for rect in covered:
				if rect.has_point(centre):
					hidden = true
					break
			if hidden:
				continue
			# Deterministic per-tile variation keeps the rim irregular but stable.
			var h := absi(x * 73856093 ^ y * 19349663)
			var yaw := float(h % 360) * PI / 180.0
			var width := 1.0 + float(h % 7) * 0.04
			var height := 0.8 + float((h / 7) % 5) * 0.12
			var basis := Basis(Vector3.UP, yaw).scaled(Vector3(width, height, width * 0.9))
			var key := Vector2i(x / CHUNK, y / CHUNK)
			if not buckets.has(key):
				buckets[key] = []
			buckets[key].append(Transform3D(basis, Vector3(x, world.height_at(x, y) - 0.05, y)))
	if buckets.is_empty():
		return
	var root := Node3D.new()
	root.name = "WallMarkers"
	world.add_child(root)
	var mesh := _mesh(str(GameApp.map_id))
	for key in buckets:
		var transforms: Array = buckets[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = transforms.size()
		for i in range(transforms.size()):
			mm.set_instance_transform(i, transforms[i])
		var batch := MultiMeshInstance3D.new()
		batch.name = "walls_%d_%d" % [key.x, key.y]
		batch.multimesh = mm
		batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(batch)

static func _borders_walkable(world: Node3D, x: int, y: int) -> bool:
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var nx := x + dx
			var ny := y + dy
			if nx >= 0 and ny >= 0 and nx < world._map_w and ny < world._map_h and not world.is_blocked(nx, ny):
				return true
	return false

static func _collect_bounds(node: Node, out: Array[Rect2]) -> void:
	if node is MeshInstance3D and node.mesh:
		var box: AABB = node.global_transform * node.get_aabb()
		out.append(Rect2(Vector2(box.position.x, box.position.z), Vector2(box.size.x, box.size.z)))
	for child in node.get_children():
		_collect_bounds(child, out)

## Low-poly boulder, base on the ground, ~0.6 tile radius so neighbours touch.
static func _mesh(map_id: String) -> Mesh:
	var colour := Color(0.42, 0.45, 0.38)
	if map_id in ["dungeon", "bloodcastle", "devilsquare"]:
		colour = Color(0.30, 0.28, 0.30)
	elif map_id in ["devias", "raklion"]:
		colour = Color(0.62, 0.78, 0.90)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = colour
	mat.roughness = 0.85
	var rock := SphereMesh.new()
	rock.radius = 0.6
	rock.height = 1.0
	rock.radial_segments = 7
	rock.rings = 4
	var st := SurfaceTool.new()
	st.append_from(rock, 0, Transform3D(Basis.IDENTITY, Vector3(0, 0.4, 0)))
	st.set_material(mat)
	return st.commit()
