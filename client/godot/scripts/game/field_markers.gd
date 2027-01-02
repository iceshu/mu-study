extends Node3D
## Cosmetic landmarks only. Movement and award checks use server tiles.

var entrance := Node3D.new()
var cache_pin := Node3D.new()
var built := false

func _ready() -> void:
	name = "FieldMarkers"
	add_child(entrance)
	add_child(cache_pin)
	entrance.hide()
	cache_pin.hide()
	GameApp.field_changed.connect(_field)
	GameApp.treasure_changed.connect(_chart)

func _stone(parent: Node3D, p: Vector3, dims: Vector3, angle: float, mat: Material) -> void:
	var block := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = dims
	block.mesh = mesh
	block.material_override = mat
	block.position = p
	block.rotation.z = angle
	parent.add_child(block)

func _finish(tint: Color, glow: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.emission_enabled = glow > 0
	mat.emission = tint * glow
	return mat

func _build() -> void:
	if built: return
	built = true
	var rock := _finish(Color("464152"), 0)
	var seam := _finish(Color("61fbdc"), 1.4)
	var gold := _finish(Color("ffad32"), 1.7)
	for side in [-1, 1]:
		for level in 3:
			_stone(entrance, Vector3(side * 1.05, level * 0.48 + 0.18, 0), Vector3(0.62 - level * 0.06, 0.46, 0.75), 0, rock)
		_stone(entrance, Vector3(side * 0.75, 0.68, 0), Vector3(0.06, 1.36, 0.56), 0, seam)
		_stone(cache_pin, Vector3(0, 0.12, 0), Vector3(1.16, 0.07, 0.13), 0, gold)
		cache_pin.get_child(-1).rotation.y = side * PI / 4
	for i in 11:
		var angle := (i + 0.5) * PI / 11
		var dir := Vector3(cos(angle), sin(angle), 0)
		_stone(entrance, Vector3.UP * 1.36 + dir * 1.04, Vector3(0.56, 0.29, 0.8), angle, seam if i == 5 else rock)
		_stone(entrance, Vector3.UP * 1.36 + dir * 0.75, Vector3(0.06, 0.22, 0.56), angle, seam)

func _place(marker: Node3D, data: Dictionary) -> void:
	_build()
	marker.position = Vector3(data.x, get_parent().height_at(data.x, data.y), data.y)
	marker.show()

func _field(data: Dictionary) -> void:
	entrance.hide()
	if data.has("site") and not data.done:
		_place(entrance, data)

func _chart(data: Dictionary) -> void:
	cache_pin.hide()
	if data.stage > 0 and data.mapId == GameApp.map_id:
		_place(cache_pin, data)
