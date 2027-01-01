extends Control
## Floating on-screen joystick (G7); feeds PlayerController via MapWorld.
## The control is a background input zone covering the safe area's bottom-left
## 45% width x 60% height. Pressing anywhere in it moves the stick center to the
## press point; releasing snaps it back to the default well and fades it out.
## It sits first among its siblings so HUD widgets drawn above it (chat, buttons,
## panels) receive touches before it does.

signal stick_moved(v: Vector2)

@export var radius: float = 64.0
## Mobile tuning: ignore accidental edge drift, then use a gentle response curve.
@export_range(0.0, 0.5, 0.01) var deadzone: float = 0.14
@export_range(0.5, 2.0, 0.05) var response_power: float = 0.78
var _origin: Vector2 = Vector2.ZERO
var _active: bool = false
var _touch_index: int = -1
## Tests inject a fake DisplayServer safe area (screen coords) to simulate notches.
var _safe_area_override: Variant = null

## Design offsets from map.tscn (bottom-left stick well).
const DESIGN_LEFT := 24.0
const DESIGN_FROM_BOTTOM_TOP := 320.0
const DESIGN_SIZE := Vector2(156, 156)
## Floating input zone as a fraction of the safe area (bottom-left anchored).
const ZONE_WIDTH_FRAC := 0.45
const ZONE_HEIGHT_FRAC := 0.6
## Idle (released) opacity and fade duration.
const IDLE_ALPHA := 0.45
const FADE_SEC := 0.25

## Stick center in local coords; equals _default_center while idle.
var _center: Vector2 = Vector2.ZERO
var _default_center: Vector2 = Vector2.ZERO
var _knob: Vector2 = Vector2.ZERO
var _fade_tween: Tween = null

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	# Background layer: later siblings (HUD, chat) are hit-tested first.
	var p := get_parent()
	if p != null and get_index() != 0:
		p.move_child.call_deferred(self, 0)
	_layout_to_safe_area()
	modulate.a = IDLE_ALPHA
	var vp := get_viewport()
	if vp != null and not vp.size_changed.is_connected(_on_viewport_size_changed):
		vp.size_changed.connect(_on_viewport_size_changed)
	# Catch releases that leave the zone — otherwise stick stays latched and the
	# character keeps walking (often looks like "always going right").
	set_process_input(false)
	set_process_unhandled_input(true)
	set_process(false)
	_active = false
	_touch_index = -1
	_knob = Vector2.ZERO
	stick_moved.emit(Vector2.ZERO)

func _exit_tree() -> void:
	if _active:
		_end()

func _notification(what: int) -> void:
	# Window focus loss / app pause must clear latch; GUI never sees the up event.
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		if _active:
			_end()
		elif _knob != Vector2.ZERO:
			stick_moved.emit(Vector2.ZERO)
			_knob = Vector2.ZERO

func _on_viewport_size_changed() -> void:
	_layout_to_safe_area()

## Overridable wrapper around DisplayServer.get_display_safe_area() (screen coords).
func _display_safe_area() -> Rect2i:
	if _safe_area_override != null:
		return _safe_area_override as Rect2i
	return DisplayServer.get_display_safe_area()

## Safe area in this control's parent coordinate space.
func _safe_rect() -> Rect2:
	var parent_ctl := get_parent() as Control
	var space := parent_ctl.size if parent_ctl != null else get_viewport().get_visible_rect().size
	var win := get_window()
	var win_size := Vector2(win.size) if win != null else Vector2.ZERO
	if win_size.x <= 0.0 or win_size.y <= 0.0 or space.x <= 0.0 or space.y <= 0.0:
		return Rect2(Vector2.ZERO, space)
	var safe_screen := _display_safe_area()
	var win_pos := Vector2(DisplayServer.window_get_position())
	var local_pos := Vector2(safe_screen.position) - win_pos
	var local_end := local_pos + Vector2(safe_screen.size)
	local_pos = local_pos.clamp(Vector2.ZERO, win_size)
	local_end = local_end.clamp(Vector2.ZERO, win_size)
	if local_end.x <= local_pos.x or local_end.y <= local_pos.y:
		return Rect2(Vector2.ZERO, space)
	var scale := space / win_size
	return Rect2(local_pos * scale, (local_end - local_pos) * scale)

func _layout_to_safe_area() -> void:
	var safe := _safe_rect()
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	# Default well (the old fixed 156x156 area) in parent coords.
	var well_pos := Vector2(safe.position.x + DESIGN_LEFT, safe.end.y - DESIGN_FROM_BOTTOM_TOP)
	var zone_w := maxf(safe.size.x * ZONE_WIDTH_FRAC, DESIGN_LEFT + DESIGN_SIZE.x)
	# Never shrink below the default well (short phone viewports).
	var zone_top := minf(safe.end.y - safe.size.y * ZONE_HEIGHT_FRAC, well_pos.y)
	zone_top = maxf(zone_top, safe.position.y)
	position = Vector2(safe.position.x, zone_top)
	size = Vector2(zone_w, safe.end.y - zone_top)
	_default_center = well_pos - position + DESIGN_SIZE * 0.5
	if not _active:
		_center = _default_center
		_origin = _center
		_knob = Vector2.ZERO
	queue_redraw()

## Default (idle) stick well in global coords; the pre-G7 fixed area.
func default_stick_rect() -> Rect2:
	return Rect2(get_global_rect().position + _default_center - DESIGN_SIZE * 0.5, DESIGN_SIZE)

func _process(_delta: float) -> void:
	if _active and _touch_index == -1 and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_end()

func _response_vector(raw: Vector2) -> Vector2:
	var magnitude := minf(raw.length(), 1.0)
	if magnitude <= deadzone:
		return Vector2.ZERO
	var normalized := raw / magnitude
	var remapped := (magnitude - deadzone) / (1.0 - deadzone)
	return normalized * pow(clampf(remapped, 0.0, 1.0), response_power)

func _emit_stick(raw: Vector2) -> void:
	stick_moved.emit(_response_vector(raw))

func _begin(at: Vector2) -> void:
	_active = true
	_origin = at
	_center = at
	_knob = Vector2.ZERO
	set_process_input(true)
	set_process(_touch_index == -1)
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	modulate.a = 1.0
	queue_redraw()

func _end() -> void:
	_active = false
	_touch_index = -1
	_center = _default_center
	_origin = _center
	_knob = Vector2.ZERO
	set_process_input(false)
	set_process(false)
	stick_moved.emit(Vector2.ZERO)
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	if is_inside_tree():
		_fade_tween = create_tween()
		_fade_tween.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
		_fade_tween.tween_property(self, "modulate:a", IDLE_ALPHA, FADE_SEC)
	else:
		modulate.a = IDLE_ALPHA
	queue_redraw()

## Global input while latched: release / cancel outside the Control still ends the stick.
func _input(event: InputEvent) -> void:
	if not _active:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed and _touch_index == -1:
			_end()
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if not st.pressed and st.index == _touch_index:
			_end()
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and _touch_index == -1:
		if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			_end()
			return
		# Keep knob in sync when the cursor leaves the zone while dragging.
		var local := get_local_mouse_position()
		var delta2 := local - _origin
		if delta2.length() > radius:
			delta2 = delta2.normalized() * radius
		_knob = delta2
		var v2 := delta2 / radius
		_emit_stick(Vector2(v2.x, v2.y))
		queue_redraw()

# Touch presses outside the desktop mouse well reach here only if no HUD ate them.
func _unhandled_input(event: InputEvent) -> void:
	if _active or not event is InputEventScreenTouch:
		return
	var st := event as InputEventScreenTouch
	var local := get_global_transform_with_canvas().affine_inverse() * st.position
	if st.pressed and Rect2(Vector2.ZERO, size).has_point(local):
		_touch_index = st.index
		_begin(local)
		stick_moved.emit(Vector2.ZERO)
		get_viewport().set_input_as_handled()

func _has_point(point: Vector2) -> bool:
	if _active or DisplayServer.is_touchscreen_available():
		return Rect2(Vector2.ZERO, size).has_point(point)
	return Rect2(_default_center - DESIGN_SIZE * 0.5, DESIGN_SIZE).has_point(point)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed and not _active:
			_begin(st.position)
			_touch_index = st.index
			stick_moved.emit(Vector2.ZERO)
		elif not st.pressed and st.index == _touch_index:
			_end()
	elif event is InputEventScreenDrag and _active:
		var sd := event as InputEventScreenDrag
		if sd.index != _touch_index:
			return
		var delta := sd.position - _origin
		if delta.length() > radius:
			delta = delta.normalized() * radius
		_knob = delta
		var v := delta / radius
		# Screen Y down → map to stick Y (Godot get_vector style: +y = back)
		_emit_stick(Vector2(v.x, v.y))
		queue_redraw()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				var well_rect := Rect2(_default_center - DESIGN_SIZE * 0.5, DESIGN_SIZE)
				if not _active and (DisplayServer.is_touchscreen_available() or well_rect.has_point(mb.position)):
					_begin(mb.position)
			elif _active and _touch_index == -1:
				_end()
	elif event is InputEventMouseMotion and _active and _touch_index == -1 and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		var mm := event as InputEventMouseMotion
		var delta2 := mm.position - _origin
		if delta2.length() > radius:
			delta2 = delta2.normalized() * radius
		_knob = delta2
		var v2 := delta2 / radius
		_emit_stick(Vector2(v2.x, v2.y))
		queue_redraw()

func _draw() -> void:
	var c := _center
	# A6: textured base/knob; fall back to geometric circles if chrome missing.
	var base_tex := MuTheme.chrome_tex("stick_base.png")
	if base_tex != null:
		draw_texture_rect(base_tex, Rect2(c - DESIGN_SIZE * 0.5, DESIGN_SIZE), false)
	else:
		draw_circle(c, radius, Color(1, 1, 1, 0.12))
		draw_arc(c, radius, 0, TAU, 48, Color(1, 1, 1, 0.35), 2.0)
	if _active:
		var knob_r := radius * 0.38
		var knob_c := c + _knob
		var knob_tex := MuTheme.chrome_tex("stick_knob.png")
		if knob_tex != null:
			var knob_side := knob_r * 2.0
			draw_texture_rect(knob_tex, Rect2(knob_c - Vector2(knob_side, knob_side) * 0.5, Vector2(knob_side, knob_side)), false)
		else:
			draw_circle(knob_c, knob_r, Color(1, 1, 1, 0.30))
