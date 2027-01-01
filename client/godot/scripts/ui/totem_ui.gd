extends Control

const BoardSkin = preload("res://scripts/ui/hud_panel_style.gd")
const DESIGN := Vector2(780, 368)
const GOLD := Color("ffda91")
const SAND := Color("d7bd95")
const INKS := [Color("69e0ca"), Color("ff9473"), Color("94bbff")]
var panel := Control.new()
var state := {}

func _ready() -> void:
	name = "TotemUI"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	panel.size = DESIGN
	panel.draw.connect(_paint)
	add_child(panel)
	resized.connect(_fit)
	_fit()
	GameApp.totem_changed.connect(refresh)
	refresh({"msg":"正在查询图腾…"})
	GameApp.totem_action()

func _fit() -> void:
	var factor := minf(1.55, minf((size.x - 20) / DESIGN.x, (size.y - 20) / DESIGN.y))
	panel.scale = Vector2.ONE * factor
	panel.position = (size - DESIGN * factor) / 2

func _paint() -> void:
	BoardSkin.draw_window(panel, Rect2(Vector2.ZERO, DESIGN))
	if not state.has("levels"): return
	for i in 3:
		var x := 24 + 248 * i
		var ink: Color = INKS[i]
		var card := Rect2(x, 59, 236, 231)
		panel.draw_rect(card, Color("100e0c").lerp(ink, 0.045))
		panel.draw_rect(card, ink.darkened(0.53), false)
		var center := Vector2(x + 118, 101)
		panel.draw_arc(center, 36, 0, TAU, 64, Color(ink, 0.48), 1, true)
		panel.draw_rect(Rect2(center + Vector2(-9, -14), Vector2(18, 49)), Color("86522d"))
		for j in 3:
			panel.draw_line(center + Vector2(-12, 17+j*8), center + Vector2(12, 17+j*8), GOLD, 3)
		for side in [-1,1]:
			panel.draw_set_transform(center, 0, Vector2(side, 1))
			match i:
				0:
					for j in 3:
						var tip := Vector2(65-j*11, -24+j*14)
						panel.draw_colored_polygon([Vector2(12,-11+j*7), tip, tip+Vector2(-11,10),Vector2(12,-4+j*7)], ink.darkened(j*0.18))
				1:
					panel.draw_circle(Vector2(20,-17), 10, GOLD)
					panel.draw_circle(Vector2(20,-17), 6, ink.darkened(0.5))
				2:
					panel.draw_polyline([Vector2(12,-8),Vector2(36,-19),Vector2(39,-36)], GOLD, 4, true)
					panel.draw_polyline([Vector2(27,-16),Vector2(24,-32)], GOLD, 3, true)
					panel.draw_polyline([Vector2(36,-19),Vector2(53,-28)], GOLD, 3, true)
			panel.draw_colored_polygon([Vector2(0,-24),Vector2(24,-13),Vector2(19,6),Vector2(0,18)], GOLD if side<0 else Color("b87c3d"))
			panel.draw_colored_polygon([Vector2(0,-7),Vector2(21,-13),Vector2(14,5),Vector2(0,13)], Color("241914"))
			panel.draw_line(Vector2(6,-3),Vector2(14,-6),ink,4,true)
			panel.draw_colored_polygon([Vector2.ZERO,Vector2(6,5),Vector2(0,16)],ink)
		panel.draw_set_transform(Vector2.ZERO)
		for j in state.costs.size():
			panel.draw_rect(Rect2(x + 120 + (j - state.costs.size()/2.0)*32, 168, 28, 4), ink if j < state.levels[i] else Color("504330"))

func _label(text: String, x: int, y: int, width: int, px: int, color := SAND) -> void:
	var l := Label.new()
	l.position = Vector2(x, y)
	l.size.x = width
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.text = text
	l.add_theme_color_override("font_color", color)
	l.add_theme_font_size_override("font_size", px)
	panel.add_child(l)

func _button(key: String, text: String, x: int, y: int, width: int, callback: Callable, enabled := true) -> void:
	var b := Button.new()
	b.name = key
	b.text = text
	var pole := key.begins_with("Pole")
	BoardSkin.chip(b, enabled and pole)
	if pole:
		var face := BoardSkin.face(enabled)
		face.bg_color = Color("653919") if enabled else Color("29221e")
		b.add_theme_stylebox_override("normal" if enabled else "disabled", face)
		b.add_theme_color_override("font_color", GOLD)
	b.add_theme_font_size_override("font_size", 17)
	b.position = Vector2(x, y)
	b.size = Vector2(width, 44)
	b.disabled = not enabled
	b.pressed.connect(callback)
	panel.add_child(b)

func refresh(s: Dictionary) -> void:
	state = s
	for c in panel.get_children():
		panel.remove_child(c)
		c.queue_free()
	panel.queue_redraw()
	_label("图腾殿", 18, 10, 100, 25, GOLD)
	_button("Refresh", "刷新", 618, 8, 80, GameApp.totem_action)
	_button("Close", "×", 712, 8, 44, queue_free)
	if not s.has("levels"):
		_label(s.msg, 0, 160, 780, 19)
		return
	_label(s.msg if s.msg else "队伍光环  ·  消耗金币直接收集或升级", 118, 17, 307, 16)
	_label("持有金币   %d" % s.gold, 425, 16, 190, 17, GOLD)
	for i in 3:
		var x := 24 + i * 248
		var lv := int(s.levels[i])
		var cost := int(s.costs[lv]) if lv < s.costs.size() else 0
		var title: String = ["苍鹰柱", "赤熊柱", "灵鹿柱"][i]
		_label(title + ("   %d / %d 级" % [lv, s.costs.size()] if lv else "   未收集"), x, 138, 236, 18, GOLD)
		var unit := "%" if i == 0 else ""
		var step := int(s.steps[i])
		var effect: String = ["队伍经验", "每人回血", "每人回蓝"][i] + "  +%d" % (lv * step) + unit
		if cost: effect += "  →  +%d" % ((lv + 1) * step) + unit
		_label(effect, x, 178, 236, 18, INKS[i])
		var hint := "已达最高加成"
		var action := "已满级"
		var shortfall := cost - int(s.gold)
		if cost:
			hint = "还差 %d 金币" % shortfall if shortfall > 0 else "消耗后剩余 %d 金币" % -shortfall
			action = ("升级至 %d 级" % (lv + 1) if lv else "收集 1 级") + " · %d 金币" % cost
		_label(hint, x, 206, 236, 15, Color("ff9473") if shortfall > 0 else SAND)
		_button("Pole%d" % i, action, x+10, 236, 216, GameApp.totem_action.bind(i+1, lv, cost), cost > 0 and shortfall <= 0)
	_label("同地图击杀点 %d 格内至少两名存活队员共享经验时触发，同柱取最高级，异柱可叠加。" % s.range, 0, 298, 780, 16)
	_label("金币来源   ·   日常 → 任务链领取每环奖励   /   勇者酒馆 → 押镖送达领奖", 0, 326, 780, 16, GOLD)
