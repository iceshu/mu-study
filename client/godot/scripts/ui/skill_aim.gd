extends Node
## Own one pointer, including releases outside the initiating button.
const DRAG_PX := 18.0
const AIM_RADIUS := 90.0
var hud: Control
var index := -1
var pointer := -2
var origin := Vector2.ZERO
var offset := Vector2.ZERO
var dragged := false
var indicator: MeshInstance3D
var aim: Dictionary = {}

func bind_button(button: Button, slot_index: int) -> void:
	button.gui_input.connect(_button_input.bind(slot_index, button))

func _button_input(event: InputEvent, slot_index: int, button: Button) -> void:
	if index >= 0:
		return
	if event is InputEventScreenTouch and event.pressed:
		begin(slot_index, event.index, button.get_global_rect().get_center())
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		begin(slot_index, -1, button.get_global_rect().get_center())
	else:
		return
	button.accept_event()

func begin(slot_index: int, id: int, center: Vector2) -> void:
	index = slot_index
	pointer = id
	origin = center
	offset = Vector2.ZERO
	dragged = false

func _input(event: InputEvent) -> void:
	if index < 0:
		return
	if event is InputEventScreenDrag and event.index == pointer:
		update_drag(event.position)
	elif event is InputEventScreenTouch and event.index == pointer and not event.pressed:
		finish()
	elif pointer == -1 and event is InputEventMouseMotion:
		update_drag(event.position)
	elif pointer == -1 and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		finish()
	else:
		return
	get_viewport().set_input_as_handled()

func update_drag(screen_position: Vector2) -> void:
	offset = screen_position - origin
	dragged = dragged or offset.length() >= DRAG_PX
	if not dragged:
		return
	var ctrl = hud._player_controller()
	if ctrl == null:
		return
	var axes: Dictionary = ctrl.camera_rig.move_axes()
	var direction: Vector3 = axes.right * offset.x - axes.forward * offset.y
	direction.y = 0
	direction = direction.normalized()
	var skill_id := ServerRules.slot_skill_id(GameApp.my_class, index + 1)
	var radius := float(ServerRules.skill_range(skill_id)) * GameConfig.TILE
	aim = {"direction": direction, "distance": radius * minf(offset.length() / AIM_RADIUS, 1.0)}
	if not is_instance_valid(indicator):
		indicator = MeshInstance3D.new()
		ctrl.map_world.add_child(indicator)
	var mesh := ImmediateMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.no_depth_test = true
	var cancelling := offset.length() < DRAG_PX
	mat.albedo_color = Color(1, 0.3, 0.25, 0.8) if cancelling else Color(0.2, 0.9, 1, 0.8)
	mesh.surface_begin(Mesh.PRIMITIVE_LINES, mat)
	# Only magic AoE has ground-like targeting in the existing table; buffs/heal are circles.
	var kind := ServerRules.skill_kind(skill_id)
	var circle := kind in ["buff", "heal"] or (kind == "magic" and bool(ServerRules.skill(skill_id).get("aoe", false)))
	# Circle is CAST RANGE, not an invented AoE radius (table has none).
	var center := Vector3.ZERO
	var yaw := atan2(direction.x, direction.z)
	for i in range(48):
		var a := TAU * i / 48.0 if circle else yaw - PI / 6.0 + PI / 3.0 * i / 48.0
		var b := TAU * (i + 1) / 48.0 if circle else yaw - PI / 6.0 + PI / 3.0 * (i + 1) / 48.0
		mesh.surface_add_vertex(center + Vector3(sin(a), 0, cos(a)) * radius)
		mesh.surface_add_vertex(center + Vector3(sin(b), 0, cos(b)) * radius)
	if not circle:
		for a in [yaw - PI / 6.0, yaw + PI / 6.0]:
			mesh.surface_add_vertex(Vector3.ZERO)
			mesh.surface_add_vertex(Vector3(sin(a), 0, cos(a)) * radius)
	if circle and kind == "magic":
		mesh.surface_add_vertex(Vector3.ZERO)
		mesh.surface_add_vertex(direction * float(aim.distance))
	mesh.surface_end()
	indicator.mesh = mesh
	indicator.position = ctrl.player.position + Vector3(0, 0.12, 0)
	indicator.visible = true

func finish() -> void:
	var slot := index
	index = -1
	if is_instance_valid(indicator):
		indicator.queue_free()
	var server_id := ServerRules.slot_skill_id(GameApp.my_class, slot + 1)
	if server_id != 0 and not GameApp.skill_learned(server_id):
		if hud.has_method("open_skills"):
			hud.open_skills()
		aim.clear()
		return
	if not dragged:
		hud.cast_skill(slot)
	elif offset.length() >= DRAG_PX:
		var ctrl = hud._player_controller()
		if ctrl:
			ctrl.trigger_mu_skill(slot + 1, aim.duplicate())
	aim.clear()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		index = -1
		if is_instance_valid(indicator):
			indicator.queue_free()
