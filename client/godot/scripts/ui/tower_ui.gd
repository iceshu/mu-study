extends Control

const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const MU = preload("res://scripts/ui/mu_theme.gd")
const Affix = preload("res://scripts/ui/weekly_affix.gd")
var banner := false
var panel: Control
var primary: Button
var secondary: Button
var repeat: Button
var countdown := ""
var state: Dictionary = {}
var season: Button
var season_open := false
var board: Dictionary = {}

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	z_index = 13 if banner else 22
	mouse_filter = MOUSE_FILTER_IGNORE if banner else MOUSE_FILTER_STOP
	if not banner:
		var shade := ColorRect.new()
		shade.color = MU.PANEL_SHADE
		shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		add_child(shade)
		shade.gui_input.connect(func(event: InputEvent) -> void:
			if event is InputEventMouseButton and event.pressed:
				queue_free())
	panel = Control.new()
	add_child(panel)
	panel.size = Vector2(504, 58) if banner else Vector2(550, 368)
	panel.draw.connect(_paint)
	if not banner:
		var close := _button(Vector2(492, 6), 44, false, false)
		close.text = "✕"
		MU.apply_close_button(close)
		close.pressed.connect(queue_free)
		season = _button(Vector2(142, 7), 96, true, false)
		season.text = "赛季榜"
		season.pressed.connect(_toggle_season)
		var trial := _button(Vector2(246, 7), 114, true, false)
		trial.name = "TrialEntry"
		trial.text = "无尽试炼"
		trial.pressed.connect(func() -> void:
			var ui := preload("res://scripts/ui/trial_ui.gd").new()
			ui.name = "TrialUI"
			get_parent().add_child(ui)
			queue_free())
		var secret := _button(Vector2(368, 7), 114, true, false)
		secret.name = "SecretEntry"
		secret.text = "秘境钥匙"
		secret.pressed.connect(func() -> void:
			get_parent().add_child(preload("res://scripts/ui/secret_ui.gd").new())
			queue_free())
		GameApp.tower_action("info")
	primary = _button(Vector2(352, 7) if banner else Vector2(282, 306), 80 if banner else 242, true, false)
	secondary = _button(Vector2(438, 7) if banner else Vector2(26, 306), 58 if banner else 242, false, banner)
	if banner:
		repeat = _button(Vector2(226, 7), 120, false, false)
		repeat.add_theme_font_size_override("font_size", 14)
		repeat.pressed.connect(func() -> void: GameApp.tower_action("repeat"))
	primary.pressed.connect(func() -> void: GameApp.tower_action("next" if _inside() else "enter"))
	secondary.pressed.connect(func() -> void: GameApp.tower_action("leave" if _inside() else "sweep"))
	resized.connect(_fit)
	_fit()
	GameApp.tower_changed.connect(_update)
	_update(GameApp.tower_state)

func _process(_delta: float) -> void:
	var left := int(state.get("nextWaveAt", 0)) - int(Time.get_unix_time_from_system() * 1000.0)
	var value := GameApp.format_countdown(left)
	if countdown != value:
		countdown = value
		panel.queue_redraw()

func _fit() -> void:
	panel.position = ((size - panel.size) * 0.5).round()
	if banner:
		panel.position.y = 8

func _button(pos: Vector2, width: float, active: bool, danger: bool) -> Button:
	var b := Button.new()
	panel.add_child(b)
	PanelSkin.chip(b, active, danger)
	b.add_theme_font_override("font", MU.body_font())
	b.add_theme_font_size_override("font_size", 16 if banner else 18)
	b.position = pos
	b.size = Vector2(width, 44)
	return b

func _inside() -> bool:
	return int(state.get("floor", 0)) > 0

func _toggle_season() -> void:
	season_open = not season_open
	season.text = "返回" if season_open else "赛季榜"
	for control in [primary, secondary, panel.get_node("TrialEntry"), panel.get_node("SecretEntry")]:
		control.visible = not season_open
	if season_open:
		board = {"msg": "正在查询…"}
		if GameApp.offline or not GameApp.client.is_open():
			board.msg = "请连接服务器"
		else:
			GameApp.tower_action("season")
	panel.queue_redraw()

func _update(data: Dictionary) -> void:
	state = data
	set_process(banner and data.has("nextWaveAt"))
	if banner:
		repeat.visible = _inside() and int(data.get("remaining", 0)) == 0 and data.get("canRepeat", false)
		var cost := int(data.get("fee", 0))
		repeat.text = "免费重进" if cost == 0 else "重进 %d金" % cost
	if season_open and data.get("season") is Dictionary:
		board = data.season
	visible = not banner or _inside()
	if _inside():
		var done := int(state.remaining) == 0
		primary.disabled = not done or int(state.floor) == 100
		primary.text = ("已登顶" if int(state.floor) == 100 else "下一层") if done else "战斗中"
		secondary.text = "退出"
		secondary.disabled = false
	else:
		var fee := int(data.get("fee", 0))
		var best := int(data.get("best", 0))
		primary.disabled = int(data.get("sweepPercent", 0)) == 0
		var entry_floor := maxi(1, best + 1)
		primary.text = ("免费挑战 · 第 %d 层" % entry_floor) if fee == 0 else ("挑战第 %d 层 · %d 金币" % [entry_floor, fee])
		if primary.disabled:
			primary.text = "暂未开放" if data.has("floor") else "查询中…"
		secondary.disabled = primary.disabled or data.get("swept", false) or best == 0
		secondary.text = "首通解锁扫荡" if best == 0 else "扫荡 1–%d 层" % best
		if best > 0 and data.has("sweepGold"):
			secondary.text = "扫荡 · +%d 金币" % int(data.get("sweepGold", 0))
		if data.get("swept", false):
			secondary.text = "今日已扫荡"
	panel.queue_redraw()

func _text(x: int, y: int, s: String, px: int, ink: Color, title := false) -> void:
	panel.draw_string(MU.title_font() if title else MU.body_font(), Vector2(x,y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, ink)

func _draw_season() -> void:
	_text(246, 37, "赛季榜  /  " + str(board.get("month", "")), 21, MU.GOLD_HI, true)
	if board.has("msg"):
		_text(156, 175, board.msg, 18, MU.TEXT_SUB)
		return
	_text(34, 82, "名次", 15, MU.TEXT_SUB)
	_text(105, 82, "勇士", 15, MU.TEXT_SUB)
	_text(269, 82, "最高通关", 15, MU.TEXT_SUB)
	_text(375, 82, "奖励金币", 15, MU.TEXT_SUB)
	for i in 3:
		var place: Dictionary = board.top[i] if i < board.top.size() else {}
		var y := 116 + 42 * i
		var ink := MU.GOLD_HI if i == 0 else MU.TEXT_MAIN
		panel.draw_rect(Rect2(24, y - 25, 462, 37), Color("50341d") if i == 0 else Color("241d19"))
		_text(42, y, "0%d" % (i + 1), 18, MU.GOLD_HI, true)
		panel.draw_string(MU.body_font(), Vector2(105,y), place.get("name", "虚位以待"), HORIZONTAL_ALIGNMENT_LEFT, 150, 17, ink)
		_text(279, y, "—" if place.is_empty() else "%d 层" % int(place.floor), 17, ink)
		_text(375, y, "%d" % int(board.gold[i]), 17, MU.GOLD_HI)
	var me: Dictionary = board.me
	var record := "尚未通关" if not me.rank else "第 %d 名   ·   %d 层" % [me.rank, me.floor]
	_text(34, 246, "我的战绩    " + record, 18, MU.GOLD_HI)
	panel.draw_line(Vector2(26,262), Vector2(484,262), MU.GOLD_DIM)
	_text(34, 289, "每月按实战最高层排名，扫荡不计，同层按角色 ID 升序。", 15, MU.TEXT_MAIN)
	_text(34, 316, "北京时间每月 1 日零点换季，前三名奖励通过邮件发放。", 15, MU.TEXT_SUB)

func _paint() -> void:
	var rect := Rect2(Vector2.ZERO, panel.size)
	var current := int(state.get("floor", 0))
	var best := int(state.get("best", 0))
	if banner:
		panel.draw_style_box(PanelSkin.frame(), rect)
		var left := int(state.get("remaining", 0))
		var progress := ("首领" if current % 5 == 0 else "剩余 %d" % left) if left else "通关"
		var title := "万魔塔 %d 层 · %s" % [current, progress]
		var detail := str(state.get("warning", Affix.caption(state, true)))
		if state.has("nextWaveAt"):
			title += "   增援 " + countdown
			detail = "第 1 波  /  " + detail
		elif state.has("wave"):
			detail = "第 2 波  /  " + detail
		if not left:
			var target := current + 1
			if current == 100:
				detail = "已登顶 · 重进从第 1 层开始"
			else:
				var kind := "首领" if target % 5 == 0 else "小怪"
				if target == int(state.get("milestone", 0)):
					kind = "首通首领"
				title = "%d 层通关 → %d 层%s" % [current, target, kind]
				if state.has("previewEnemy"):
					title = "下层 %d · %s" % [target, state.previewEnemy]
					if target == int(state.get("milestone", 0)):
						title = "首通 %d · %s" % [target, state.previewEnemy]
				detail = "%d 金币 · %d 经验" % [state.get("previewGold", 0), state.get("previewExp", 0)] if state.has("previewGold") else "继续挑战下一层"
				if target % 10 == 0 and state.has("gemPercent"):
					detail += " · 祝福 %d%%" % state.gemPercent
		_text(10, 23, title, 15, MU.GOLD_HI, true)
		_text(10, 46, detail, 13 if repeat.visible else 14, MU.TEXT_MAIN)
		return
	PanelSkin.draw_window(panel, rect)
	MU.draw_gold_corners(panel, rect.grow(-4), 20)
	_text(26, 39, "万魔塔", 26, MU.GOLD_HI, true)
	if season_open:
		_draw_season()
		return
	# Tiered crest and ten notches, one per milestone.
	panel.draw_rect(Rect2(22, 65, 506, 89), Color("100f0fcc"))
	panel.draw_set_transform(Vector2(12, 18), 0, Vector2(0.76, 0.76))
	var mid := Vector2(79, 121)
	panel.draw_circle(mid, 50, Color("321c17"))
	panel.draw_arc(mid, 50, 0, TAU, 64, MU.GOLD_DIM, 1.5, true)
	panel.draw_line(mid - Vector2(0, 41), mid + Vector2(0, 32), MU.GOLD_HI, 2)
	for i in 4:
		var w := 14 + i * 5
		var p := mid + Vector2(0, -34 + 16 * i)
		panel.draw_rect(Rect2(p + Vector2(-w/2, 9), Vector2(w, 10)), MU.GOLD_DIM)
		panel.draw_colored_polygon(PackedVector2Array([p, p + Vector2(w, 10), p + Vector2(-w, 10)]), MU.GOLD_HI)
		panel.draw_rect(Rect2(p + Vector2(-2, 11), Vector2(4, 6)), Color("24150c"))
	panel.draw_set_transform(Vector2.ZERO, 0)
	_text(128, 94, "最高纪录  %d / 100 层" % best, 21, MU.GOLD_HI, true)
	_text(365, 93, "今日免费  %d 次" % int(state.get("free", 0)), 16, MU.TEXT_MAIN)
	_text(128, 119, "下一次从第 %d 层进入" % maxi(1, best + 1), 15, MU.TEXT_MAIN)
	for i in 10:
		var bar := Rect2(128 + 39*i, 106, 35, 6)
		panel.draw_rect(bar, Color("51402a"))
		bar.size.x *= clampf((best - 10*i) / 10.0, 0, 1)
		panel.draw_rect(bar, MU.GOLD)
	_text(128, 140, _milestone(best), 15, MU.GOLD_HI)
	_text(26, 178, "入场", 16, MU.GOLD_HI)
	var preview := str(state.get("preview", "从第 1 层开始，每 5 层迎战首领"))
	if state.has("previewEnemy"):
		preview += "   /   " + str(state.previewEnemy)
	_text(85, 178, preview, 16, MU.TEXT_MAIN)
	_text(26, 204, "扫荡预览", 16, MU.GOLD_HI)
	_text(85, 204, _sweep_hint(best), 16, MU.TEXT_MAIN)
	var rate := int(state.get("sweepPercent", 0))
	if rate > 0:
		_text(26, 228, "每日扫荡一次，仅得基础金币与经验的 %d%%，不耗入场次数。" % rate, 15, MU.TEXT_SUB)
	Affix.draw_strip(panel, state, 239)
	if Affix.caption(state).is_empty():
		_text(26, 260, "20 秒内清场阻止增援，每 5 层首领半血狂暴。", 15, MU.TEXT_MAIN)
	_text(26, 291, "提示：死亡或退出从第 1 层重进；已获奖励保留，重进消耗入场次数。", 15, MU.TEXT_MAIN)

func _milestone(best: int) -> String:
	if best >= 100:
		return "已登顶 · 全部十层首通奖励已获得"
	if not state.has("milestone"):
		return "每 10 层首通加奖，有机会获得祝福宝石"
	return "%d 层首通额外 +%d 金币  ·  祝福宝石 %d%%" % [state.milestone, state.milestoneGold, state.gemPercent]

func _sweep_hint(best: int) -> String:
	if best == 0:
		return "先通关第 1 层，再按最高纪录扫荡"
	if state.get("swept", false):
		return "今日次数已用完 · 北京时间零点刷新"
	if state.has("sweepGold"):
		return "预计 +%d 金币  ·  +%d 经验" % [state.sweepGold, state.get("sweepExp", 0)]
	return "按最高通关层数结算，不计赛季排名"
