extends Control

const MU = preload("res://scripts/ui/mu_theme.gd")
const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const GOLD := Color("f3cf82")
const FAINT := Color("b8a589")
var entries: Array = []
var index := 0
var message := ""
var panel: Rect2
var newer: Button
var older: Button
var close: Button
var resume: Button
# Short sessions are estimates; never treat a zero-second sample as a minute.
func _rate(total: int, seconds: int) -> String:
	if seconds <= 0:
		return "—"
	var rate := 60.0 * total / seconds
	if rate > 0 and rate < 0.1:
		return "<0.1"
	return "%.1f" % rate

func _ready() -> void:
	z_index = 40
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	newer = _button("较新", func(): _page(index - 1))
	older = _button("较早", func(): _page(index + 1))
	close = _button("关闭", queue_free)
	resume = _button("原地继续挂机", func():
		if get_parent().resume_afk(): queue_free())
	resume.size.x = 136
	resized.connect(_fit)
	_fit()

func _button(text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.size = Vector2(82, 44)
	b.add_theme_font_override("font", MU.body_font())
	PanelSkin.chip(b, text == "原地继续挂机")
	b.pressed.connect(action)
	add_child(b)
	return b

func _fit() -> void:
	var width := minf(size.x - 24, 560)
	var height := 340.0 if size.y >= 420.0 else 332.0
	panel = Rect2(floor((size.x - width) / 2), floor((size.y - height) / 2), width, height)
	newer.position = panel.position + Vector2(20, height - 61)
	older.position = panel.position + Vector2(110, height - 61)
	resume.position = panel.end - Vector2(246, 61)
	close.position = panel.end - Vector2(102, 61)
	queue_redraw()

func present(state: Dictionary) -> void:
	entries = state.get("history", [])
	message = state.get("msg", "暂无挂机记录")
	_page(0)

func _page(i: int) -> void:
	index = i
	newer.disabled = i == 0
	older.disabled = i + 1 >= entries.size()
	queue_redraw()

func _text(value: String, x: float, y: float, width: float, px: int, tint: Color, title := false) -> void:
	draw_string(MU.title_font() if title else MU.body_font(), panel.position + Vector2(x, y), value, HORIZONTAL_ALIGNMENT_CENTER, width, px, tint)

func _metric(label: String, value: int, x: float, y: float, width: float, accent: Color, seconds: int) -> void:
	var box := Rect2(panel.position + Vector2(x + 4, y), Vector2(width - 8, 88))
	draw_style_box(MU._flat_box(Color("251f18"), Color("54412b"), 1, 4), box)
	_text(label, x, y + 23, width, 14, FAINT)
	_text(str(value), x, y + 53, width, 24, accent)
	_text("每分钟  " + _rate(value, seconds), x, y + 76, width, 14, MU.TEXT_MAIN)

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("08080cb5"))
	PanelSkin.draw_window(self, panel)
	MU.draw_gold_corners(self, panel.grow(-5), 22)
	var w := panel.size.x
	_text("挂机收益报告", 0, 38, w, 24, GOLD, true)
	if entries.is_empty():
		_text(message, 0, 160, w, 18, FAINT)
		return
	var row: Dictionary = entries[index]
	var secs := int(row.seconds)
	var stamp := Time.get_datetime_string_from_unix_time(int(row.end) + 8 * 3600, true)
	var elapsed := "%02d:%02d:%02d" % [secs / 3600, secs / 60 % 60, secs % 60]
	var sample := "时长不足" if secs <= 0 else ("短时估算" if secs < 60 else "每分钟均值")
	_text("结束  %s   ·   时长  %s   ·   %s" % [stamp, elapsed, sample], 0, 69, w, 15, FAINT)
	var inner := w - 32
	_metric("获得经验", int(row.xp), 16, 82, inner / 2, Color("98dfcd"), secs)
	_metric("拾取金币", int(row.gold), 16 + inner / 2, 82, inner / 2, GOLD, secs)
	_metric("拾取物品", int(row.drops), 16, 177, inner / 3, MU.TEXT_MAIN, secs)
	_metric("击杀怪物", int(row.kills), 16 + inner / 3, 177, inner / 3, MU.TEXT_MAIN, secs)
	_metric("死亡次数", int(row.deaths), 16 + inner * 2 / 3, 177, inner / 3, Color("f09d89"), secs)
	_text("%d / %d" % [index + 1, entries.size()], 194, panel.size.y - 26, w - 440, 15, FAINT)
