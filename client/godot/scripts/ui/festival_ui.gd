extends Control

const Mu = preload("res://scripts/ui/mu_theme.gd")
const Style = preload("res://scripts/ui/hud_panel_style.gd")
const DESIGN := Vector2(800, 368)
var panel := Control.new()
var boost: Label
var last_second := -1

func _ready() -> void:
	name = "FestivalUI"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	panel.size = DESIGN
	panel.draw.connect(_paint)
	add_child(panel)
	resized.connect(_fit)
	GameApp.daily_changed.connect(refresh)
	_fit()
	refresh()

func _fit() -> void:
	var factor := minf(1.38, minf((size.x - 16) / DESIGN.x, (size.y - 16) / DESIGN.y))
	panel.scale = Vector2.ONE * factor
	panel.position = (size - DESIGN * factor) / 2

func _paint() -> void:
	Mu.draw_panel(panel, Rect2(Vector2.ZERO, DESIGN))
	Mu.draw_title(panel, Vector2(26, 34), "连登日历", 130, 23)
	panel.draw_rect(Rect2(16, 51, 768, 187), Color("101928ed"))
	var v: Dictionary = GameApp.daily_state.get("festival", {})
	for i in v.get("gold", []).size():
		var tint := Mu.TEXT_GOLD if i + 1 == v.day else Mu.TEXT_MUTED
		panel.draw_rect(Rect2(24 + i * 108, 60, 102, 82), Color(tint, 0.14))
		panel.draw_rect(Rect2(24 + i * 108, 60, 102, 3), tint)

func _text(value: String, x: int, y: int, width: int, tint: Color, px := 15) -> Label:
	var label := Label.new()
	label.text = value
	label.position = Vector2(x, y)
	label.size = Vector2(width, 24)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", px)
	label.add_theme_color_override("font_color", tint)
	panel.add_child(label)
	return label

func _button(key: String, value: String, rect: Rect2, enabled: bool, action: Callable) -> void:
	var b := Button.new()
	b.name = key
	b.text = value
	Style.chip(b, enabled)
	b.add_theme_font_size_override("font_size", 15)
	b.disabled = not enabled
	b.position = rect.position
	b.size = rect.size
	b.pressed.connect(func():
		b.disabled = true
		action.call())
	panel.add_child(b)

func refresh() -> void:
	for child in panel.get_children():
		panel.remove_child(child)
		child.queue_free()
	panel.queue_redraw()
	boost = null
	_button("Close", "✕", Rect2(744, 5, 44, 44), true, queue_free)
	var v: Dictionary = GameApp.daily_state.get("festival", {})
	if v.is_empty(): return
	_text("连续登录 %d 天" % v.days, 162, 16, 174, Mu.TEXT_GOLD, 18)
	_text("北京零点刷新 · 断登重置 · 漏领不补", 340, 16, 382, Mu.TEXT_MAIN)
	for i in range(v.gold.size()):
		var x := 24 + i * 108
		var today := i + 1 == int(v.day)
		var tomorrow: bool = i == int(v.day) % v.gold.size()
		var caption := "今天" if today else ("明天" if tomorrow else "第 %d 天" % (i + 1))
		_text(caption, x, 64, 102, Mu.TEXT_GOLD if today else Mu.TEXT_SUB, 16)
		_text("金币 %d" % v.gold[i], x, 90, 102, Mu.TEXT_MAIN)
		if v.open:
			_text("花灯 +%d" % v.lanterns[i], x, 114, 102, Mu.TEXT_GOLD)
	_button("Login", "今日已领" if v.claimed else "领取今日奖励", Rect2(24, 151, 162, 46), not v.claimed, GameApp.claim_daily.bind("login", int(v.day)))
	boost = _text("", 194, 162, 580, Mu.TEXT_OK, 16)
	boost.name = "Boost"
	last_second = -1
	_process(0)
	_text("%s · 花灯 %d" % [v.name, v.balance], 20, 207, 234, Mu.TEXT_GOLD, 17)
	_text("%s 至 %s 零点 · 仅活动期发灯" % [v.start, v.end], 253, 207, 520, Mu.TEXT_MAIN)
	for i in range(v.offers.size()):
		var o: Dictionary = v.offers[i]
		var x := 26 + i * 252
		_text("%s ×%d  ·  剩 %d" % [o.name, o.count, o.left], x, 247, 240, Mu.TEXT_MAIN, 16)
		var available: bool = v.open and o.left > 0 and v.balance >= o.cost
		var status := "兑换"
		if not v.open: status = "未开放"
		elif o.left <= 0: status = "售罄"
		elif v.balance < o.cost: status = "花灯不足"
		_button("Offer%d" % o.id, "%d 花灯 · %s" % [o.cost, status], Rect2(x, 281, 240, 52), available, GameApp.claim_daily.bind("festival", int(o.id), int(o.bought)))

func _process(_delta: float) -> void:
	if not boost: return
	var seconds := maxi(0, ceili((GameApp.boost_end_ms - Time.get_ticks_msec()) / 1000.0))
	if seconds == last_second: return
	last_second = seconds
	var v: Dictionary = GameApp.daily_state.festival
	if seconds > 0:
		boost.text = "回归打怪经验 +%d%%   ·   剩余 %02d:%02d:%02d" % [v.expPct, seconds / 3600, seconds / 60 % 60, seconds % 60]
	elif v.offlineDays > 0:
		boost.text = "回归加成未激活 · 离线满 %d 天再登录 · 冷却 %d 天" % [v.offlineDays, v.cooldownDays]
