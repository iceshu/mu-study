extends "res://scripts/ui/skill_aim.gd"
## Range preview and screen-space cancellation for the existing pointer owner.
## No class_name: usable without rebuilding the global script-class cache.
const MuTheme = preload("res://scripts/ui/mu_theme.gd")
var cancel_zone: Label
var cancelling := false
var preview_skill := 0
var range_radius := 0.0

func _ready() -> void:
	cancel_zone = Label.new()
	cancel_zone.name = "CancelZone"
	cancel_zone.text = "取消施法"
	cancel_zone.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cancel_zone.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cancel_zone.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cancel_zone.add_theme_font_size_override("font_size", MuTheme.FS_H1)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.35, 0.04, 0.06, 0.88)
	style.set_corner_radius_all(12)
	cancel_zone.add_theme_stylebox_override("normal", style)
	add_child(cancel_zone)
	cancel_zone.hide()
	_layout_cancel_zone()
	get_viewport().size_changed.connect(_layout_cancel_zone)

func _layout_cancel_zone() -> void:
	var size := get_viewport().get_visible_rect().size
	cancel_zone.position = Vector2(size.x * 0.25, 16)
	cancel_zone.size = Vector2(size.x * 0.5, maxf(64, size.y * 0.14))

func begin(slot_index: int, id: int, center: Vector2) -> void:
	var skill_id := ServerRules.slot_skill_id(GameApp.my_class, slot_index + 1)
	if skill_id == 0:
		return
	super.begin(slot_index, id, center)
	preview_skill = skill_id
	range_radius = float(ServerRules.skill_range(skill_id)) * GameConfig.TILE
	cancelling = false
	aim.clear()
	_draw_preview()

func update_drag(screen_position: Vector2) -> void:
	if index < 0:
		return
	offset = screen_position - origin
	dragged = dragged or offset.length() >= DRAG_PX
	cancelling = dragged and (cancel_zone.get_global_rect().has_point(screen_position) or offset.length() < DRAG_PX)
	cancel_zone.visible = dragged
	cancel_zone.modulate = Color(1, 0.5, 0.5) if cancelling else Color.WHITE
	var ctrl = hud._player_controller()
	if ctrl != null and dragged:
		var axes: Dictionary = ctrl.camera_rig.move_axes()
		var direction: Vector3 = axes.right * offset.x - axes.forward * offset.y
		direction.y = 0
		aim = {"direction": direction.normalized(), "distance": range_radius * minf(offset.length() / AIM_RADIUS, 1.0)}
	_draw_preview()

func _input(event: InputEvent) -> void:
	# Release coordinates are authoritative, even when no final motion was delivered.
	if index >= 0:
		if event is InputEventScreenTouch and event.index == pointer and not event.pressed:
			update_drag(event.position)
		elif pointer == -1 and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
			update_drag(event.position)
	super._input(event)

func _process(_delta: float) -> void:
	if index >= 0 and is_instance_valid(indicator):
		var ctrl = hud._player_controller()
		if ctrl != null and is_instance_valid(ctrl.player):
			indicator.global_position = ctrl.player.global_position + Vector3(0, 0.12, 0)

func _circle(mesh: ImmediateMesh, center: Vector3, radius: float) -> void:
	for i in range(64):
		var a := TAU * i / 64.0
		var b := TAU * (i + 1) / 64.0
		mesh.surface_add_vertex(center + Vector3(sin(a), 0, cos(a)) * radius)
		mesh.surface_add_vertex(center + Vector3(sin(b), 0, cos(b)) * radius)

func _draw_preview() -> void:
	var ctrl = hud._player_controller()
	if ctrl == null or not is_instance_valid(ctrl.player):
		return
	if not is_instance_valid(indicator):
		indicator = MeshInstance3D.new()
		ctrl.map_world.add_child(indicator)
	var mesh := ImmediateMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.no_depth_test = true
	mat.albedo_color = Color(1, 0.3, 0.25, 0.85) if cancelling else Color(0.2, 0.9, 1, 0.85)
	mesh.surface_begin(Mesh.PRIMITIVE_LINES, mat)
	_circle(mesh, Vector3.ZERO, range_radius)
	var direction: Vector3 = aim.get("direction", Vector3(sin(ctrl.player._target_yaw), 0, cos(ctrl.player._target_yaw)))
	var kind := ServerRules.skill_kind(preview_skill)
	if bool(ServerRules.skill(preview_skill).get("aoe", false)):
		var center := Vector3(0, 0.025, 0)
		if not ServerRules.aoe_on_caster(preview_skill):
			center += direction * float(aim.get("distance", 0.0))
		_circle(mesh, center, ServerRules.aoe_radius(preview_skill) * GameConfig.TILE)
		mesh.surface_add_vertex(Vector3.ZERO)
		mesh.surface_add_vertex(center)
	elif kind not in ["buff", "heal"]:
		var tip := direction * range_radius
		var side := Vector3(direction.z, 0, -direction.x) * range_radius * 0.15
		mesh.surface_add_vertex(Vector3.ZERO)
		mesh.surface_add_vertex(tip)
		for wing in [tip * 0.75 + side, tip * 0.75 - side]:
			mesh.surface_add_vertex(tip)
			mesh.surface_add_vertex(wing)
	mesh.surface_end()
	indicator.mesh = mesh
	indicator.global_position = ctrl.player.global_position + Vector3(0, 0.12, 0)
	indicator.visible = true

func _clear_preview() -> void:
	if is_instance_valid(indicator):
		indicator.queue_free()
	indicator = null
	if is_instance_valid(cancel_zone):
		cancel_zone.hide()
	aim.clear()
	index = -1
	pointer = -2
	cancelling = false

func finish() -> void:
	if index < 0:
		return
	if not cancelling:
		# Keep tap auto-targeting and the controller's existing aim buffer unchanged.
		super.finish()
	_clear_preview()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_EXIT_TREE:
		_clear_preview()
