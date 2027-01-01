extends Control

const MuTheme = preload("res://scripts/ui/mu_theme.gd")
const DEFAULTS := ["副本入口集合！", "准备好了，出发！", "首领出现，需要支援！"]
const GUILD_DEFAULTS := ["战盟招募中，欢迎加入！", "组队副本还缺人！", "世界首领集合！"]
const GOLD := Color("ebc984")
const CENTER := Vector2(148, 164)
var channel := "party"
var tabs: Array[Button] = []
var phrases: Array[Button] = []
var editor := LineEdit.new()
var edit_slot := 0
var hint := Label.new()
var save := Button.new()

func _draw() -> void:
	draw_style_box(MuTheme._flat_box(Color("101218fa"), Color("b38a4f"), 2, 12), Rect2(Vector2.ZERO, size))
	draw_line(Vector2(296, 54), Vector2(296, 279), Color("6c5335"))
	draw_line(Vector2(20, 45), Vector2(542, 45), Color("6c5335"))
	for radius in [51, 55, 99, 116]:
		draw_arc(CENTER, radius, 0, TAU, 96, Color("826540"), 1.2, true)
	for i in 8:
		var direction := Vector2.UP.rotated(i * TAU / 8)
		draw_line(CENTER + direction * 56, CENTER + direction * 94, Color("806440"))
		draw_circle(CENTER + direction.rotated(PI / 8) * 116, 3, GOLD)

func _place(c: Control, caption: String, at: Vector2, extent: Vector2, font := 16) -> void:
	c.set("text", caption)
	c.position = at
	c.size = extent
	c.add_theme_font_size_override("font_size", font)
	c.add_theme_color_override("font_color", GOLD)
	if c is Button:
		c.focus_mode = FOCUS_NONE
		c.clip_text = true
		c.add_theme_stylebox_override("normal", MuTheme._flat_box(Color("222127"), Color("81643e"), 1, 7, 4, 2))
		for state in ["hover", "pressed"]:
			c.add_theme_stylebox_override(state, MuTheme._flat_box(Color("543819"), GOLD, 1, 7, 4, 2))
	elif c is Label:
		c.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		c.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(c)

func _ready() -> void:
	size = Vector2(600, 302)
	_place(Label.new(), "附 近 表 情", Vector2(20, 4), Vector2(256, 40), 19)
	_place(Label.new(), "快 捷 喊 话", Vector2(316, 4), Vector2(216, 40), 19)
	var close := Button.new()
	_place(close, "✕", Vector2(548, 6), Vector2(44, 44))
	close.pressed.connect(hide)
	_place(Label.new(), "头顶气泡\n附近可见", CENTER - Vector2(40, 30), Vector2(80, 60), 15)
	for i in 8:
		var b := Button.new()
		var pos := CENTER + Vector2.UP.rotated(i * TAU / 8) * Vector2(109, 96)
		_place(b, GameApp.emotes[i], pos - Vector2(36, 22), Vector2(72, 44))
		b.pressed.connect(_send.bind("emote", b))
	for i in 2:
		var tab := Button.new()
		_place(tab, ["队伍", "战盟"][i], Vector2(316 + i * 136, 58), Vector2(128, 44))
		tab.pressed.connect(_select.bind(["party", "guild"][i]))
		tabs.append(tab)
	for i in 3:
		var line := Button.new()
		_place(line, "", Vector2(316, 110 + i * 51), Vector2(204, 44))
		line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		line.pressed.connect(_send.bind("", line))
		phrases.append(line)
		var edit := Button.new()
		_place(edit, "编辑", Vector2(528, 110 + i * 51), Vector2(52, 44))
		edit.pressed.connect(_edit.bind(i))
	_place(hint, "", Vector2(303, 260), Vector2(286, 34), 14)
	_place(editor, "", Vector2.ZERO, Vector2(204, 44))
	editor.max_length = 24
	editor.text_changed.connect(func(s): hint.text = "%d / 24 字   ·   切换频道取消" % s.length())
	editor.text_submitted.connect(func(_s): _save())
	_place(save, "保存", Vector2.ZERO, Vector2(52, 44), 15)
	save.pressed.connect(_save)
	GameApp.phrase_saved.connect(_saved)
	_select("party")

func _select(ch: String) -> void:
	channel = ch
	for i in 2:
		var active := (i == 0) == (ch == "party")
		tabs[i].add_theme_stylebox_override("normal", MuTheme._flat_box(Color("633f19") if active else Color("18191e"), GOLD if active else Color("574a39")))
	var defaults := GUILD_DEFAULTS if ch == "guild" else DEFAULTS
	for i in 3:
		phrases[i].text = GameApp.quick_phrases[i] if GameApp.quick_phrases[i] else defaults[i]
		phrases[i].tooltip_text = phrases[i].text
	editor.hide()
	save.hide()
	hint.text = "点击发送  ·  自定义短语在两频道共用"

func _edit(i: int) -> void:
	edit_slot = i + 1
	editor.position = phrases[i].position
	editor.text = phrases[i].text
	editor.show()
	editor.grab_focus()
	editor.select_all()
	save.position = editor.position + Vector2(212, 0)
	save.show()
	hint.text = "最多 24 字   ·   切换频道取消"

func _save() -> void:
	var text := editor.text.strip_edges()
	if text.is_empty():
		hint.text = "请输入快捷语"
	elif GameApp.save_phrase(edit_slot, text):
		hint.text = "已提交保存请求"

func _saved(slot: int, text: String) -> void:
	phrases[slot - 1].text = text
	phrases[slot - 1].tooltip_text = text
	if edit_slot == slot:
		editor.hide()
		save.hide()
		hint.text = "快捷语已保存"

func _send(ch: String, b: Button) -> void:
	if ch.is_empty():
		ch = channel
	if ch == "party" and GameApp.party_members.is_empty():
		hint.text = "请先加入队伍"
		return
	if ch == "guild" and GameApp.guild_id <= 0:
		hint.text = "请先加入战盟"
		return
	if GameApp.request_chat(ch, b.text):
		hide()
