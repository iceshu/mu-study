extends Control

const BoardSkin = preload("res://scripts/ui/hud_panel_style.gd")
const DESIGN := Vector2(780, 358)
const GOLD := Color("ffda91")
const SAND := Color("d7bd95")
const JADE := Color("76edc4")
var panel := Control.new()
var state := {}

func _ready() -> void:
	name = "SeasonBossUI"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	panel.size = DESIGN
	panel.draw.connect(_paint)
	add_child(panel)
	resized.connect(_fit)
	_fit()
	GameApp.seasonboss_changed.connect(refresh)
	GameApp.seasonboss_action()

func _fit() -> void:
	var factor := minf(1.55, minf((size.x - 20) / DESIGN.x, (size.y - 20) / DESIGN.y))
	panel.scale = Vector2.ONE * factor
	panel.position = (size - DESIGN * factor) / 2

func _paint() -> void:
	BoardSkin.draw_window(panel, Rect2(Vector2.ZERO, DESIGN))
	if not state.has("top"): return
	var center := Vector2(142, 148)
	for i in 48:
		var ray := Vector2.UP.rotated(i * TAU / 48)
		panel.draw_line(center + ray * 79, center + ray * (94 if i % 4 == 0 else 84), GOLD, 1, true)
	panel.draw_circle(center, 74, Color("080b14"))
	for radius in [74, 88]:
		panel.draw_arc(center, radius, 0, TAU, 100, Color("af803f"), 1, true)
	# Eclipse crown and split pupil.
	for side in [-1, 1]:
		panel.draw_set_transform(center, 0, Vector2(side, 1))
		panel.draw_colored_polygon([Vector2(0,-68),Vector2(24,-26),Vector2(62,-44),Vector2(43,-9),Vector2(0,-22)], Color("c68b42"))
		panel.draw_colored_polygon([Vector2(0,-68),Vector2(9,-28),Vector2(0,-22)], GOLD)
		panel.draw_colored_polygon([Vector2(0,53),Vector2(49,14),Vector2(38,38),Vector2(0,69)], Color("93602e"))
		panel.draw_colored_polygon([Vector2(0,-12),Vector2(60,4),Vector2(0,35)], Color("28afae"))
		panel.draw_colored_polygon([Vector2(0,-12),Vector2(60,4),Vector2(0,18)], JADE)
		panel.draw_colored_polygon([Vector2(0,-13),Vector2(8,8),Vector2(0,35)], Color("071015"))
	panel.draw_set_transform(Vector2.ZERO)
	for i in 3:
		var rect := Rect2(267, 92+i*44, 485, 40)
		panel.draw_rect(rect, Color("362714") if i == 0 else Color("191612"))
		panel.draw_rect(rect, Color("886337") if i == 0 else Color("493622"), false)

func _label(text: String, x: int, y: int, width: int, px: int, ink := SAND) -> void:
	var l := Label.new()
	l.position = Vector2(x, y)
	l.size.x = width
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.text = text
	l.add_theme_color_override("font_color", ink)
	l.add_theme_font_size_override("font_size", px)
	panel.add_child(l)

func _button(key: String, text: String, x: int, y: int, width: int, callback: Callable, enabled := true) -> void:
	var b := Button.new()
	b.name = key
	b.text = text
	BoardSkin.chip(b, enabled and y > 60)
	b.add_theme_font_size_override("font_size", 17)
	b.position = Vector2(x, y)
	b.size = Vector2(width, 44)
	b.disabled = not enabled
	b.pressed.connect(callback)
	panel.add_child(b)

func refresh(s: Dictionary) -> void:
	state = s
	for child in panel.get_children():
		panel.remove_child(child)
		child.queue_free()
	panel.queue_redraw()
	_label("赛季首领", 20, 10, 134, 25, GOLD)
	_button("Refresh", "刷新", 618, 8, 80, GameApp.seasonboss_action)
	_button("Close", "×", 712, 8, 44, queue_free)
	if not s.has("top"):
		_label(s.get("msg", "正在查询…"), 0, 160, 780, 19)
		return
	_label("%s   ·   每月 1 日北京 0 点结算，奖励寄至邮箱" % s.month, 156, 17, 449, 16)
	_label("蚀月之瞳", 22, 245, 240, 24, GOLD)
	_label("伤害  %d – %d" % [s.base, int(s.base * 1.5)], 22, 286, 240, 17)
	_label("名次", 270, 62, 60, 16)
	_label("勇士", 330, 62, 175, 16)
	_label("最高伤害", 506, 62, 110, 16)
	_label("奖励金币", 617, 62, 130, 16)
	for i in 3:
		var y := 98+i*44
		var p: Dictionary = s.top[i] if i < s.top.size() else {}
		_label(str(i+1), 270, y, 60, 19, GOLD)
		_label(p.get("name", "虚位以待"), 330, y, 175, 18)
		_label("%d" % p.damage if p else "—", 506, y, 110, 18, JADE)
		_label("+%d" % s.gold[i], 617, y, 130, 18, GOLD)
	var rank: String = "第 %d 名" % s.me.rank if s.me.rank else "未上榜"
	_label("我的最佳  %d   ·   %s" % [s.me.damage,rank], 264, 233, 310, 18, JADE)
	var left := int(s.limit - s.me.used)
	_label("剩余  %d / %d 次" % [left,s.limit], 576, 233, 176, 18)
	_label(s.msg if s.msg else "单次伤害最高者胜出", 265, 288, 271, 17, GOLD)
	_button("Strike", "挑战首领" if left > 0 else "本月次数已用完", 550, 278, 202, GameApp.seasonboss_action.bind(s.month, int(s.me.used)), left > 0)
