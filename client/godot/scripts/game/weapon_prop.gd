## Four lightweight generic weapon silhouettes; bone-local, not world-following.
extends BoneAttachment3D
var tpl_id := 0
var shape_root: Node3D

static func family(tpl: int) -> String:
	if tpl in [1,6,7]: return "axe"
	if tpl == 9: return "staff"
	if tpl in [10,11,12]: return "bow"
	return "sword"

func set_item(tpl: int) -> void:
	if tpl_id == tpl and shape_root: return
	tpl_id = tpl
	if shape_root:
		remove_child(shape_root)
		shape_root.queue_free()
	shape_root = Node3D.new()
	# Offset the geometry, NOT the BoneAttachment: the latter is overwritten by
	# Skeleton3D. Warrior model scale is 2.4; raw metre-sized props inherit it.
	# +Y on RightHand points down. Turn the blade up and slightly outboard,
	# keeping one rigid palm-local grip through idle and SwordSlash.
	shape_root.position = Vector3(0.008, 0.065, 0.012)
	shape_root.rotation_degrees = Vector3(210, 0, 0)
	shape_root.scale = Vector3.ONE * 0.42
	if bone_name == "handslot.r":
		# KayKit exposes a grip socket, not a wrist; props are already metre scale.
		shape_root.position = Vector3.ZERO
		shape_root.rotation_degrees = Vector3(0, 90, 0)
		shape_root.scale = Vector3.ONE
	add_child(shape_root)
	visible = tpl > 0
	if not visible: return
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color(0.95,0.66,0.16)
	gold.metallic = 0.7
	gold.roughness = 0.3
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.65,0.85,1)
	steel.metallic = 0.7
	steel.roughness = 0.22
	var kind := family(tpl)
	part(Vector3(0.035,0.28,0.035),Vector3(0,0.04,0),gold)
	match kind:
		"sword":
			part(Vector3(0.085,0.65,0.025),Vector3(0,0.48,0),steel)
			part(Vector3(0.27,0.04,0.05),Vector3(0,0.16,0),gold)
		"axe":
			part(Vector3(0.04,0.6,0.04),Vector3(0,0.33,0),gold)
			part(Vector3(0.32,0.2,0.045),Vector3(0.1,0.57,0),steel)
		"staff":
			part(Vector3(0.045,1.1,0.045),Vector3(0,0.37,0),gold)
			var orb := MeshInstance3D.new()
			var sphere := SphereMesh.new()
			sphere.radius = 0.12
			sphere.height = 0.24
			orb.mesh = sphere
			orb.position.y = 0.98
			orb.material_override = steel
			shape_root.add_child(orb)
		"bow":
			for side in [-1,1]:
				var limb := part(Vector3(0.04,0.48,0.045),Vector3(0.06,side*0.22,0),gold)
				limb.rotation.z = side*-0.35
			part(Vector3(0.012,0.9,0.012),Vector3(0.15,0,0),steel)

func part(dimensions: Vector3, pos: Vector3, material: Material) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = dimensions
	mesh.mesh = box
	mesh.position = pos
	mesh.material_override = material
	shape_root.add_child(mesh)
	return mesh
