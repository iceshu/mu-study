extends Control

const MU = preload("res://scripts/ui/mu_theme.gd")
const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const DESIGN := Vector2(792, 368)
const PAGE := 8
var panel := Control.new()
var buttons: Array[Button] = []
var prev: Button
var next: Button
var rows: Array = []
var page := 0
var best := 0
var busy := true
var message := ""

func _ready() -> void:
	name = "FirstUI"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(panel)
	panel.size = DESIGN
	panel.draw.connect(_paint)
	resized.connect(_fit)
	_fit()
	var close := _button("✕", Vector2(733, 6), 44)
	MU.apply_close_button(close)
	close.pressed.connect(queue_free)
	prev = _button("上一页", Vector2(583, 312), 90)
	next = _button("下一页", Vector2(684, 312), 90)
	prev.pressed.connect(_page.bind(-1))
	next.pressed.connect(_page.bind(1))
	for i in PAGE:
		var b := _button("", _origin(i) + Vector2(273, 7), 94)
		b.pressed.connect(_claim.bind(i))
		buttons.append(b)
	GameApp.sweep_changed.connect(_reply)
	_refresh()
	GameApp.sweep_action("info")

func _fit() -> void:
	var factor := minf(1.5, minf((size.x - 16) / DESIGN.x, (size.y - 16) / DESIGN.y))
	panel.scale = Vector2.ONE * factor
	panel.position = (size - DESIGN * factor) * 0.5

func _origin(i: int) -> Vector2:
	return Vector2(16 + 385 * (i >> 2), 59 + 63 * (i % 4))

func _button(caption: String, pos: Vector2, width: int) -> Button:
	var b := Button.new()
	panel.add_child(b)
	PanelSkin.chip(b, true)
	b.add_theme_font_override("font", MU.body_font())
	b.add_theme_font_size_override("font_size", 17)
	b.text = caption
	b.position = pos
	b.size = Vector2(width, 44)
	return b

func _page(delta: int) -> void:
	page += delta
	_refresh()

func _claim(i: int) -> void:
	if busy or buttons[i].disabled: return
	busy = true
	_refresh()
	GameApp.sweep_action("first", "", 0, int(rows[page * PAGE + i].id))

func _reply(data: Dictionary) -> void:
	busy = false
	rows = data.get("first", [])
	best = int(data.get("best", 0))
	message = str(data.get("msg", ""))
	_refresh()

func _refresh() -> void:
	page = clampi(page, 0, maxi(0, ceili(float(rows.size()) / PAGE) - 1))
	prev.visible = rows.size() > PAGE
	next.visible = prev.visible
	prev.disabled = busy or page == 0
	next.disabled = busy or (page + 1) * PAGE >= rows.size()
	for i in PAGE:
		var b := buttons[i]
		var idx := page * PAGE + i
		b.visible = idx < rows.size()
		if not b.visible: continue
		var r: Dictionary = rows[idx]
		b.disabled = busy or r.claimed or not r.clear
		b.text = "已领取" if r.claimed else ("领取" if r.clear else "未通关")
	panel.queue_redraw()

func _text(pos: Vector2, text: String, px: int, color: Color, title := false) -> void:
	panel.draw_string(MU.title_font() if title else MU.body_font(), pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)

func _paint() -> void:
	var rect := Rect2(Vector2.ZERO, DESIGN)
	PanelSkin.draw_window(panel, rect)
	MU.draw_gold_corners(panel, rect.grow(-4), 20)
	_text(Vector2(24, 39), "首通奖励", 26, MU.GOLD_HI, true)
	_text(Vector2(174, 36), "每项限领一次", 16, MU.TEXT_SUB)
	_text(Vector2(409, 36), "万魔塔最高   %d 层" % best, 17, MU.GOLD_HI)
	var count := rows.filter(func(r): return r.claimed).size()
	_text(Vector2(603, 36), "已领  %d / %d" % [count, rows.size()], 16, MU.TEXT_SUB)
	for i in mini(PAGE, rows.size() - page * PAGE):
		var r: Dictionary = rows[page * PAGE + i]
		var pos := _origin(i)
		var ready: bool = r.clear and not r.claimed
		var card := Rect2(pos, Vector2(375, 58))
		panel.draw_rect(card, Color("392915") if ready else Color("201c19"))
		panel.draw_rect(card, MU.GOLD_DIM if ready else Color("493a29"), false)
		var label: String = str(r.name) + ("  ·  第 %d 层" % r.floor if r.floor > 0 else "")
		_text(pos + Vector2(14, 24), label, 19, MU.GOLD_HI if ready else MU.TEXT_MAIN, true)
		_text(pos + Vector2(14, 47), "金币 +%d     经验 +%d" % [r.gold, r.exp], 16, MU.TEXT_MAIN if ready else MU.TEXT_SUB)
	var hint := "暂无首通奖励" if rows.is_empty() else "通关后手动领取，奖励不会每日重置。"
	_text(Vector2(25, 342), "正在同步…" if busy else (message if message else hint), 16, MU.GOLD_HI if message else MU.TEXT_SUB)
