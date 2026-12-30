extends Control

signal request(day: String, action: String)
const PanelSkin =  preload("res://scripts/ui/hud_panel_style.gd")
const GOLD = Color("efc674")
var heading: Label
var reward: Label
var note: Label
var button := Button.new()
var day := ""
var action := ""

func _ready() -> void:
	heading = _line(22, GOLD)
	reward = _line(19, Color("ffeac1"))
	note = _line(15, Color("c7b597"))
	add_child(button)
	PanelSkin.chip(button, true)
	button.pressed.connect(func():
		if not button.disabled:
			request.emit(day, action)
	)
	resized.connect(_layout)
	_layout()

func _line(font_size: int, tint: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", tint)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(label)
	return label

func _layout() -> void:
	var gap := clampf((size.y - 184) / 4, 3, 22)
	var y := size.y / 2 - 92 - gap * 2
	for line in [heading, reward, note]:
		y += gap + (44 if line == heading else 32)
		line.position = Vector2(0, y)
		line.size = Vector2(size.x, 32)
		line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	button.position = Vector2(size.x / 2 - 95, y + 32 + gap)
	button.size = Vector2(190, 44)
	queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("120f0b"))
	draw_rect(Rect2(Vector2.ZERO, size).grow(-3), Color("705334"), false)
	var c := Vector2(size.x / 2, heading.position.y - 23 - clampf((size.y - 184) / 4, 3, 22))
	for side in [-1, 1]:
		draw_line(c + Vector2(side * 34, 0), c + Vector2(side * 147, 0), Color("916632"), 1.5)
		var p := c + Vector2(side * 34, 0)
		draw_colored_polygon([p + Vector2(-5,0), p + Vector2(0,-4), p + Vector2(5,0), p + Vector2(0,4)], GOLD)
	draw_set_transform(c)
	draw_colored_polygon([Vector2(-17,-17),Vector2(17,-17),Vector2(12,-3),Vector2(0,5),Vector2(-12,-3)], GOLD)
	draw_colored_polygon([Vector2(-12,-13),Vector2(12,-13),Vector2(9,-5),Vector2(0,1),Vector2(-9,-5)], Color("933623"))
	draw_line(Vector2(0,3), Vector2(0,15), GOLD, 4)
	draw_line(Vector2(-11,16), Vector2(11,16), GOLD, 3)

func render(tab: String, data: Dictionary) -> void:
	visible = tab == "feast"
	button.disabled = true
	if not visible:
		return
	var info: Dictionary = data.get("feast", {})
	var me: Dictionary = {}
	for row in data.get("members", []):
		if int(row.get("accountId", 0)) == GameApp.my_account_id:
			me = row
	day = str(info.get("day", ""))
	heading.text = "战盟宴会"
	note.text = "每日一次 · 礼金寄至邮箱 · 加成至北京时间零点"
	if day.is_empty() or me.is_empty():
		reward.text = "暂无宴会信息"
		button.text = "请刷新"
		return
	var opened := bool(info.get("open", false))
	var leader := int(data.get("leaderId", 0)) == GameApp.my_account_id
	heading.text += "  ·  " + ("盛宴已开" if opened else "静候开席")
	reward.text = "经验 +%d%%     |     礼金 %d 金币" % [info.exp, info.gold]
	action = "join" if opened else "open"
	if not opened and leader:
		button.text = "开启宴会"
	elif bool(me.get("feasted", false)):
		button.text = "今日已赴宴"
		return
	elif opened:
		button.text = "入席赴宴"
	else:
		button.text = "等待盟主开宴"
		return
	button.disabled = false
