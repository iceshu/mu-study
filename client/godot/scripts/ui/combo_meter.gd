extends Control

# Damage 1016 supplies the complete state. The local clock only animates expiry.
var hits := 0
var best := 0
var bonus := 0
var remaining := 0.0
var duration := 0.0
var chrome := true

func _ready() -> void:
	name = "ComboMeter"
	mouse_filter = MOUSE_FILTER_IGNORE
	_reset()
	GameApp.damage_event.connect(_damage)
	GameApp.entity_die.connect(_death)

func fit(safe: Rect2) -> void:
	var compact := safe.size.y < 520 or safe.size.x < 1000
	size = Vector2(196, 50) if compact else Vector2(240, 60)
	position = Vector2(safe.get_center().x - size.x * 0.5, safe.end.y - size.y - 70).round()
	queue_redraw()

func _damage(p: Dictionary) -> void:
	if GameApp.my_entity_id == 0 or int(p.get("attackerId", 0)) != GameApp.my_entity_id:
		return
	var state: Dictionary = p.get("combo", {})
	if state.is_empty():
		return
	hits = int(state.hits)
	best = int(state.best)
	bonus = int(state.bonus)
	duration = float(state.windowMs) / 1000.0
	remaining = duration
	visible = chrome and remaining > 0
	set_process(remaining > 0)
	queue_redraw()

func _death(id: int, _killer: int) -> void:
	if id == GameApp.my_entity_id:
		_reset()

func _reset() -> void:
	hits = 0
	remaining = 0
	hide()
	set_process(false)

func _process(delta: float) -> void:
	remaining -= delta
	if remaining <= 0:
		_reset()
	else:
		queue_redraw()

func _draw() -> void:
	if remaining <= 0:
		return
	var w := size.x
	var h := size.y
	var gold := Color("efbc63")
	var rim := PackedVector2Array([Vector2(0,h/2), Vector2(10,1), Vector2(w-10,1), Vector2(w,h/2), Vector2(w-10,h-1), Vector2(10,h-1), Vector2(0,h/2)])
	draw_colored_polygon(rim, Color("120f0cf5"))
	draw_polyline(rim, Color("af8343"), 1.5, true)
	var font := get_theme_default_font()
	var small := 13 if w < 220 else 15
	var number := str(hits)
	var fs := 25 if w < 220 else 32
	while fs > 10 and font.get_string_size(number, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > w * 0.34:
		fs -= 1
	draw_string(font, Vector2(10,h*0.42+fs*0.33), number, HORIZONTAL_ALIGNMENT_CENTER, w*0.34, fs, Color("ffdf8c"))
	var x := w * 0.42
	draw_line(Vector2(x-5,9), Vector2(x-5,h-13), Color("74532b"))
	draw_string(font, Vector2(x,h*0.39), "连击  +%d%%" % bonus, HORIZONTAL_ALIGNMENT_CENTER, w-x-12, small+2, gold)
	draw_string(font, Vector2(x,h*0.72), "最佳  %d" % best, HORIZONTAL_ALIGNMENT_CENTER, w-x-12, small, Color("f1dcc0"))
	draw_rect(Rect2(14,h-8,w-28,3), Color("503823"))
	draw_rect(Rect2(14,h-8,(w-28)*remaining/duration,3), gold)
