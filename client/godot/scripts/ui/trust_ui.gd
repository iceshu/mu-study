extends Control

const MU = preload("res://scripts/ui/mu_theme.gd")
const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const Board = preload("res://scripts/ui/countseason_ui.gd")
const DESIGN := Vector2(792, 368)
const TITLES := ["日常讨伐", "竞技场训练", "万魔塔扫荡"]
var panel := Control.new()
var buttons: Array[Button] = []
var save: Button
var state := {}
var mask := 0
var busy := true

func _ready() -> void:
	name = "TrustUI"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(panel)
	panel.size = DESIGN
	panel.draw.connect(_paint)
	resized.connect(_fit)
	_fit()
	var close := _button(Vector2(734, 6), 44, "✕")
	MU.apply_close_button(close)
	close.pressed.connect(queue_free)
	for i in 3:
		var b := _button(Vector2(652, 102 + i * 61), 108, "")
		b.pressed.connect(_toggle.bind(i))
		buttons.append(b)
	var season := _button(Vector2(470, 303), 118, "赛季榜")
	season.name = "TrustSeason"
	season.pressed.connect(_open_season)
	save = _button(Vector2(602, 303), 158, "保存计划")
	save.pressed.connect(_save)
	GameApp.trust_changed.connect(_reply)
	_refresh()
	GameApp.trust_action("info")

func _open_season() -> void:
	if not panel.visible:
		return
	var board := Board.new()
	board.kind = Board.Kind.TRUST
	panel.hide()
	board.tree_exited.connect(panel.show)
	add_child(board)

func _fit() -> void:
	var factor := minf(1.5, minf((size.x - 16) / DESIGN.x, (size.y - 16) / DESIGN.y))
	panel.scale = Vector2.ONE * factor
	panel.position = (size - DESIGN * factor) * 0.5

func _button(pos: Vector2, width: int, caption: String) -> Button:
	var b := Button.new()
	panel.add_child(b)
	PanelSkin.chip(b, true)
	b.add_theme_font_override("font", MU.body_font())
	b.add_theme_font_size_override("font_size", 17)
	b.text = caption
	b.position = pos
	b.size = Vector2(width, 44)
	return b

func _toggle(i: int) -> void:
	mask ^= 1 << i
	_refresh()

func _save() -> void:
	busy = true
	_refresh()
	GameApp.trust_action("save", mask, int(state.fee))

func _reply(data: Dictionary) -> void:
	busy = false
	state = data
	mask = int(data.get("mask", 0))
	_refresh()

func _refresh() -> void:
	var cost := 0
	for i in 3:
		var active := (mask & (1 << i)) != 0
		var b := buttons[i]
		PanelSkin.chip(b, active)
		b.text = "◆ 已选" if active else "◇ 未选"
		b.disabled = busy or int(state.get("fee", 0)) == 0
		if active: cost += int(state.get("fee", 0))
	save.disabled = busy or not state.has("fee") or (cost == 0 and int(state.get("mask", 0)) == 0)
	save.text = "关闭托管" if mask == 0 else "保存计划"
	panel.queue_redraw()

func _text(x: int, y: int, text: String, px: int, ink: Color, title := false) -> void:
	panel.draw_string(MU.title_font() if title else MU.body_font(), Vector2(x, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, ink)

func _paint() -> void:
	var rect := Rect2(Vector2.ZERO, DESIGN)
	PanelSkin.draw_window(panel, rect)
	MU.draw_gold_corners(panel, rect.grow(-4), 20)
	_text(25, 39, "离线托管", 26, MU.GOLD_HI, true)
	if state.get("fee", 0) > 0:
		_text(166, 36, "离线满 %d 分钟后登录执行  /  每日一次  /  成功每项 %d 金币" % [state.minutes, state.fee], 16, MU.TEXT_SUB)
	_text(32, 82, "托管项目", 16, MU.GOLD_DIM)
	var day := str(state.get("day", ""))
	_text(340, 82, "上次报告" if day.is_empty() else "上次报告   %s   ·   扣费 %d 金币" % [day, state.paid], 16, MU.GOLD_DIM)
	_text(684, 82, "计划", 16, MU.GOLD_DIM)
	var details := ["完成并领取击败怪物任务", "用 1 次免费机会换 %d 经验，不计排名" % int(state.get("arenaExp", 0)), "按最高通关层数结算，占用当日扫荡"]
	var results: Array = state.get("results", ["", "", ""])
	var cost := 0
	for i in 3:
		var y := 124 + i * 61
		var active := (mask & (1 << i)) != 0
		if active: cost += int(state.get("fee", 0))
		panel.draw_rect(Rect2(18, y - 28, 756, 57), Color("322719") if active else Color("24201b"))
		panel.draw_rect(Rect2(18, y - 28, 3, 57), MU.GOLD if active else MU.TEXT_MUTED)
		_text(32, y - 3, TITLES[i], 19, MU.GOLD_HI if active else MU.TEXT_MAIN, true)
		_text(32, y + 18, details[i], 14, MU.TEXT_SUB)
		var row := str(results[i])
		_text(340, y + 6, row if row else "—", 15, MU.TEXT_MAIN if row else MU.TEXT_MUTED)
	panel.draw_line(Vector2(18, 284), Vector2(774, 284), Color("806334"))
	_text(30, 315, "每日最多 %d 金币" % cost, 19, MU.GOLD_HI)
	_text(30, 341, "正在同步…" if busy else (str(state.get("msg", "")) if state.get("msg", "") else "按顺序每日执行，跳过不收费。取消全选可关闭。"), 15, MU.TEXT_SUB)
