extends Control

const MU = preload("res://scripts/ui/mu_theme.gd")
const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const Board = preload("res://scripts/ui/countseason_ui.gd")
const DESIGN := Vector2(792, 368)
const CENTER := Vector2(184, 184)
const STEP := TAU / 8.0
var panel := Control.new()
var spin := Button.new()
var history := Button.new()
var showing_history := false
var state := {}
var prizes := []
var busy := true
var angle := 0.0
var message := "正在同步…"
var winner := -1
var motion: Tween

func _ready() -> void:
	name = "WheelUI"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(panel)
	panel.size = DESIGN
	panel.draw.connect(_paint)
	resized.connect(_fit)
	_fit()
	var close := Button.new()
	panel.add_child(close)
	MU.apply_close_button(close)
	close.text = "✕"
	close.position = Vector2(733, 8)
	close.size = Vector2(44, 44)
	close.pressed.connect(queue_free)
	var season := Button.new()
	season.name = "WheelSeason"
	panel.add_child(season)
	PanelSkin.chip(season, false)
	season.text = "赛季榜"
	season.position = Vector2(626, 17)
	season.size = Vector2(92, 44)
	season.pressed.connect(_open_season)
	panel.add_child(history)
	PanelSkin.chip(history, false)
	history.position = Vector2(526, 17)
	history.size = Vector2(92, 44)
	history.pressed.connect(_toggle_history)
	panel.add_child(spin)
	PanelSkin.chip(spin, true)
	spin.position = Vector2(389, 275)
	spin.size = Vector2(360, 52)
	spin.add_theme_font_override("font", MU.title_font())
	spin.add_theme_font_size_override("font_size", 21)
	spin.pressed.connect(_spin)
	GameApp.wheel_changed.connect(_reply)
	_refresh()
	GameApp.wheel_action("info")

func _open_season() -> void:
	if not panel.visible: return
	var board := Board.new()
	board.kind = Board.Kind.WHEEL
	panel.hide()
	board.tree_exited.connect(panel.show)
	add_child(board)

func _fit() -> void:
	var factor := minf(1.5, minf((size.x - 16) / DESIGN.x, (size.y - 16) / DESIGN.y))
	panel.scale = Vector2.ONE * factor
	panel.position = (size - DESIGN * factor) * 0.5

func _toggle_history() -> void:
	showing_history = not showing_history
	_refresh()

func _refresh() -> void:
	history.text = "返回" if showing_history else "记录"
	history.disabled = busy or prizes.is_empty()
	spin.visible = not showing_history
	spin.disabled = true
	spin.text = "正在转动…" if busy else "暂不可用"
	if not showing_history and not busy and not prizes.is_empty():
		if state.used >= state.rules.limit:
			spin.text = "今日次数已用完"
		elif state.used > 0 and state.gold < state.rules.fee:
			spin.text = "金币不足 · 需要 %d" % state.rules.fee
		else:
			spin.disabled = false
			spin.text = "免费转一次" if state.used == 0 else "转一次   ·   %d 金币" % state.rules.fee
	panel.queue_redraw()

func _spin() -> void:
	if busy or spin.disabled: return
	busy = true
	winner = -1
	message = "正在同步…"
	_refresh()
	GameApp.wheel_action("spin", int(state.used), 0 if state.used == 0 else int(state.rules.fee))

func _reply(data: Dictionary) -> void:
	if motion: motion.kill()
	state = data
	prizes = data.get("rules", {}).get("prizes", [])
	winner = -1
	busy = false
	message = str(data.get("msg", ""))
	var index := int(data.get("winner", -1))
	if prizes.size() != 8:
		showing_history = false
		prizes = []
	elif index >= 0 and index < prizes.size():
		busy = true
		message = "好运降临…"
		var target := index * STEP
		motion = create_tween()
		motion.tween_method(_turn, angle, angle + TAU * 2 + fposmod(target - angle, TAU), 1.65).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		motion.tween_callback(_land.bind(index))
	_refresh()

func _turn(value: float) -> void:
	angle = value
	panel.queue_redraw()

func _land(index: int) -> void:
	angle = index * STEP
	winner = index
	busy = false
	var p: Dictionary = prizes[index]
	message = ("大奖！" if p.jackpot else "获得  ") + _reward(p)
	_refresh()

func _text(x: float, y: float, s: String, px: int, color: Color, width := -1.0) -> void:
	var font := MU.title_font() if px >= 20 else MU.body_font()
	panel.draw_string(font, Vector2(x, y), s, HORIZONTAL_ALIGNMENT_CENTER if width > 0 else HORIZONTAL_ALIGNMENT_LEFT, width, px, color)

func _paint() -> void:
	var rect := Rect2(Vector2.ZERO, DESIGN)
	PanelSkin.draw_window(panel, rect)
	MU.draw_gold_corners(panel, rect.grow(-4), 20)
	_text(389, 51, "最近五次" if showing_history else "幸运转盘", 28, MU.GOLD_HI)
	panel.draw_line(Vector2(388, 73), Vector2(749, 73), MU.GOLD_DIM)
	if showing_history:
		_draw_history()
		_dial()
		return
	if message:
		_text(389, 251, message, 20, MU.GOLD_HI, 360)
	else:
		_text(389, 251, "盘面标注下次概率，等大扇区并非等概率", 15, MU.TEXT_SUB, 360)
	_text(389, 350, "每日首转免费  ·  北京时间零点重置次数，保底保留", 14, MU.TEXT_SUB, 360)
	if prizes.is_empty(): return
	var rules: Dictionary = state.rules
	_text(389, 102, "今日剩余  %d / %d" % [rules.limit - state.used, rules.limit], 18, MU.TEXT_MAIN)
	_text(570, 102, "金币  %d" % state.gold, 17, MU.GOLD_HI)
	var box := Rect2(389, 115, 360, 108)
	panel.draw_rect(box, Color("302317"))
	panel.draw_rect(box, MU.GOLD_DIM, false)
	var left := _until_pity()
	_text(401, 141, _jackpot_preview(), 17, MU.GOLD_HI)
	_text(401, 169, "未中大奖  %d / %d" % [state.misses, rules.pity - 1], 16, MU.TEXT_MAIN)
	_text(568, 169, "下次必中大奖" if left == 1 else "最多再转 %d 次必得" % left, 16, MU.GOLD_HI, 177)
	panel.draw_rect(Rect2(402, 179, 334, 7), Color("110e0a"))
	panel.draw_rect(Rect2(402, 179, 334 * minf(1, float(state.misses) / (rules.pity - 1)), 7), MU.GOLD)
	_text(389, 211, _pity_hint(), 14, MU.TEXT_SUB, 360)
	_dial()

func _total_weight() -> int:
	var total := 0
	for p in prizes: total += int(p.weight)
	return total

func _jackpot_preview() -> String:
	for p in prizes:
		if p.jackpot:
			return "大奖  %s   ·   下次概率 %s" % [_reward(p), _odds(p, _total_weight())]
	return ""

func _until_pity() -> int:
	return maxi(1, int(state.rules.pity - state.misses))

func _pity_hint() -> String:
	var left := _until_pity()
	var remaining := int(state.rules.limit - state.used)
	if remaining == 0:
		return "明日首转免费，保底进度延续  ·  中大奖清零"
	if left == 1:
		return "本次仅出大奖，转后恢复常规概率"
	if left > remaining:
		return "若今日用完仍未中，再转 %d 次保底  ·  中大奖清零" % (left - remaining)
	return "若一直未中，今日第 %d 转保底  ·  中大奖清零" % (state.used + left)

func _reward(p: Dictionary) -> String:
	return "金币 +%d" % p.gold if p.gold else "经验 +%d" % p.exp

func _draw_history() -> void:
	var rows: Array = state.get("history", [])
	_text(401, 100, "日期 / 次数", 15, MU.TEXT_SUB)
	_text(510, 100, "消耗", 15, MU.TEXT_SUB)
	_text(610, 100, "获得奖励", 15, MU.TEXT_SUB)
	if rows.is_empty():
		_text(389, 188, "暂无转盘记录", 18, MU.TEXT_MAIN, 360)
		_text(389, 221, "仅记录本角色成功转动的最近五次", 15, MU.TEXT_SUB, 360)
	for i in mini(5, rows.size()):
		var row: Dictionary = rows[i]
		var y := 132 + i * 39
		panel.draw_rect(Rect2(389, y - 24, 360, 35), Color("482819") if row.jackpot else Color("29211b"))
		_text(401, y, "%s  #%d" % [str(row.day).right(5), row.spin], 15, MU.TEXT_MAIN)
		_text(500, y, "免费" if not row.fee else "%d 金币" % row.fee, 15, MU.TEXT_SUB)
		var tag := "保底 " if row.pity else ("大奖 " if row.jackpot else "")
		_text(598, y, tag + _reward(row), 15, MU.GOLD_HI if row.gold else Color("9adadc"))
	if not rows.is_empty():
		_text(389, 322, _history_summary(rows), 15, MU.GOLD_HI, 360)
	_text(389, 349, "最新在前  ·  # 为当日序号  ·  盘面为下次概率", 14, MU.TEXT_SUB, 360)

func _history_summary(rows: Array) -> String:
	var net := 0
	var xp := 0
	var count := mini(5, rows.size())
	for i in count:
		net += int(rows[i].gold) - int(rows[i].fee)
		xp += int(rows[i].exp)
	return "以上 %d 次  ·  金币净额 %+d  ·  经验 +%d" % [count, net, xp]

func _odds(p: Dictionary, total: int) -> String:
	if _until_pity() == 1:
		return "100%" if p.jackpot else "0%"
	var percent := 100.0 * float(p.weight) / total
	if percent < 0.01: return "<0.01%"
	if percent > 99.99: return ">99.99%"
	return ("%.2f" % percent).trim_suffix(".00") + "%"

func _dial() -> void:
	var total := _total_weight()
	panel.draw_circle(CENTER, 166, Color("100d0a"))
	for i in 8:
		var p: Dictionary = prizes[i]
		var a := i * STEP - PI / 2
		var points := PackedVector2Array([CENTER])
		for j in 21:
			points.append(CENTER + Vector2.from_angle(a + STEP * (j / 20.0 - 0.5)) * 151)
		var fill := Color("832c1b") if p.jackpot else (Color("39291b") if i % 2 else Color("211e1a"))
		panel.draw_colored_polygon(points, Color("916222") if winner == i else fill)
		panel.draw_line(CENTER, points[1], MU.GOLD_DIM, 1.5, true)
		var pos := CENTER + Vector2.from_angle(a) * 106
		_text(pos.x - 40, pos.y - 12, ("大奖" if p.jackpot else "") + ("金币" if p.gold else "经验"), 14, MU.GOLD_HI if p.gold else Color("9adadc"), 80)
		_text(pos.x - 40, pos.y + 9, str(int(p.gold if p.gold else p.exp)), 18, MU.TEXT_MAIN, 80)
		_text(pos.x - 40, pos.y + 26, _odds(p, total), 15, MU.GOLD_HI, 80)
	for radius in [152, 165]: panel.draw_arc(CENTER, radius, 0, TAU, 160, MU.GOLD, 2, true)
	for i in 48: panel.draw_circle(CENTER + Vector2.from_angle(i * TAU / 48) * 158, 3 if i % 6 == 0 else 1.4, MU.GOLD_HI)
	var direction := Vector2.UP.rotated(angle)
	var side := direction.orthogonal() * 21
	panel.draw_colored_polygon(PackedVector2Array([CENTER + side, CENTER + direction * 68, CENTER - side]), MU.GOLD_HI)
	panel.draw_circle(CENTER, 35, MU.GOLD)
	panel.draw_circle(CENTER, 32, Color("22170e"))
	panel.draw_arc(CENTER, 27, 0, TAU, 64, MU.GOLD_DIM, 1.5, true)
	_text(CENTER.x - 28, CENTER.y + 8, "幸", 25, MU.GOLD_HI, 56)
