extends Node3D

const Animal := preload("res://scripts/game/animal_view.gd")
const COLORS := [Color("ff7459"), Color("56daff"), Color("c683ff"), Color("ffca4d")]
const PETS := ["fox_1084", "husky_1077", "shiba_inu_1079", "alpaca_1080"]
const SPRITES := ["birb_595", "ghost_581", "armabee_594", "dragon_599"]
var tier: int
var stage: int
var phase := 0.0
var is_pet: bool
var creature: Animal

func _init(id: int, evolution := 0, ground := false) -> void:
	tier = id
	stage = clampi(evolution, 0, 3)
	is_pet = ground
	creature = Animal.new((PETS if ground else SPRITES)[tier - 1])
	creature.scale = Vector3.ONE * (.75 + .14 * stage if ground else .55 + .075 * stage)
	add_child(creature)

func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if not camera: return
	var view = get_parent()
	phase += delta
	var right := camera.global_basis.x.slide(Vector3.UP).normalized()
	position = -right * 1.3 if is_pet else right * 1.12 + Vector3.UP * (1.78 + .12 * sin(phase * 3))
	if is_pet and view._height_fn.is_valid():
		position.y = view._sample_height(global_position.x, global_position.z) - view.global_position.y
	if view._model:
		rotation.y = view._model.rotation.y
	creature.walk(view._moving)
