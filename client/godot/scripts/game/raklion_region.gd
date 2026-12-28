## 冰霜之城客户端脚手架；数值来源 regions_build_plan.md Raklion 节。
## Boss 官方数值未知，保留 null，不参与离线伤害模拟。
extends RefCounted

static var _data: Dictionary = {}

static func read_data() -> Dictionary:
	if StaticGameData.is_ready:
		return StaticGameData.table("res://assets/raklion_region.json")
	if _data.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/raklion_region.json"))
		_data = parsed if parsed is Dictionary else {}
	return _data

static func height_at(_x: float, _z: float) -> float:
	# 脚手架采用平坦冰原，避免多足怪物跨坡悬空。
	return 0.0

static func build_ground(world: Node3D) -> void:
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(80, 80)
	world.ground.mesh = mesh
	world.ground.position = Vector3(40, 0, 40)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://assets/shaders/raklion_ground.gdshader")
	mat.set_shader_parameter("frost", preload("res://assets/textures/grass.png"))
	mat.set_shader_parameter("paving", preload("res://assets/textures/cobble.png"))
	world.ground.material_override = mat

static func place_props(world: Node3D, _map: Dictionary) -> void:
	# 临时冰柱围出边界；不引入额外怪物或未批准的 NPC。
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("88acbf")
	mat.roughness = 0.58
	for p in read_data().get("icePillars", []):
		var pillar := MeshInstance3D.new()
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.15
		mesh.bottom_radius = 1.3
		mesh.height = float(p[2])
		mesh.radial_segments = 6
		pillar.mesh = mesh
		pillar.material_override = mat
		pillar.position = Vector3(p[0], mesh.height / 2.0, p[1])
		world._props_root.add_child(pillar)

static func spawn_preview(world: Node3D, _map: Dictionary) -> void:
	for monster in read_data().get("monsters", []):
		var id := int(monster.previewId)
		world._add_entity(id, monster.name, monster.x, monster.y, 1, 1)
		var ev: EntityView = world._entities[id]
		if monster.hp != null:
			ev.set_server_hp(int(monster.hp), int(monster.hp))
		else:
			# EntityView 的默认 100 不是 Boss 数值；未知时不显示血条。
			ev.hp = 0
			ev.max_hp = 0
			if ev._hp_bar:
				ev._hp_bar.visible = false
		ev.set_meta("placeholder_stats", monster)
