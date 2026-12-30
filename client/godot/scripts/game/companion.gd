extends Node3D

const WINGS := preload("res://assets/models/characters/mu_gen/mu_wings.glb")
const COLORS := [Color("ff7459"), Color("56daff"), Color("c683ff"), Color("ffca4d")]
var tier: int
var wings: Node3D
var phase := 0.0
var is_pet := false

var stage: int

func _init(id: int, evolution := 0) -> void:
	tier = id
	stage = clampi(evolution, 0, 3)
	var tint: Color = COLORS[id-1].lerp(Color("ffe292"), stage * 0.15)
	var light := StandardMaterial3D.new()
	light.emission_enabled = true
	light.emission = tint
	light.emission_energy_multiplier = 1.35 + stage * 0.4
	light.albedo_color = tint.darkened(0.5)
	light.cull_mode = BaseMaterial3D.CULL_DISABLED
	wings = WINGS.instantiate()
	add_child(wings)
	for mesh in wings.find_children("*", "MeshInstance3D", true, false):
		mesh.material_override = light
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var core := MeshInstance3D.new()
	var orb := SphereMesh.new()
	orb.radius = 0.135
	orb.height = 0.34
	orb.radial_segments = 12
	orb.rings = 6
	core.mesh = orb
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pearl := light.duplicate() as StandardMaterial3D
	pearl.emission = tint.lightened(0.72)
	pearl.emission_energy_multiplier = 2.0
	core.material_override = pearl
	add_child(core)
	var halo := Sprite3D.new()
	var tex := GradientTexture2D.new()
	tex.gradient = Gradient.new()
	tex.gradient.offsets = PackedFloat32Array([0,0.35,1])
	tex.gradient.colors = PackedColorArray([Color(tint,0.85), Color(tint,0.38), Color(tint,0)])
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5,0.5)
	tex.fill_to = Vector2(1,0.5)
	halo.texture = tex
	halo.pixel_size = 0.023
	halo.position.z = 0.04
	add_child(halo)

func _process(delta: float) -> void:
	phase += delta
	var camera := get_viewport().get_camera_3d()
	if camera == null: return
	global_basis = camera.global_basis.scaled(Vector3.ONE * (1.0 + stage * 0.16))
	position = camera.global_basis.x * (1.1 + 0.08*cos(phase*2)) + Vector3.UP * (2.05 + 0.15*sin(phase*3))
	if is_pet:
		position = -camera.global_basis.x * 1.05 + Vector3.UP * (1.15 + 0.12*sin(phase*3))
		global_basis = camera.global_basis.scaled(Vector3.ONE * 0.78)
	wings.scale = Vector3(0.35, 0.3 + 0.09*sin(phase*10), 0.35)
