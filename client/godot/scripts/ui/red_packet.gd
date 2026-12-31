extends CanvasLayer

const MU = preload("res://scripts/ui/mu_theme.gd")
const GOLD := Color("ffda88")
const MUTED := Color("c2ad8f")
var frame := Panel.new()
var notice: Label
var action: Button
var packet_id := 0
var channel := "world"
var amount: LineEdit
var shares: LineEdit
var rules: Label
var scope: Button
var season: Button

func _ready() -> void:
	layer = 80
	hide()
	var shade := ColorRect.new()
	shade.color = Color("050406bf")
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.add_child(frame)
	frame.add_theme_stylebox_override("panel", MU._flat_box(Color("14110f"), Color("b38a47"), 2, 10, 0, 0))
	frame.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	frame.offset_left = -292
	frame.offset_right = 292
	frame.offset_top = -164
	frame.offset_bottom = 164
	GameApp.packet_result.connect(_response)

func _label(text: String, rect: Rect2, font := 16, color := GOLD) -> Label:
	var l := Label.new()
	frame.add_child(l)
	l.position = rect.position
	l.size = rect.size
	l.text = text
	l.clip_text = true
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", MU.body_font())
	l.add_theme_font_size_override("font_size", font)
	l.add_theme_color_override("font_color", color)
	return l

func _button(text: String, rect: Rect2, callback: Callable, primary := false) -> Button:
	var b := Button.new()
	frame.add_child(b)
	b.text = text
	b.position = rect.position
	b.size = rect.size
	b.add_theme_font_size_override("font_size", 16)
	b.add_theme_color_override("font_color", GOLD)
	b.add_theme_stylebox_override("normal", MU._flat_box(Color("87241b" if primary else "302419"), Color("c79448"), 1, 5, 4, 2))
	b.pressed.connect(callback)
	return b

func _base(title: String) -> void:
	for child in frame.get_children():
		frame.remove_child(child)
		child.queue_free()
	show()
	var envelope := Panel.new()
	frame.add_child(envelope)
	envelope.position = Vector2(18, 18)
	envelope.size = Vector2(194, 292)
	envelope.add_theme_stylebox_override("panel", MU._flat_box(Color("661812"), Color("de9f50"), 1, 8, 0, 0))
	envelope.draw.connect(func():
		var flap := PackedVector2Array([Vector2(2, 3),Vector2(192,3),Vector2(192,74),Vector2(97,116),Vector2(2,74)])
		envelope.draw_colored_polygon(flap, Color("982820"))
		envelope.draw_polyline(flap.slice(2), GOLD, 2, true)
		envelope.draw_circle(Vector2(97,107), 32, GOLD)
		envelope.draw_arc(Vector2(97,107), 27, 0, TAU, 64, Color("9e5922"), 2, true))
	_label("福", Rect2(80,96,70,56), 32, Color("7b2017"))
	_label("◆   拼 手 气   ◆", Rect2(24,36,182,38), 17)
	_label(title, Rect2(225,17,285,40), 21)
	_button("×", Rect2(524,15,44,40), hide)
	notice = _label("", Rect2(220,218,356,32), 14, Color("ffbd90"))

func _field(y: int, value: String) -> LineEdit:
	var field := LineEdit.new()
	frame.add_child(field)
	field.position = Vector2(334,y)
	field.size = Vector2(212,42)
	field.max_length = 9
	field.text = value
	field.alignment = HORIZONTAL_ALIGNMENT_CENTER
	field.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	field.add_theme_stylebox_override("normal", MU._flat_box(Color("080706"),Color("715733")))
	return field

func compose(ch: String) -> void:
	packet_id = 0
	channel = ch
	_base("发红包")
	_label("恭 喜 发 财", Rect2(23,176,184,44), 23)
	_label("到期余款由邮件退回", Rect2(22,213,186,32), 14)
	season = _button("赛季榜", Rect2(42,252,146,44), _open_season)
	_label("发送至", Rect2(228,65,98,42), 16, MUTED)
	scope = _button("", Rect2(334,65,212,42), _toggle)
	_scope_text()
	_label("总金币", Rect2(228,118,98,42), 16, MUTED)
	_label("红包份数", Rect2(228,171,98,42), 16, MUTED)
	amount = _field(118,"1000")
	shares = _field(171,"5")
	rules = notice
	action = _button("封入金币  ·  发送", Rect2(249,255,298,48), _send, true)
	GameApp.send_packet({"action":"rules"})

func _open_season() -> void:
	var board = preload("res://scripts/ui/countseason_ui.gd").new()
	board.kind = board.Kind.PACKET
	frame.hide()
	board.tree_exited.connect(frame.show)
	add_child(board)

func _scope_text() -> void:
	scope.text = "世界  ⇄" if channel == "world" else "战盟  ⇄"

func _toggle() -> void:
	channel = "guild" if channel == "world" else "world"
	_scope_text()

func _send() -> void:
	if not amount.text.is_valid_int() or not shares.text.is_valid_int() or int(shares.text) < 1 or int(amount.text) < int(shares.text):
		notice.text = "每份至少 1 金币"
		return
	action.disabled = GameApp.send_packet({"action":"send", "channel":channel, "total":int(amount.text), "count":int(shares.text)})

func inspect_packet(id: int) -> void:
	packet_id = id
	_base("红包详情")
	notice.text = "正在读取…"
	action = _button("刷新", Rect2(249,255,298,48), _query)
	_query()

func _query() -> void:
	GameApp.send_packet({"action":"info", "id":packet_id})

func _response(reply: Dictionary) -> void:
	if not visible or int(reply.get("id",0)) != packet_id: return
	if reply.has("rules"):
		var r: Dictionary = reply.rules
		rules.text = "Lv.%d  ·  最多%d份  ·  每日发%d / 领%d  ·  %d分钟" % [r.MinLevel,r.MaxCount,r.DailySend,r.DailyClaim,r.Minutes]
		return
	action.disabled = false
	if not reply.has("packet"):
		notice.text = str(reply.get("msg", "操作失败"))
		if reply.get("action") == "claim":
			action.text = "刷新记录"
			action.pressed.disconnect(_claim)
			action.pressed.connect(_query)
		return
	var p: Dictionary = reply.packet
	packet_id = int(p.id)
	_base("领取记录   %d / %d" % [p.claims.size(),p.count])
	_label(p.sender, Rect2(25,165,180,36), 17)
	_label("%d 金币" % p.total, Rect2(25,204,180,46), 24)
	_label("已抢完" if p.claims.size() == int(p.count) else ("已到期" if p.closed else "好运进行中"), Rect2(25,254,180,35), 15)
	var scroll := ScrollContainer.new()
	frame.add_child(scroll)
	scroll.position = Vector2(235,66)
	scroll.size = Vector2(322,149)
	var list := VBoxContainer.new()
	scroll.add_child(list)
	var mine := 0
	for i in p.claims.size():
		var c: Dictionary = p.claims[i]
		var king: bool = i+1 == int(p.king)
		var line := HBoxContainer.new()
		list.add_child(line)
		for part in [str(c.name), "手气王" if king else "", "+%d" % c.gold]:
			var label := Label.new()
			label.clip_text = true
			label.custom_minimum_size = Vector2([148,60,86][line.get_child_count()], 31)
			label.text = part
			if line.get_child_count() == 2: label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			label.add_theme_color_override("font_color", GOLD if king else MUTED)
			line.add_child(label)
		if c.mine: mine = int(c.gold)
	if p.claims.is_empty(): _label("尚无人领取", Rect2(240,116,310,40),16,MUTED)
	notice.text = "你已领取  %d 金币" % mine if mine else ("红包已结束" if p.closed else "每人可领取一次")
	if mine or p.closed:
		action = _button("刷新记录", Rect2(249,255,298,48), _query)
	else:
		action = _button("拆 红 包", Rect2(249,255,298,48), _claim, true)

func _claim() -> void:
	action.disabled = GameApp.send_packet({"action":"claim","id":packet_id})
