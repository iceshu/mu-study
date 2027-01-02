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
var favorite_path := "user://emote_favorites.cfg"
var favorites: Array[String] = []
var spokes: Array[Button] = []
var shortcuts: Array[Button] = []
var manage := Button.new()
var center_hint := Label.new()
var cooldown := Label.new()
var managing := false
var heading := Label.new()
var recharge := ProgressBar.new()
var cooling := false

func _load_favorites() -> void:
	var config := ConfigFile.new()
	if config.load(favorite_path) != OK:
		return
	var stored = config.get_value("wheel", "favorites", [])
	if stored is Array:
		for value in stored:
			if value in GameApp.emotes and value not in favorites and favorites.size() < 3:
				favorites.append(value)

func _refresh_favorites() -> void:
	manage.text = "完成" if managing else "收藏"
	heading.text = "附近表情   ·   收藏 %d/3" % favorites.size()
	center_hint.text = "底栏直发\n附近可见" if not favorites.is_empty() else "点按发送\n附近可见"
	if managing:
		center_hint.text = "收藏已满\n点底栏移除" if favorites.size() == 3 else "点选收藏\n再点移除"
	for b in spokes:
		var slot := favorites.find(b.text)
		var pinned := slot >= 0
		b.get_node("Slot").text = str(slot + 1) if pinned else ""
		b.tooltip_text = ("移出收藏" if pinned else "加入收藏") if managing else "发送附近表情"
		b.add_theme_stylebox_override("normal", MuTheme._flat_box(Color("52391d") if pinned else Color("222127"), GOLD if pinned else Color("81643e"), 1, 7, 4, 2))
	for i in shortcuts.size():
		var filled := i < favorites.size()
		var shortcut := shortcuts[i]
		shortcut.text = favorites[i] if filled else ("待选" if managing else "+收藏")
		shortcut.tooltip_text = ("点按移除" if managing else "一键发送到附近") if filled else "从轮盘选择表情"
		shortcut.get_node("Slot").text = str(i + 1) if filled else ""
	_update_send_buttons()

func _update_send_buttons() -> void:
	for line in phrases:
		line.disabled = cooling
	for b in spokes:
		b.disabled = cooling and not managing
	for i in shortcuts.size():
		var filled := i < favorites.size()
		shortcuts[i].disabled = not filled if managing else filled and cooling

func _manage(value: bool) -> void:
	managing = value
	_refresh_favorites()

func _shortcut(i: int) -> void:
	if i < favorites.size():
		_emote(shortcuts[i])
	else:
		_manage(true)

func _emote(b: Button) -> void:
	if not managing:
		_send("emote", b)
		return
	if favorites.has(b.text):
		favorites.erase(b.text)
	elif favorites.size() < 3:
		favorites.append(b.text)
	else:
		center_hint.text = "收藏已满\n先移除一个"
		return
	_refresh_favorites()
	var config := ConfigFile.new()
	config.set_value("wheel", "favorites", favorites)
	if config.save(favorite_path) != OK:
		center_hint.text = "保存失败\n仅本次有效"

func _remaining_ms() -> int:
	var last := GameApp._chat_last_sent_ms
	return maxi(0, last + GameApp.CHAT_MIN_INTERVAL_MS - Time.get_ticks_msec()) if last > 0 else 0

func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		return
	var left := _remaining_ms()
	if cooling != (left > 0):
		cooling = left > 0
		_update_send_buttons()
	recharge.value = GameApp.CHAT_MIN_INTERVAL_MS - left
	cooldown.text = "表情与喊话共用  ·  %.1f 秒后可用" % (ceilf(left / 100.0) / 10.0) if left else "可发送  ·  表情与喊话共用 %.1f 秒冷却" % (GameApp.CHAT_MIN_INTERVAL_MS / 1000.0)
	cooldown.modulate = Color("ffb36e") if left else Color("93dfc0")

func _draw() -> void:
	draw_style_box(MuTheme._flat_box(Color("101218fa"), Color("b38a4f"), 2, 12), Rect2(Vector2.ZERO, size))
	draw_line(Vector2(296, 54), Vector2(296, 279), Color("6c5335"))
	draw_line(Vector2(16, 294), Vector2(584, 294), Color("6c5335"))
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
		c.add_theme_stylebox_override("disabled", MuTheme._flat_box(Color("191920"), Color("514538"), 1, 7, 4, 2))
		c.add_theme_stylebox_override("normal", MuTheme._flat_box(Color("222127"), Color("81643e"), 1, 7, 4, 2))
		for state in ["hover", "pressed"]:
			c.add_theme_stylebox_override(state, MuTheme._flat_box(Color("543819"), GOLD, 1, 7, 4, 2))
	elif c is Label:
		c.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		c.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(c)

func _add_slot_number(button: Button) -> void:
	var number := Label.new()
	number.name = "Slot"
	number.mouse_filter = MOUSE_FILTER_IGNORE
	number.position = Vector2(5, 1)
	number.add_theme_font_size_override("font_size", 12)
	number.add_theme_color_override("font_color", GOLD)
	button.add_child(number)

func _ready() -> void:
	size = Vector2(600, 356)
	_load_favorites()
	_place(heading, "", Vector2(20, 4), Vector2(256, 40), 19)
	_place(Label.new(), "快 捷 喊 话", Vector2(316, 4), Vector2(216, 40), 19)
	var close := Button.new()
	_place(close, "✕", Vector2(548, 6), Vector2(44, 44))
	close.pressed.connect(hide)
	_place(center_hint, "", CENTER - Vector2(45, 30), Vector2(90, 60), 15)
	_place(manage, "收藏", Vector2(12, 302), Vector2(60, 44))
	manage.pressed.connect(func(): _manage(not managing))
	for i in 3:
		var shortcut := Button.new()
		_place(shortcut, "+", Vector2(78 + i * 72, 302), Vector2(66, 44))
		_add_slot_number(shortcut)
		shortcut.pressed.connect(_shortcut.bind(i))
		shortcuts.append(shortcut)
	_place(cooldown, "", Vector2(302, 299), Vector2(286, 34), 14)
	recharge.position = Vector2(316, 337)
	recharge.size = Vector2(264, 5)
	recharge.max_value = GameApp.CHAT_MIN_INTERVAL_MS
	recharge.show_percentage = false
	recharge.add_theme_stylebox_override("background", MuTheme._flat_box(Color("393238"), Color.TRANSPARENT, 0, 2, 0, 0))
	recharge.add_theme_stylebox_override("fill", MuTheme._flat_box(Color("93dfc0"), Color.TRANSPARENT, 0, 2, 0, 0))
	add_child(recharge)
	cooldown.add_theme_color_override("font_color", Color.WHITE)
	for i in 8:
		var b := Button.new()
		var pos := CENTER + Vector2.UP.rotated(i * TAU / 8) * Vector2(109, 96)
		_place(b, GameApp.emotes[i], pos - Vector2(36, 22), Vector2(72, 44))
		_add_slot_number(b)
		spokes.append(b)
		b.pressed.connect(_emote.bind(b))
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
	_manage(false)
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
	elif _remaining_ms() > 0:
		hint.text = "冷却结束后请再点保存"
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
	if _remaining_ms() > 0:
		return
	if GameApp.request_chat(ch, b.text):
		hide()
