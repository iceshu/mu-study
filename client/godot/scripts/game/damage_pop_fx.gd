extends RefCounted
class_name DamagePopFx

## One lazy pool per EntityView. Newest at the bottom; never sum or reroll hits.
const LIMIT := 3
const BASE_Y := 2.35
const STACK_Y := 0.38

## Mirrors EntityView.DamagePopType ints (avoid cyclic class_name load).
const T_DAMAGE := 0
const T_EXCELLENT := 1
const T_HURT := 2
const T_HEAL := 3
const T_MISS := 4
const T_CRIT := 5

class Pop extends Label3D:
	var motion: Tween
	var badge: Label3D
	var rise := 0.0
	var lane := 0

	func animate(age: float) -> void:
		var t := 1.0 - age
		rise = 34.0 * (1.0 - t * t)
		var punch := 0.18 if font_size >= 48 else 0.09
		var zoom := lerpf(0.75, 1.0 + punch, smoothstep(0.0, 0.10, age)) - punch * smoothstep(0.10, 0.29, age)
		scale = Vector3.ONE * zoom
		var alpha := 1.0 - smoothstep(0.56, 1.0, age)
		modulate.a = alpha
		outline_modulate.a = alpha
		if badge.visible:
			badge.modulate.a = alpha
			badge.outline_modulate.a = alpha
		place()

	func place() -> void:
		# Screen-space lift keeps rows distinct even at steep camera angles.
		position.y = BASE_Y + lane * STACK_Y
		offset.y = (rise + 40.0 + lane * 49.0) / scale.y
		badge.offset.y = offset.y

var _active: Array[Pop] = []
var _idle: Array[Pop] = []
static var _font: FontVariation

func _label(label: Label3D) -> void:
	if _font == null:
		_font = FontVariation.new()
		_font.base_font = ThemeDB.fallback_font
		_font.variation_embolden = 0.55
	label.font = _font
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.outline_size = 9
	label.outline_modulate = Color("362134")

func _new_pop(host: Node3D) -> Pop:
	var pop := Pop.new()
	_label(pop)
	pop.badge = Label3D.new()
	_label(pop.badge)
	pop.badge.font = ThemeDB.fallback_font
	pop.badge.font_size = 26
	pop.badge.outline_size = 7
	pop.add_child(pop.badge)
	host.add_child(pop)
	return pop

func _finish(pop: Pop) -> void:
	_active.erase(pop)
	pop.hide()
	pop.remove_meta("damage_pop_type")
	_idle.append(pop)

func count() -> int:
	return _active.size()

func spawn(host: Node3D, dmg: int, pop_type: int, element: String = "", compact := false) -> Pop:
	if _active.size() == LIMIT:
		var oldest := _active[0]
		oldest.motion.kill()
		_finish(oldest)
	for row in _active:
		row.lane += 1
		row.place()
	var pop: Pop = _idle.pop_back() if not _idle.is_empty() else _new_pop(host)
	_active.append(pop)
	pop.lane = 0
	pop.set_meta("damage_pop_type", pop_type)
	pop.show()
	var badge := pop.badge
	badge.hide()
	pop.offset.x = 0.0
	match pop_type:
		T_EXCELLENT, T_CRIT:
			var crit := pop_type == T_CRIT
			pop.text = "%d!" % dmg
			pop.font_size = 50 if crit else 48
			pop.modulate = Color("ffb540") if crit else Color("ffe591")
			badge.text = "暴击" if crit else "卓越"
			badge.modulate = Color("ff5030") if crit else Color("df92ff")
			badge.show()
			# Inline badge and amount share one baseline, punch and fade.
			pop.offset.x = 30.0
			badge.offset.x = -0.5 * _font.get_string_size(pop.text, HORIZONTAL_ALIGNMENT_LEFT, -1, pop.font_size).x - 4.0
		T_HURT:
			pop.text = "-%d" % dmg
			pop.font_size = 30
			pop.modulate = Color("ff6960")
		T_HEAL:
			pop.text = "+%d" % dmg
			pop.font_size = 34
			pop.modulate = Color("59f9ac")
		T_MISS:
			pop.text = "Miss"
			pop.font_size = 28
			pop.modulate = Color("bcc2ce")
		_:
			pop.text = "%d" % dmg
			pop.font_size = 36
			pop.modulate = Color("fff19a")
	if compact:
		pop.font_size = 26
		pop.offset.x = 0.0
		badge.hide()
	if ItemAttrView.TINT.has(element):
		pop.modulate = ItemAttrView.TINT[element]
	var cam := host.get_viewport().get_camera_3d()
	pop.pixel_size = 0.01
	if cam:
		var height := host.get_viewport().get_visible_rect().size.y
		var depth := 1.0 if cam.projection == Camera3D.PROJECTION_ORTHOGONAL else cam.global_basis.z.dot(cam.global_position - host.global_position - Vector3.UP * BASE_Y)
		var pitch := 2.0 * depth / (cam.get_camera_projection().y.y * height)
		pop.pixel_size = maxf(0.001, pitch * clampf(height / 850.0, 0.65, 1.0))
	badge.pixel_size = pop.pixel_size
	pop.animate(0.0)
	pop.motion = pop.create_tween()
	pop.motion.tween_method(pop.animate, 0.0, 1.0, 0.88)
	pop.motion.tween_callback(_finish.bind(pop))
	return pop
