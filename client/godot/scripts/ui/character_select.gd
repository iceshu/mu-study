extends Control

const GOLD := Color("efc67a")
const IVORY := Color("fff0cc")
const MUTED := Color("b4a589")
const SERIF := preload("res://assets/ui/fonts/NotoSerifSC-Regular.otf")
const SANS := preload("res://assets/ui/fonts/NotoSansSC-Regular.otf")
const BACK := preload("res://assets/ui/backdrops/login_backdrop.jpg")
var rows := {}
var art := {}
var slot := 1
var profession := 1
var mode := "select"
var cards: Array[Button] = []
var field: LineEdit
var notice: Label
var small := false
var draft := ""

func _ready() -> void:
	resized.connect(_layout)
	GameApp.toast.connect(_message)

func _message(msg: String) -> void:
	if is_instance_valid(notice):
		notice.text = msg

func show_rows(roster: Array, portraits: Dictionary) -> void:
	art = portraits
	rows.clear()
	var latest := -1
	for row in roster:
		rows[int(row.slot)] = row
		if int(row.lastPlayed) > latest and not row.deleteAt:
			latest = int(row.lastPlayed)
			slot = int(row.slot)
	mode = "select"
	draft = ""
	_layout()

func _box(bg: Color, edge: Color, width := 1) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = edge
	box.set_border_width_all(width)
	box.set_corner_radius_all(4)
	return box

func _place(parent: Control, node: Control, rect: Rect2) -> void:
	parent.add_child(node)
	node.position = rect.position
	node.size = rect.size
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE

func _text(parent: Control, value: String, rect: Rect2, font_size: int, tint: Color, serif := false) -> Label:
	var label := Label.new()
	label.text = value
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.clip_text = true
	label.add_theme_font_override("font", SERIF if serif else SANS)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", tint)
	_place(parent, label, rect)
	return label

func _button(value: String, rect: Rect2, callback: Callable, accent := false) -> Button:
	var b := Button.new()
	b.text = value
	b.add_theme_font_override("font", SANS)
	b.add_theme_font_size_override("font_size", 16 if small else 19)
	b.add_theme_color_override("font_color", IVORY if accent else GOLD)
	b.add_theme_stylebox_override("normal", _box(Color("73451e") if accent else Color("111219ef"), GOLD if accent else Color("876641")))
	b.add_theme_stylebox_override("hover", _box(Color("573921"), GOLD))
	b.add_theme_stylebox_override("pressed", _box(Color("302318"), IVORY))
	_place(self, b, rect)
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	b.pressed.connect(callback)
	return b

func _layout() -> void:
	if art.is_empty() or size.x < 1:
		return
	for node in get_children():
		remove_child(node)
		node.queue_free()
	cards.clear()
	small = size.y < 550
	var bg := TextureRect.new()
	bg.texture = BACK
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_place(self, bg, Rect2(Vector2.ZERO, size))
	var veil := ColorRect.new()
	veil.color = Color("070910dc")
	_place(self, veil, Rect2(Vector2.ZERO, size))
	var mid := size.x / 2
	var top := 56.0 if small else 110.0
	var h := size.y - top - (77 if small else 122)
	var gap := 12.0 if small else 22.0
	var creating := mode == "create"
	var ids := []
	if creating:
		for id in ServerRules.class_ids():
			if art.has(ServerRules.class_key(id)) and not int(ServerRules.CLASSES[id].get("advanceFrom", 0)):
				ids.append(id)
	else:
		ids = [1, 2, 3, 4]
	var width := floorf(minf((size.x * 0.94 - gap * 3) / 4, h * 0.74))
	var x := mid - (width * ids.size() + gap * (ids.size() - 1)) / 2
	var title := "创建角色" if creating else ("删除确认" if mode == "delete" else "选择角色")
	_text(self, "───    ◇    " + title + "    ◇    ───", Rect2(0, 0, size.x, top), 22 if small else 34, GOLD, true)
	_button("返回" if mode != "select" else "切换账号", Rect2(20, top / 2 - 22, 108, 44), _back)
	if not creating:
		_text(self, "%d  /  4" % rows.size(), Rect2(size.x - 115, 0, 95, top), 17, MUTED)
	for id in ids:
		_card(id, Rect2(x, top, width, h), creating)
		x += width + gap
	var y := size.y - (51 if small else 76)
	var row: Dictionary = rows.get(slot, {})
	var hint := ""
	if mode != "select":
		field = LineEdit.new()
		field.secret = not creating
		field.placeholder_text = "角色名 · 2–16 字" if creating else "输入账号密码"
		field.max_length = 16 if creating else 72
		field.add_theme_font_override("font", SANS)
		_place(self, field, Rect2(mid - 223, y, 272, 44))
		field.mouse_filter = Control.MOUSE_FILTER_STOP
		if creating:
			field.text = draft
			field.text_changed.connect(func(v): draft = v)
		else:
			hint = "删除「%s」后 %d 小时内可撤销" % [row.name, GameApp.grace_seconds / 3600]
		_button("确认创建" if creating else "确认删除", Rect2(mid + 63, y, 160, 44), _submit, true)
	elif row.is_empty():
		_button("创建角色", Rect2(mid - 108, y, 216, 44), _change.bind("create"), true)
	elif row.deleteAt:
		_button("撤销删除", Rect2(mid - 108, y, 216, 44), _restore, true)
	else:
		_button("删除角色", Rect2(mid - 188, y, 134, 44), _change.bind("delete"))
		_button("进入游戏", Rect2(mid - 38, y, 226, 44), _enter, true)
	notice = _text(self, hint, Rect2(0, top + h, size.x, y - top - h), 14, GOLD)

func _card(id: int, rect: Rect2, creating: bool) -> void:
	var selected := id == (profession if creating else slot)
	var b := _button("", rect, _pick.bind(id))
	cards.append(b)
	b.add_theme_stylebox_override("normal", _box(Color("17161b") if selected else Color("0d1016eb"), GOLD if selected else Color("705336"), 3 if selected else 1))
	var w := rect.size.x
	var h := rect.size.y
	var row: Dictionary = rows.get(id, {})
	if not creating and row.is_empty():
		_text(b, "＋", Rect2(0, h * 0.3, w, h * 0.3), 44, GOLD, true)
		_text(b, "创建角色", Rect2(0, h * 0.58, w, 32), 16 if small else 21, MUTED)
		return
	var cid := id if creating else int(row["class"])
	var base := int(ServerRules.CLASSES.get(cid, {}).get("advanceFrom", 0))
	var image := TextureRect.new()
	image.texture = art.get(ServerRules.class_key(base if base else cid), art.knight)
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	var info := (48 if small else 74) if creating else (98 if small else 142)
	var y := h - info
	_place(b, image, Rect2(5, 5, w - 10, y - 5))
	var line := ColorRect.new()
	line.color = GOLD if selected else Color("715537")
	_place(b, line, Rect2(5, y, w - 10, 1))
	var job := ServerRules.class_name_of(cid)
	if creating:
		_text(b, job, Rect2(0, y, w, info), 20, GOLD, true)
		return
	var step := info / 4.0
	_text(b, str(row.name), Rect2(6, y + 2, w - 12, step), 17 if small else 23, IVORY, true)
	_text(b, "%s   Lv.%d   %d转" % [job, row.level, row.rebirth], Rect2(0, y + step, w, step), 14 if small else 17, MUTED)
	_text(b, "战力   %s" % row.power, Rect2(0, y + step * 2, w, step), 16 if small else 20, GOLD)
	var stamp := int(row.deleteAt if row.deleteAt else row.lastPlayed)
	var last := "尚未登录"
	if stamp:
		last = ("删除于 " if row.deleteAt else "上次 ") + Time.get_datetime_string_from_unix_time(stamp + 60 * int(Time.get_time_zone_from_system().bias), true).substr(5, 11)
	_text(b, last, Rect2(0, y + step * 3 - 3, w, step), 13 if small else 15, Color.SALMON if row.deleteAt else MUTED)

func _pick(id: int) -> void:
	if mode == "create":
		profession = id
	else:
		slot = id
		mode = "select"
	_layout()

func _change(next: String) -> void:
	mode = next
	_layout()

func _back() -> void:
	if mode != "select":
		_change("select")
	else:
		GameApp.end_session()
		get_tree().reload_current_scene()

func _submit() -> void:
	if mode == "create":
		GameApp.characters(mode, {"name": field.text.strip_edges(), "slot": slot, "class": profession})
	else:
		GameApp.characters(mode, {"id": rows[slot].id, "password": field.text})
		field.clear()

func _restore() -> void:
	GameApp.characters("restore", {"id": rows[slot].id})

func _enter() -> void:
	GameApp.select_character(int(rows[slot].id))
