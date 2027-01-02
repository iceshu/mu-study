extends Control

# Damage 1016 supplies the complete state. The local clock only animates expiry.
var hits := 0
var best := 0
var bonus := 0
var remaining := 0.0
var duration := 0.0
var chrome := true
var milestone := ""
var preview := ""

func _ready() -> void:
	name = "ComboMeter"
	mouse_filter = MOUSE_FILTER_IGNORE
	_reset()
	GameApp.damage_event.connect(_damage)
	GameApp.entity_die.connect(_death)

func fit(safe: Rect2) -> void:
	var compact := safe.size.y < 520 or safe.size.x < 1000
	size = Vector2(244, 68) if compact else Vector2(300, 82)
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
	var target := int(state.get("nextHits", -1))
	var next_bonus := int(state.get("nextBonus", 0))
	milestone = "增伤 +%d%%" % bonus
	if target > hits:
		milestone += "   再%d击达%d连 +%d%%" % [target - hits, target, next_bonus]
	elif target == 0:
		milestone += "   已满档 · 命中续时"
	# Compare the same hit before downstream modifiers, not final HP lost.
	var base := int(state.get("baseDamage", 0))
	preview = "普攻或技能命中续时"
	if base > 0:
		var current := base + floori(base * bonus / 100.0)
		if target > hits:
			preview = "减免前  %d → 下档 %d" % [current, base + floori(base * next_bonus / 100.0)]
		else:
			preview = "减免前  %d（连击 +%d）" % [current, current - base]
	var link := int(state.get("linkBonus", 0))
	if link > 0:
		preview = "异技衔接 +%d%%  ·  已计入本击增伤" % link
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
	var small := 13 if w < 260 else 16
	var timer := Color("ff7959") if remaining <= 1.0 else Color("8fe5d1")
	_line(font, "%d 连击" % hits, 12, h*0.30, w*0.35, small+4, Color("ffdf8c"))
	_line(font, "最佳 %d" % best, w*0.40, h*0.29, w*0.31, small, Color("dfcbae"))
	_line(font, "%.1fs" % (ceilf(remaining*10)/10), w*0.71, h*0.30, w*0.24, small+2, timer)
	_line(font, milestone, 10, h*0.56, w-20, small+1, gold)
	_line(font, preview, 12, h*0.80, w-24, small, Color("f6e9d6"))
	draw_rect(Rect2(14,h-8,w-28,3), Color("503823"))
	draw_rect(Rect2(14,h-8,(w-28)*remaining/duration,3), timer)

func _line(font: Font, text: String, x: float, y: float, width: float, fs: int, tint: Color) -> void:
	while fs > 10 and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > width:
		fs -= 1
	draw_string(font, Vector2(x, roundf(y)), text, HORIZONTAL_ALIGNMENT_CENTER, width, fs, tint)
