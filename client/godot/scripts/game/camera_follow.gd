extends Node3D
class_name CameraFollow

## Honor-of-Kings-style framing (research 2026-11-05):
## FOV 45°, pitch 50°, distance 22, yaw -45° (diagonal, unchanged).
## Hero sits slightly below center via look_ahead; more ground shows ahead.
## Touch devices lock yaw/pitch (no orbit); pinch-zoom replaces the wheel.
## Desktop keeps right-drag orbit + wheel zoom for debugging.
@export var target: Node3D
@export var distance: float = 22.0
@export var min_distance: float = 6.0
@export var max_distance: float = 26.0
@export var pitch_deg: float = 50.0
@export var yaw_deg: float = -45.0
@export var min_pitch: float = 14.0
@export var max_pitch: float = 56.0
@export var fov_deg: float = 45.0
@export var look_ahead: float = 2.0
@export var sens: float = 0.25
@export var follow_smooth: float = 10.0
@export var zoom_smooth: float = 12.0

@onready var _cam: Camera3D = $Camera3D

var _orbiting: bool = false
var _target_distance: float = 22.0
var _target_yaw: float = -45.0
var _target_pitch: float = 50.0
var _shake_trauma: float = 0.0
var _shake_time: float = 0.0
var _initialized: bool = false
## Set from DisplayServer in _ready. Tests may override.
var lock_orbit: bool = false

# Product design choices, not reference-derived camera values.
signal height_preset_changed(index: int)
const HEIGHT_PRESETS := [
	{"label": "近", "distance": 14.0, "pitch": 56.0},
	{"label": "中", "distance": 22.0, "pitch": 50.0},
	{"label": "远", "distance": 26.0, "pitch": 42.0},
]
const SETTINGS_PATH := "user://settings.cfg"
var height_preset_index: int = 1

func apply_height_preset(index: int, persist: bool = true) -> void:
	height_preset_index = clampi(index, 0, HEIGHT_PRESETS.size() - 1)
	var preset: Dictionary = HEIGHT_PRESETS[height_preset_index]
	_target_distance = preset["distance"]
	_target_pitch = preset["pitch"]
	# Manual input continues to own the targets until the next button press.
	# Do not change distance/pitch here: the existing process smoothing applies.
	if persist:
		var config := ConfigFile.new()
		var error := config.load(SETTINGS_PATH)
		if error == OK or error == ERR_FILE_NOT_FOUND:
			# Reload before saving to preserve settings owned by other features.
			config.set_value("camera", "height_preset", height_preset_index)
			if config.save(SETTINGS_PATH) != OK:
				push_warning("Could not save camera height preset")
		else:
			push_warning("Could not read settings; camera preset not saved")
	height_preset_changed.emit(height_preset_index)

func cycle_height_preset() -> void:
	apply_height_preset((height_preset_index + 1) % HEIGHT_PRESETS.size())

func _load_height_preset() -> void:
	var config := ConfigFile.new()
	if config.load(SETTINGS_PATH) != OK:
		return
	var saved: Variant = config.get_value("camera", "height_preset", 1)
	if saved is int and saved >= 0 and saved < HEIGHT_PRESETS.size():
		apply_height_preset(saved, false)

# 10% magnify ≈ one mouse-wheel notch (1.2 world units).
const PINCH_TO_WHEEL := 12.0

# Visual-only occlusion: imported props often have no physics bodies. Test their
# mesh bounds instead, without adding/changing gameplay collision shapes.
const OCCLUSION_ALPHA := 0.04
const OCCLUSION_SPEED := 6.0
const OCCLUSION_HOLD := 0.18
const OCCLUSION_MARGIN := 0.25
var _occlusion_root: Node3D
var _occlusion_props: Array[Dictionary] = []
var _occlusion_fades: Dictionary = {}
var _occlusion_child_count := -1

func set_occlusion_root(props: Node3D) -> void:
	_restore_occlusion()
	_occlusion_root = props
	_occlusion_child_count = -1

func _exit_tree() -> void:
	_restore_occlusion()

func _restore_occlusion() -> void:
	for state in _occlusion_fades.values():
		_restore_prop_materials(state)
	_occlusion_fades.clear()
	_occlusion_props.clear()

func _restore_prop_materials(state: Dictionary) -> void:
	for slot in state["slots"]:
		if is_instance_valid(slot["mesh"]):
			slot["mesh"].set_surface_override_material(slot["surface"], slot["original"])

func _collect_occlusion_meshes(node: Node, meshes: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D and node.mesh != null:
		meshes.append(node)
	for child in node.get_children():
		_collect_occlusion_meshes(child, meshes)

func _begin_prop_fade(meshes: Array[MeshInstance3D]) -> Dictionary:
	var slots: Array[Dictionary] = []
	for mesh in meshes:
		if not is_instance_valid(mesh):
			continue
		for surface in range(mesh.mesh.get_surface_count()):
			var source := mesh.get_active_material(surface)
			if source != null and not source is BaseMaterial3D:
				continue # Custom shaders have no generic alpha contract.
			var material: BaseMaterial3D = source.duplicate() if source != null else StandardMaterial3D.new()
			var original := mesh.get_surface_override_material(surface)
			var alpha := material.albedo_color.a
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mesh.set_surface_override_material(surface, material)
			slots.append({"mesh": mesh, "surface": surface, "original": original,
				"material": material, "alpha": alpha})
	return {"slots": slots, "opacity": 1.0, "hold": OCCLUSION_HOLD}

func _update_occlusion(delta: float, look_target: Vector3) -> void:
	if not is_instance_valid(_occlusion_root):
		if not _occlusion_fades.is_empty():
			_restore_occlusion()
		return
	# Props are static after placement. Rebuild only when map props are added/removed.
	if _occlusion_child_count != _occlusion_root.get_child_count():
		_occlusion_props.clear()
		for prop in _occlusion_root.get_children():
			var meshes: Array[MeshInstance3D] = []
			_collect_occlusion_meshes(prop, meshes)
			if not meshes.is_empty():
				_occlusion_props.append({"prop": prop, "meshes": meshes})
		_occlusion_child_count = _occlusion_root.get_child_count()
	var hits: Dictionary = {}
	for entry in _occlusion_props:
		var prop = entry["prop"]
		if not is_instance_valid(prop) or not prop.is_visible_in_tree():
			continue
		for mesh in entry["meshes"]:
			if not is_instance_valid(mesh) or not mesh.is_visible_in_tree():
				continue
			var bounds: AABB = mesh.global_transform * mesh.get_aabb()
			if bounds.grow(OCCLUSION_MARGIN).intersects_segment(_cam.global_position, look_target) != null:
				hits[prop] = true
				if not _occlusion_fades.has(prop):
					_occlusion_fades[prop] = _begin_prop_fade(entry["meshes"])
				break
	for prop in _occlusion_fades.keys():
		var state: Dictionary = _occlusion_fades[prop]
		if not is_instance_valid(prop):
			_restore_prop_materials(state)
			_occlusion_fades.erase(prop)
			continue
		state["hold"] = OCCLUSION_HOLD if hits.has(prop) else maxf(0.0, state["hold"] - delta)
		var fading: bool = state["hold"] > 0.0
		state["opacity"] = move_toward(state["opacity"], OCCLUSION_ALPHA if fading else 1.0, delta * OCCLUSION_SPEED)
		for slot in state["slots"]:
			var material: BaseMaterial3D = slot["material"]
			var color := material.albedo_color
			color.a = slot["alpha"] * state["opacity"]
			material.albedo_color = color
		if not fading and state["opacity"] >= 1.0:
			_restore_prop_materials(state)
			_occlusion_fades.erase(prop)

func _ready() -> void:
	_target_distance = distance
	_target_yaw = yaw_deg
	_target_pitch = pitch_deg
	_load_height_preset()
	lock_orbit = DisplayServer.is_touchscreen_available()
	if _cam:
		_cam.fov = fov_deg
	_update_rig(0.0)

## 供技能释放或暴击时调用的震屏效果 (amount 建议 0.2 ~ 0.6)
func add_trauma(amount: float) -> void:
	_shake_trauma = clampf(_shake_trauma + amount, 0.0, 1.0)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			if not lock_orbit:
				_orbiting = mb.pressed
			else:
				_orbiting = false
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_target_distance = clampf(_target_distance - 1.2, min_distance, max_distance)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_target_distance = clampf(_target_distance + 1.2, min_distance, max_distance)
	elif event is InputEventMouseMotion and _orbiting and not lock_orbit:
		var mm := event as InputEventMouseMotion
		_target_yaw -= mm.relative.x * sens
		_target_pitch = clampf(_target_pitch + mm.relative.y * sens, min_pitch, max_pitch)
	elif event is InputEventMagnifyGesture:
		# factor > 1: fingers apart = zoom in (closer). Unhandled so stick/skill
		# buttons that consume their own touches are not fighting this gesture.
		var mag := event as InputEventMagnifyGesture
		_target_distance = clampf(_target_distance + (1.0 - mag.factor) * PINCH_TO_WHEEL, min_distance, max_distance)

func _process(delta: float) -> void:
	if target and is_instance_valid(target):
		if not _initialized:
			global_position = target.global_position
			_initialized = true
		else:
			# 丝滑阻尼跟随目标，过滤地形起伏与走格子的生硬感
			global_position = global_position.lerp(target.global_position, clampf(delta * follow_smooth, 0.0, 1.0))
	
	# 平滑插值滚轮缩放与右键旋转
	distance = lerpf(distance, _target_distance, clampf(delta * zoom_smooth, 0.0, 1.0))
	yaw_deg = lerpf(yaw_deg, _target_yaw, clampf(delta * 16.0, 0.0, 1.0))
	pitch_deg = lerpf(pitch_deg, _target_pitch, clampf(delta * 16.0, 0.0, 1.0))
	
	_update_rig(delta)

func _update_rig(delta: float) -> void:
	if _cam == null:
		return
	var pitch := deg_to_rad(pitch_deg)
	var yaw := deg_to_rad(yaw_deg)
	var offset := Vector3(
		distance * cos(pitch) * sin(yaw),
		distance * sin(pitch),
		distance * cos(pitch) * cos(yaw)
	)
	
	# 计算打击震屏偏移
	var shake_offset := Vector3.ZERO
	if _shake_trauma > 0.0:
		_shake_time += delta * 38.0
		var shake := _shake_trauma * _shake_trauma
		shake_offset = Vector3(
			sin(_shake_time * 1.1) * 0.35 * shake,
			cos(_shake_time * 1.7) * 0.35 * shake,
			sin(_shake_time * 2.3) * 0.25 * shake
		)
		_shake_trauma = maxf(_shake_trauma - delta * 2.2, 0.0)
	
	_cam.position = offset + shake_offset
	# Ground-projected camera forward (same as move_axes). Offset the look
	# target, not the follow target, so the hero sits below screen center.
	var ground_forward := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var look_target := global_position + Vector3(0, 1.0, 0) + ground_forward * look_ahead + shake_offset * 0.4
	_cam.look_at(look_target, Vector3.UP)
	_update_occlusion(delta, look_target)

## Ground-plane axes for camera-relative move.
## forward = away from camera (W). right = camera right (D).
func move_axes() -> Dictionary:
	var yaw := deg_to_rad(yaw_deg)
	var forward := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	return {"forward": forward, "right": right}
