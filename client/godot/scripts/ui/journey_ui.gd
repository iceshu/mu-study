extends Control

signal travel(step: int)
const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const GOLD := Color("ffcf73")
const PAPER := Color("f6ebd5")
const DIM := Color("bca990")
const JADE := Color("92dfbb")
const HINTS := ["自动寻路至蜘蛛出没处", "在背包选择装备并穿戴", "在技能页学习非普通攻击技能", "打开战盟，了解成员与创建条件", "查看其他勇士出售的物品", "挑战万魔塔，击败首层守卫"]
var panel := Control.new()
var tabs: Array[Button] = []
var actions: Array[Button] = []
var daily := false

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	z_index = 24
	var shade := ColorRect.new()
	shade.color = MuTheme.PANEL_SHADE
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(shade)
	shade.gui_input.connect(func(event):
		if PanelSkin.outside_press(panel, event): queue_free())
	add_child(panel)
	panel.size = Vector2(792, 370)
	panel.draw.connect(_paint)
	var close := _button(734, 7, 44, "✕")
	MuTheme.apply_close_button(close)
	close.pressed.connect(queue_free)
	tabs.append(_button(20, 10, 132, "回归礼包"))
	tabs.append(_button(158, 10, 132, "新手引导"))
	for i in 2: tabs[i].pressed.connect(_select.bind(i == 0))
	for i in 7:
		var b := _button(0, 0, 88, "")
		b.pressed.connect(_act.bind(i))
		actions.append(b)
	resized.connect(_fit)
	_fit()
	GameApp.journey_changed.connect(_refresh)
	_select(int(GameApp.journey.get("day", 0)) > 0)
	GameApp.journey_action()

func _fit() -> void:
	var fit := minf(1.0, minf((size.x - 16) / panel.size.x, (size.y - 12) / panel.size.y))
	panel.scale = Vector2.ONE * fit
	panel.position = ((size - panel.size * fit) * 0.5).floor()

func _button(x: int, y: int, w: int, title: String) -> Button:
	var b := Button.new()
	panel.add_child(b)
	PanelSkin.chip(b)
	b.add_theme_font_override("font", MuTheme.body_font())
	b.add_theme_font_size_override("font_size", 16)
	b.text = title
	b.position = Vector2(x, y)
	b.size = Vector2(w, 44)
	return b

func _select(value: bool) -> void:
	daily = value
	_refresh()

func _refresh() -> void:
	var s := GameApp.journey
	var rows: Array = s.get("daily" if daily else "guide", [])
	PanelSkin.chip(tabs[0], daily)
	PanelSkin.chip(tabs[1], not daily)
	for i in actions.size():
		var b := actions[i]
		b.visible = i < rows.size()
		if not b.visible: continue
		var r: Dictionary = rows[i]
		b.position = Vector2(25 + i * 109, 284) if daily else Vector2(656, 66 + i * 48)
		b.size = Vector2(88 if daily else 106, 44)
		PanelSkin.chip(b, r.ready)
		b.disabled = r.claimed or (not r.ready and (daily or s.level < r.level))
		if r.claimed: b.text = "已领取"
		elif r.ready: b.text = "领取"
		elif daily: b.text = "已错过" if s.day > i + 1 else "未开放"
		elif b.disabled: b.text = "未解锁"
		else: b.text = "自动寻路" if i == 0 else "前往"
	panel.queue_redraw()

func _act(i: int) -> void:
	if actions[i].disabled: return
	if not daily and not GameApp.journey.guide[i].ready:
		queue_free()
		travel.emit(i)
	else:
		GameApp.journey_action("daily" if daily else "guide", i + 1)

func _text(x: int, y: int, value: String, color := PAPER, px := 16) -> void:
	panel.draw_string(MuTheme.body_font(), Vector2(x, y), value, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)

func _paint() -> void:
	PanelSkin.draw_window(panel, Rect2(Vector2.ZERO, panel.size))
	MuTheme.draw_gold_corners(panel, Rect2(Vector2(5, 5), panel.size - Vector2(10, 10)))
	var s := GameApp.journey
	if s.is_empty():
		_text(320, 190, "等待服务器同步", DIM)
		return
	var msg := str(s.get("msg", ""))
	if not daily:
		var count := 0
		for i in s.guide.size():
			var r: Dictionary = s.guide[i]
			if r.claimed: count += 1
			var y: int = 66 + i * 48
			_card(Rect2(19, y, 753, 44), r.ready)
			_text(31, y + 28, "Lv.%02d" % r.level, GOLD)
			_text(99, y + 28, r.name, JADE if r.claimed else PAPER, 17)
			_text(265, y + 28, HINTS[i], DIM, 15)
			_text(540, y + 28, "%d 金币" % r.gold, GOLD)
		_text(325, 39, msg if msg else "勇者之路   ·   已领取 %d / 6" % count, GOLD, 18)
		return
	_text(325, 39, msg if msg else ("欢迎归来，勇士！" if s.day else "回归活动未开启"), GOLD, 19)
	if s.day:
		_text(24, 97, "成长经验 +%d%%" % s.expPct, JADE, 23)
		_text(253, 95, "第 %d / 7 天     ·     自回归起每 24 小时更新，逾期不补领" % s.day, DIM)
	else:
		_text(24, 95, "离线满 %d 天后登录开启七日礼包，每 %d 天可开启一次。" % [s.offlineDays, s.cooldownDays], DIM)
	for i in s.daily.size():
		var r: Dictionary = s.daily[i]
		var x: int = 69 + i * 109
		_card(Rect2(x - 51, 120, 102, 224), i + 1 == s.day)
		_text(x - 31, 153, "第 %d 天" % (i + 1), GOLD if i + 1 == s.day else PAPER, 18)
		_coins(x, 208, 5 if i == 6 else 3)
		_text(x - 36, 257, "%d 金币" % r.gold, JADE if r.claimed else GOLD, 15)

func _card(rect: Rect2, active: bool) -> void:
	panel.draw_rect(rect, Color("392c19") if active else Color("201c18"))
	panel.draw_rect(rect, GOLD if active else Color("58432a"), false, 1)

func _coins(x: int, y: int, count: int) -> void:
	for i in count:
		panel.draw_set_transform(Vector2(x - 5, y + 12 - i * 6), 0, Vector2(1, 0.43))
		panel.draw_circle(Vector2(0, 9), 22, Color("aa621d"))
		panel.draw_circle(Vector2.ZERO, 22, GOLD)
		panel.draw_circle(Vector2.ZERO, 18, Color("e29a31"))
	panel.draw_set_transform(Vector2(x + 12, y), 0.25)
	panel.draw_circle(Vector2.ZERO, 20, Color("ffdc83"))
	panel.draw_circle(Vector2.ZERO, 17, Color("bc721a"))
	panel.draw_circle(Vector2.ZERO, 15, Color("edaa36"))
	panel.draw_colored_polygon(PackedVector2Array([Vector2(0,-12),Vector2(7,0),Vector2(0,12),Vector2(-7,0)]), Color("fff1ac"))
	panel.draw_set_transform(Vector2.ZERO)
