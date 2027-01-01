extends Control

const SeasonBoard = preload("res://scripts/ui/countseason_ui.gd")
const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const MU = preload("res://scripts/ui/mu_theme.gd")
var banner := false
var panel: Control
var action: Button
var state := {}

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	z_index = 13 if banner else 22
	mouse_filter = MOUSE_FILTER_IGNORE if banner else MOUSE_FILTER_STOP
	if not banner:
		var shade := ColorRect.new()
		shade.color = MU.PANEL_SHADE
		shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		add_child(shade)
	panel = Control.new()
	add_child(panel)
	panel.size = Vector2(368, 60) if banner else Vector2(506, 364)
	panel.draw.connect(_paint)
	if not banner:
		var close := Button.new()
		panel.add_child(close)
		close.text = "✕"
		MU.apply_close_button(close)
		close.position = Vector2(449, 7)
		close.size = Vector2(44, 44)
		close.pressed.connect(queue_free)
		var season := Button.new()
		season.name = "TrialSeason"
		panel.add_child(season)
		PanelSkin.chip(season, false)
		season.text = "赛季榜"
		season.position = Vector2(60, 299)
		season.size = Vector2(144, 46)
		season.pressed.connect(_open_season)
	action = Button.new()
	panel.add_child(action)
	PanelSkin.chip(action, not banner, banner)
	action.add_theme_font_override("font", MU.body_font())
	action.add_theme_font_size_override("font_size", 16 if banner else 18)
	action.position = Vector2(294, 8) if banner else Vector2(218, 299)
	action.size = Vector2(66, 44) if banner else Vector2(228, 46)
	action.pressed.connect(func() -> void: GameApp.trial_action("leave" if banner else "enter"))
	resized.connect(_fit)
	_fit()
	GameApp.trial_changed.connect(_update)
	_update(GameApp.trial_state)
	if not banner:
		GameApp.trial_action("info")

func _open_season() -> void:
	var board := SeasonBoard.new()
	board.kind = SeasonBoard.Kind.TRIAL
	panel.hide()
	board.tree_exited.connect(panel.show)
	add_child(board)

func _fit() -> void:
	panel.position = ((size - panel.size) / 2).round()
	if banner:
		panel.position.y = 6

func _update(data: Dictionary) -> void:
	state = data
	var inside := int(data.get("wave", 0)) > 0
	if banner:
		visible = inside
		action.text = "退出"
	elif inside:
		queue_free()
	else:
		action.disabled = int(data.get("count", 0)) == 0
		action.text = "暂未开放" if action.disabled else "免费挑战"
		if not action.disabled and int(data.get("best", 0)) > 0:
			action.text = "免费重试 · 第 1 波"
	panel.queue_redraw()

# Lobby packets carry base rewards; combat packets already include the multiplier.
func _target_reward() -> String:
	var target := int(state.get("best", 0)) + 1
	var mult := mini(target, int(state.rewardCap))
	return "破纪录目标   第 %d 波   ·   %d 金币   %d 经验" % [target, int(state.gold) * mult, int(state.exp) * mult]

func _line(x: int, y: int, width: int, text: String, px: int, color: Color, title := false) -> void:
	panel.draw_string(MU.title_font() if title else MU.body_font(), Vector2(x, y), text, HORIZONTAL_ALIGNMENT_CENTER, width, px, color)

func _paint() -> void:
	var rect := Rect2(Vector2.ZERO, panel.size)
	var best := int(state.get("best", 0))
	var wave := int(state.get("wave", 0))
	var left := int(state.get("remaining", 0))
	var gold := int(state.get("gold", 0))
	var xp := int(state.get("exp", 0))
	if banner:
		panel.draw_style_box(PanelSkin.frame(), rect)
		var status := "剩余 %d" % left if left else "休整 → 第 %d 波" % (wave + 1)
		_line(6, 25, 284, "第 %d 波   ·   %s" % [wave, status], 18, MU.GOLD_HI, true)
		var detail := "清场可得" if left else "已结算"
		_line(6, 47, 284, "%s   ·   %d 金币   %d 经验" % [detail, gold, xp], 14, MU.TEXT_MAIN)
		return
	PanelSkin.draw_window(panel, rect)
	MU.draw_gold_corners(panel, rect.grow(-4), 20)
	_line(0, 42, 506, "无尽试炼", 27, MU.GOLD_HI, true)
	panel.draw_rect(Rect2(28, 63, 450, 95), Color("100f0fcc"))
	var mid := Vector2(119, 110)
	for radius in [37, 41]:
		panel.draw_arc(mid, radius, 0, TAU, 80, MU.GOLD_DIM, 1.0, true)
	var loop := PackedVector2Array()
	for i in 97:
		var t := TAU * i / 96.0
		loop.append(mid + Vector2(30 * cos(t), 13 * sin(t * 2)))
	panel.draw_polyline(loop, MU.GOLD_HI, 3, true)
	panel.draw_line(Vector2(201, 81), Vector2(201, 139), MU.GOLD_DIM)
	_line(202, 96, 264, "最高通关纪录", 16, MU.TEXT_SUB)
	_line(202, 137, 264, "%d 波" % best, 32, MU.GOLD_HI, true)
	if not action.disabled:
		_line(0, 187, 506, "单人迎战   ·   每波 %d 只   ·   清场后休整 %d 秒" % [int(state.count), int(state.breakSec)], 17, MU.TEXT_MAIN)
		_line(0, 217, 506, _target_reward(), 17, MU.GOLD_HI)
		_line(0, 245, 506, "每波（%d 金币 + %d 经验）× 波数，最高 %d 倍" % [gold, xp, state.rewardCap], 16, MU.TEXT_MAIN)
		_line(0, 273, 506, "死亡或退出保留已获奖励，重试从第 1 波开始。", 16, MU.TEXT_SUB)
