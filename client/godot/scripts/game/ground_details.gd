## Deterministic visual-only ground dressing. No collision, ray targets or Props children.
## Opaque low-poly silhouettes avoid alpha overdraw; one MultiMesh per kind per 8m chunk.
extends RefCounted

const CHUNK := 8
## Near / mid / far camera presets: screen-corner ground distance + ~5 m.
const VIS_BY_PRESET := [32.0, 52.0, 72.0]
const VIS_LOW := 38.0
const FADE_MARGIN := 8.0
## First frame builds this many chunk rings around the player; remainder is time-sliced.
const NEAR_RINGS := 2
const BUILD_BUDGET_USEC := 2000

static func visibility_end(preset_index: int = 1, quality: String = "") -> float:
	if quality.is_empty():
		quality = GameApp.effective_quality()
	if quality == "low":
		return VIS_LOW
	return VIS_BY_PRESET[clampi(preset_index, 0, VIS_BY_PRESET.size() - 1)]

static func apply_batch_visibility(batch: MultiMeshInstance3D, preset_index: int, quality: String = "") -> void:
	if quality.is_empty():
		quality = GameApp.effective_quality()
	batch.visibility_range_end = visibility_end(preset_index, quality)
	if quality == "low":
		# Low: keep the old hard cut — fade uses the transparent path and costs fill rate.
		batch.visibility_range_end_margin = 0.0
		batch.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	else:
		batch.visibility_range_end_margin = FADE_MARGIN
		batch.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF

static func apply_visibility(world: Node3D, preset_index: int = -1, quality: String = "") -> void:
	var details := world.get_node_or_null("GroundDetails")
	if details == null:
		return
	if preset_index < 0:
		var rig = world.get("camera_rig")
		preset_index = int(rig.height_preset_index) if rig != null else 1
	if quality.is_empty():
		quality = GameApp.effective_quality()
	for batch in details.get_children():
		if batch is MultiMeshInstance3D:
			apply_batch_visibility(batch, preset_index, quality)

# Cumulative cutoffs; keep one random draw per accepted point on every map.
const SCATTER := {
	"lorencia": [[0.68, "grass"], [0.87, "flower"], [1.0, "stone"]],
	"noria": [[0.65, "grass"], [0.8, "flower"], [1.0, "stone"]],
	"devias": [[0.54, "devias_frost"], [0.95, "devias_snow"], [1.0, "crystal"]],
	"dungeon": [[0.94, "stone"], [1.0, "cave_crystal"]],
	"calmness": [[0.55, "reed"], [0.78, "grass"], [1.0, "stone"]],
	"raklion": [[0.04, "crystal"], [0.35, "devias_frost"], [1.0, "devias_snow"]],
	"elbeland": [[0.62, "grass"], [0.87, "flower"], [1.0, "stone"]],
	"darkforest": [[0.64, "grass"], [0.69, "flower"], [1.0, "stone"]],
	"crywolf": [[1.0, "stone"]],
	"kanturu": [[1.0, "stone"]],
	"kalima": [[1.0, "stone"]],
	"karutan": [[1.0, "stone"]],
	"loren": [[1.0, "stone"]],
	"bloodcastle": [[1.0, "stone"]],
	"devilsquare": [[1.0, "stone"]],
}

static func _spawn_point(world: Node3D) -> Vector2:
	var spawn: Variant = world._region_data.get("spawn", {})
	if spawn is Array: # Calmness uses [x, z].
		return Vector2(spawn[0], spawn[1])
	return Vector2(spawn.get("x", 50), spawn.get("y", 55))

static func build(world: Node3D) -> void:
	## O11: emit player-near chunk rings immediately; queue the rest (2 ms/frame).
	var root := Node3D.new()
	root.name = "GroundDetails"
	world.add_child(root)
	var region := str(GameApp.map_id)
	var meadow := region == "lorencia"
	var exclusions: Array[Rect2] = []
	for prop in world._props_root.get_children():
		var p: Vector3 = prop.global_position
		exclusions.append(Rect2(Vector2(p.x, p.z) - Vector2.ONE * 1.8, Vector2.ONE * 3.6))
		_collect_bounds(prop, exclusions)
	for entity in world._entities.values():
		if entity.kind == 2:
			var p: Vector3 = entity.global_position
			exclusions.append(Rect2(Vector2(p.x, p.z) - Vector2.ONE * 2.0, Vector2.ONE * 4.0))
	var road: Array = []
	var devias_spawn := Vector2.ZERO
	if region == "devias":
		road = world.Icewind.read_data().get("road", [])
		var spawn: Dictionary = world._region_data.get("spawn", {})
		devias_spawn = Vector2(spawn.get("x", 50), spawn.get("y", 55))
	var spacing := 1.35 if meadow else (1.55 if region == "devias" else 1.9)
	var preset_index := 1
	var rig = world.get("camera_rig")
	if rig != null:
		preset_index = int(rig.height_preset_index)
	var origin := Vector2(50, 55)
	var me = world.get("_me")
	if me != null and is_instance_valid(me):
		origin = Vector2(me.global_position.x, me.global_position.z)
	elif world.get("_region_data") != null:
		origin = _spawn_point(world)
	var ox := int(origin.x / CHUNK)
	var oy := int(origin.y / CHUNK)
	var max_cx := int(ceil(float(world._map_w) / float(CHUNK)))
	var max_cy := int(ceil(float(world._map_h) / float(CHUNK)))
	var pending: Array = []
	for cy in range(max_cy):
		for cx in range(max_cx):
			var ring := maxi(absi(cx - ox), absi(cy - oy))
			var dist2 := Vector2(float(cx) + 0.5, float(cy) + 0.5).distance_squared_to(Vector2(float(ox) + 0.5, float(oy) + 0.5))
			var item := {"cx": cx, "cy": cy, "ring": ring, "dist2": dist2}
			if ring <= NEAR_RINGS:
				_emit_chunk(world, root, item, region, meadow, spacing, exclusions, road, devias_spawn, {}, preset_index)
			else:
				pending.append(item)
	pending.sort_custom(func(a, b): return float(a.dist2) > float(b.dist2))
	if pending.is_empty():
		if world.has_meta("ground_details_job"):
			world.remove_meta("ground_details_job")
	else:
		world.set_meta("ground_details_job", {
			"root": root,
			"queue": pending,
			"meshes": {},
			"preset_index": preset_index,
			"region": region,
			"meadow": meadow,
			"spacing": spacing,
			"exclusions": exclusions,
			"road": road,
			"devias_spawn": devias_spawn,
		})

static func _chunk_seed(region: String, cx: int, cy: int) -> int:
	return int(7193 + region.hash() + cx * 734287 + cy * 19349663)

static func _emit_chunk(world: Node3D, root: Node3D, item: Dictionary, region: String, meadow: bool, spacing: float, exclusions: Array, road: Array, devias_spawn: Vector2, meshes: Dictionary, preset_index: int) -> void:
	var cx: int = int(item.cx)
	var cy: int = int(item.cy)
	var rng := RandomNumberGenerator.new()
	rng.seed = _chunk_seed(region, cx, cy)
	var size_by_kind := {"grass": 1.65, "flower": 2.15, "stone": 1.0,
		"reed": 1.85, "snow": 1.65, "crystal": 1.25, "cave_crystal": 0.82,
		"devias_frost": 2.05, "devias_snow": 1.65}
	var kinds: Array = SCATTER.get(region, [])
	var x0 := float(cx * CHUNK)
	var z0 := float(cy * CHUNK)
	var x1 := minf(float(world._map_w), x0 + float(CHUNK))
	var z1 := minf(float(world._map_h), z0 + float(CHUNK))
	var buckets: Dictionary = {}
	var ix0 := maxi(1, int(x0 / spacing))
	var iz0 := maxi(1, int(z0 / spacing))
	var ix1 := int(x1 / spacing)
	var iz1 := int(z1 / spacing)
	for iz in range(iz0, iz1):
		for ix in range(ix0, ix1):
			var p := Vector2((ix + rng.randf_range(-0.4, 0.4)) * spacing, (iz + rng.randf_range(-0.4, 0.4)) * spacing)
			if p.x < x0 or p.y < z0 or p.x >= x1 or p.y >= z1:
				continue
			var near_devias_spawn := false
			var probability := 0.82 if meadow else 0.52
			if region in ["crywolf", "kanturu", "kalima"]:
				probability = 0.16
			elif region in ["karutan", "loren", "bloodcastle", "devilsquare"]:
				probability = 0.09
			elif region == "devias":
				near_devias_spawn = p.distance_to(devias_spawn) < 18.0
				probability = 0.95 if near_devias_spawn else 0.38
				if not near_devias_spawn:
					var road_distance := INF
					for i in range(road.size() - 1):
						var a := Vector2(road[i][0], road[i][1])
						var b := Vector2(road[i + 1][0], road[i + 1][1])
						road_distance = minf(road_distance, p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)))
					if road_distance >= 3.3 and road_distance <= 7.0:
						probability = 0.8
			if rng.randf() > probability:
				continue
			if not allowed(world, p, exclusions, road):
				continue
			var roll := rng.randf()
			var kind := "stone"
			for entry in kinds:
				if roll < entry[0]:
					kind = entry[1]
					break
			var key := "%s_%d_%d" % [kind, cx, cy]
			if not buckets.has(key):
				buckets[key] = {"kind": kind, "transforms": []}
			var scale_ := rng.randf_range(0.85, 1.15) * float(size_by_kind[kind])
			var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * scale_)
			var y: float = world.height_at(p.x, p.y) - 0.015
			buckets[key].transforms.append(Transform3D(basis, Vector3(p.x, y, p.y)))
	for key in buckets:
		var bucket: Dictionary = buckets[key]
		_emit_batch(root, key, str(bucket.kind), bucket.transforms, meshes, preset_index)

static func _emit_batch(root: Node3D, key: String, kind: String, transforms: Array, meshes: Dictionary, preset_index: int) -> void:
	if transforms.is_empty():
		return
	if not meshes.has(kind):
		meshes[kind] = _mesh(kind)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = meshes[kind]
	mm.instance_count = transforms.size()
	for i in range(mm.instance_count):
		mm.set_instance_transform(i, transforms[i])
	var batch := MultiMeshInstance3D.new()
	batch.name = key
	batch.multimesh = mm
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	apply_batch_visibility(batch, preset_index)
	root.add_child(batch)

static func advance(world: Node3D, budget_usec: int = BUILD_BUDGET_USEC) -> bool:
	if world == null or not world.has_meta("ground_details_job"):
		return true
	var job: Dictionary = world.get_meta("ground_details_job")
	var queue: Array = job.get("queue", [])
	if queue.is_empty():
		world.remove_meta("ground_details_job")
		return true
	var started := Time.get_ticks_usec()
	var root: Node3D = job.root
	var meshes: Dictionary = job.meshes
	var preset_index: int = int(job.preset_index)
	while not queue.is_empty():
		var item: Dictionary = queue.pop_back()
		_emit_chunk(world, root, item, str(job.region), bool(job.meadow), float(job.spacing), job.exclusions, job.road, job.devias_spawn, meshes, preset_index)
		if Time.get_ticks_usec() - started >= budget_usec:
			break
	if queue.is_empty():
		world.remove_meta("ground_details_job")
		return true
	job["queue"] = queue
	job["meshes"] = meshes
	world.set_meta("ground_details_job", job)
	return false

static func flush(world: Node3D) -> void:
	while not advance(world, 1_000_000):
		pass

static func _collect_bounds(node: Node, out: Array[Rect2]) -> void:
	if node is MeshInstance3D and node.mesh:
		var box: AABB = node.global_transform * node.get_aabb()
		out.append(Rect2(Vector2(box.position.x, box.position.z), Vector2(box.size.x, box.size.z)).grow(0.65))
	for child in node.get_children():
		_collect_bounds(child, out)

static func allowed(world: Node3D, p: Vector2, exclusions: Array[Rect2], road: Array) -> bool:
	if world.is_blocked(roundi(p.x), roundi(p.y)):
		return false
	if p.distance_to(_spawn_point(world)) < 3.0:
		return false
	for portal in world._region_data.get("portals", []):
		if p.distance_to(Vector2(portal.x, portal.y)) < 3.0:
			return false
	for bounds in exclusions:
		if bounds.has_point(p):
			return false
	if GameApp.map_id == "lorencia":
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				if world._road_mask.has("%d,%d" % [roundi(p.x) + dx, roundi(p.y) + dz]):
					return false
	elif GameApp.map_id == "devias":
		if absf(p.x - 40.0) + absf(p.y - 40.0) > 37.0:
			return false
		for i in range(road.size() - 1):
			var a := Vector2(road[i][0], road[i][1])
			var b := Vector2(road[i + 1][0], road[i + 1][1])
			if p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)) < 3.3:
				return false
	elif GameApp.map_id == "raklion":
		# Keep the spawn/portal approach and central arena cross open.
		if absf(p.x - 40.0) < 3.0 or absf(p.y - 40.0) < 3.0:
			return false
	return true

static func _mesh(kind: String) -> Mesh:
	var mat := StandardMaterial3D.new()
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.72 if kind in ["crystal", "cave_crystal"] else 0.86
	var palette := {"grass": Color(0.28, 0.44, 0.16), "flower": Color(1.0, 0.72, 0.18),
		"stone": Color(0.42, 0.40, 0.34), "reed": Color("607451"),
		"snow": Color("c2d1db"), "crystal": Color("8daabc"), "cave_crystal": Color("706f89"),
		"devias_frost": Color("65868a"), "devias_snow": Color.WHITE}
	mat.albedo_color = palette[kind]
	if kind in ["flower", "devias_snow"]:
		mat.albedo_color = Color.WHITE
		mat.vertex_color_use_as_albedo = true
	if kind in ["grass", "reed", "flower", "devias_frost"]:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		# Three crossed fans: widened blades, low silhouettes, no alpha overdraw.
		for angle in [0.0, PI / 3.0, PI * 2.0 / 3.0]:
			for blade in range(3):
				var x := (blade - 1) * 0.16
				var h := (0.32 if blade == 1 else 0.23) if kind != "flower" else 0.22
				if kind == "flower":
					st.set_color(Color(0.23, 0.40, 0.14))
				var half_width := 0.10 if kind == "devias_frost" else 0.075
				var tip_offset := 0.11 if kind == "devias_frost" else 0.09
				for v in [Vector3(x - half_width, 0, 0), Vector3(x + tip_offset, h, 0.035), Vector3(x + half_width, 0, 0)]:
					st.add_vertex(v.rotated(Vector3.UP, angle))
		if kind == "flower":
			# Three broad blooms per clump; dusty rose petals and ochre centres.
			for centre in [Vector3(-0.16, 0.24, 0), Vector3(0.14, 0.28, 0.08), Vector3(0, 0.22, -0.15)]:
				for a in range(5):
					var dir := Vector3(cos(a * TAU / 5), 0, sin(a * TAU / 5))
					st.set_color(Color(0.83, 0.55, 0.17))
					st.add_vertex(centre)
					st.set_color(Color(0.71, 0.28, 0.32))
					st.add_vertex(centre + dir * 0.15 + Vector3(0, 0.035, 0))
					st.add_vertex(centre + dir.rotated(Vector3.UP, 0.95) * 0.15 + Vector3(0, 0.035, 0))
		st.generate_normals()
		st.set_material(mat)
		return st.commit()
	if kind in ["crystal", "cave_crystal"]:
		var crystal := CylinderMesh.new()
		crystal.top_radius = 0.0
		crystal.bottom_radius = 0.23
		crystal.height = 0.46
		crystal.radial_segments = 5
		# PrimitiveMesh is centered; shift geometry up so its base rests on ground.
		return _raised(crystal, mat, 0.23)
	var pebble := SphereMesh.new()
	pebble.radius = 0.30 if kind in ["snow", "devias_snow"] else 0.16
	pebble.height = 0.23 if kind in ["snow", "devias_snow"] else 0.18
	pebble.radial_segments = 8
	pebble.rings = 3
	if kind == "devias_snow":
		# Reuse the low snow mound geometry, with white-blue tops and clean pale-blue sides.
		var arrays := pebble.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for index in indices:
			var top_weight := clampf(vertices[index].y / (pebble.height * 0.5), 0.0, 1.0)
			st.set_color(Color(0.69, 0.78, 0.85).lerp(Color(0.96, 0.99, 1.0), top_weight))
			st.set_normal(normals[index])
			st.add_vertex(vertices[index] + Vector3(0, pebble.height * 0.35, 0))
		st.set_material(mat)
		return st.commit()
	return _raised(pebble, mat, pebble.height * 0.35)

static func _raised(mesh: Mesh, mat: Material, height: float) -> Mesh:
	var st := SurfaceTool.new()
	st.append_from(mesh, 0, Transform3D(Basis.IDENTITY, Vector3(0, height, 0)))
	st.set_material(mat)
	return st.commit()
