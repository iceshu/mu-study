extends Control
## One non-interactive marquee, stable priority among pending messages.
const MU = preload("res://scripts/ui/mu_theme.gd")
const PRIORITY := {"gm": 3, "announcement": 2, "horn": 1}
const TITLES := {"gm": "GM 公告", "announcement": "全服公告", "horn": "小喇叭"}
var pending: Array[Dictionary] = []
var current := ""
var elapsed := 0.0
var title := Label.new()
var mask := Control.new()
var message := Label.new()

func _ready() -> void:
	name = "AnnouncementBanner"
	mouse_filter = MOUSE_FILTER_IGNORE
	mask.mouse_filter = MOUSE_FILTER_IGNORE
	mask.clip_contents = true
	add_child(title)
	add_child(mask)
	mask.add_child(message)
	for label in [title, message]:
		label.add_theme_font_override("font", MU.body_font())
		label.add_theme_font_size_override("font_size", 16)
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_color", MU.GOLD_HI)
	message.add_theme_color_override("font_color", Color("fff0ce"))
	hide()

func place(safe: Rect2) -> void:
	size = Vector2(clampf(safe.size.x - 470, 260, 600), 38)
	var top := 71 if safe.size.y < 520 else 84
	global_position = Vector2(safe.get_center().x - size.x / 2, safe.position.y + top)
	title.size = Vector2(88, size.y)
	mask.position = Vector2(101, 0)
	mask.size = Vector2(size.x - 118, size.y)

func _draw() -> void:
	draw_style_box(MU._flat_box(Color("100e0df5"), Color("cd9e4f"), 1, 5, 0, 0), Rect2(Vector2.ZERO, size))
	draw_style_box(MU._flat_box(Color("523213"), Color.TRANSPARENT, 0, 3, 0, 0), Rect2(3, 3, 84, size.y - 6))
	for x in [89, size.x - 9]:
		var p := Vector2(x, size.y / 2)
		draw_colored_polygon(PackedVector2Array([p + Vector2(-3,0), p + Vector2(0,-5), p + Vector2(3,0), p + Vector2(0,5)]), MU.GOLD_HI)

func reset() -> void:
	pending.clear()
	current = ""
	hide()

func enqueue(row: Dictionary) -> void:
	var i := 0
	while i < pending.size() and PRIORITY[pending[i].kind] >= PRIORITY[row.kind]:
		i += 1
	pending.insert(i, row)
	if pending.size() > 20:
		pending.pop_back()
	if current.is_empty():
		_next()

func _next() -> void:
	if pending.is_empty():
		reset()
		return
	var row: Dictionary = pending.pop_front()
	current = row.kind
	title.text = TITLES[current]
	message.text = (str(row.fromName) + "：" if current == "horn" else "") + str(row.text)
	message.size = Vector2(0, 38)
	message.position = Vector2.ZERO
	elapsed = 0
	show()

func _process(delta: float) -> void:
	if current.is_empty() or not is_visible_in_tree():
		return
	elapsed += delta
	var overflow := maxf(0, message.size.x - mask.size.x)
	message.position.x = -clampf((elapsed - 1.5) * 80, 0, overflow)
	if elapsed >= 4 + overflow / 80:
		_next()
