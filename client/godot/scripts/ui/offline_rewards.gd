extends Control

const CARD := Vector2(452, 292)
var close_button := Button.new()
var claim := Button.new()
var resume := Button.new()

func _init() -> void:
	name = "OfflineRewards"
	z_index = 32
	mouse_filter = Control.MOUSE_FILTER_STOP

func _ready() -> void:
	close_button.name = "Dismiss"
	MuTheme.apply_close_button(close_button)
	close_button.pressed.connect(hide)
	add_child(close_button)
	claim.name = "Claim"
	claim.text = "领取收益"
	claim.size = Vector2(202, 50)
	claim.add_theme_font_size_override("font_size", 20)
	MuTheme.apply_chrome_button(claim, "primary")
	claim.pressed.connect(GameApp.claim_offline_rewards)
	add_child(claim)
	resume.text = "稍后领 · 原地挂机"
	resume.size = Vector2(178, 50)
	MuTheme.apply_chrome_button(resume, "secondary")
	resume.pressed.connect(func():
		if get_parent().resume_afk(): hide())
	add_child(resume)
	get_viewport().size_changed.connect(_layout)
	_layout()

func _layout() -> void:
	size = get_viewport_rect().size
	var origin := ((size - CARD) / 2).round() + Vector2(0, 9)
	close_button.position = origin + Vector2(CARD.x - 52, 5)
	resume.position = origin + Vector2(30, 217)
	claim.position = origin + Vector2(220, 217)
	queue_redraw()

func _line(font: Font, text: String, center: Vector2, px: int, tint: Color) -> void:
	var start := (center - Vector2(font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x / 2, 0)).round()
	draw_string_outline(font, start, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 3, Color("100d0b"))
	draw_string(font, start, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, tint)

func _draw() -> void:
	var reward: Dictionary = GameApp.offline_rewards
	if reward.is_empty(): return
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.01, 0.02, 0.05, 0.64))
	var origin := ((size - CARD) / 2).round() + Vector2(0, 9)
	MuTheme.draw_panel(self, Rect2(origin, CARD))
	var body := MuTheme.body_font()
	var minutes := int(reward.minutes)
	var duration := "待领取   ·   累计计奖  %d 小时 %02d 分" % [minutes / 60, minutes % 60]
	_line(MuTheme.title_font(), "离线收益", origin + Vector2(226, 36), 24, MuTheme.GOLD_HI)
	_line(body, duration, origin + Vector2(226, 81), 18, MuTheme.TEXT_MAIN)
	_line(body, "领取预览 · 经验与金币将立即入账", origin + Vector2(226, 100), 13, Color("b8a589"))
	for i in 2:
		var p := origin + Vector2(125 + 202 * i, 100)
		var tint := Color("91e6ff") if i == 0 else Color("ffcf68")
		var box := Rect2(p - Vector2(92, 0), Vector2(184, 77))
		draw_rect(box, Color("0e101bc9"))
		draw_rect(box, Color("886335"), false, 1)
		MuTheme.draw_gold_corners(self, box, 8)
		_line(body, "经验" if i == 0 else "金币", p + Vector2(0, 26), 16, MuTheme.TEXT_MAIN)
		_line(body, "+%d" % int(reward.exp if i == 0 else reward.gold), p + Vector2(0, 60), 25, tint)
	var note := "离线满 10 分钟计奖   ·   单次上限 12 小时"
	if reward.capped:
		note += "   ·   已达上限，超出部分不计奖"
	_line(body, note, origin + Vector2(226, 184), 14, Color("f3cf82") if reward.capped else MuTheme.TEXT_GOLD)
	var exp := int(reward.exp)
	var gold := int(reward.gold)
	var per_hour := "约每小时 +%d 经验 · +%d 金币" % [roundi(float(exp) * 60.0 / maxi(minutes, 1)), roundi(float(gold) * 60.0 / maxi(minutes, 1))]
	_line(body, per_hour, origin + Vector2(226, 205), 13, Color("b8a589"))
