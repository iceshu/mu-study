extends Control

const BoardSkin = preload("res://scripts/ui/hud_panel_style.gd")
const DESIGN := Vector2(760, 354)
const GOLD := Color("ffd383")
const MUTED := Color("c4ae8c")
const JADE := Color("83ead0")
var panel := Control.new()
var state := {}

func _ready() -> void:
	name = "ArtifactUI"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	panel.size = DESIGN
	panel.draw.connect(_draw_forge)
	add_child(panel)
	resized.connect(_fit)
	_fit()
	GameApp.artifact_changed.connect(refresh)
	refresh({"msg":"正在查询神器…"})
	GameApp.artifact_action()

func _fit() -> void:
	var factor := minf(1.55, minf((size.x - 20) / DESIGN.x, (size.y - 20) / DESIGN.y))
	panel.scale = Vector2.ONE * factor
	panel.position = (size - DESIGN * factor) / 2

func _draw_forge() -> void:
	BoardSkin.draw_window(panel, Rect2(Vector2.ZERO, DESIGN))
	if not state.has("stars"): return
	var center := Vector2(151, 168)
	var rim := Color("906933")
	panel.draw_line(Vector2(286, 77), Vector2(286, 328), rim)
	for radius in [86, 79, 64]:
		panel.draw_arc(center, radius, 0, TAU, 96, rim, 1, true)
	for i in 48:
		var d := Vector2.RIGHT.rotated(i * TAU / 48)
		panel.draw_line(center + d * 79, center + d * (93 if i % 6 == 0 else 84), GOLD, 1.5, true)
	var tip := center + Vector2(0, -70)
	var foot := center + Vector2(0, 70)
	for side in [-1, 1]:
		var edge := center + Vector2(39 * side, -9)
		panel.draw_colored_polygon([tip, center, edge], Color("fff4be") if side < 0 else GOLD)
		panel.draw_colored_polygon([foot, center, edge], Color("b56725") if side < 0 else Color("713518"))
		panel.draw_polyline([tip, edge, foot], GOLD, 2, true)
	panel.draw_colored_polygon([center + Vector2(0,-30),center + Vector2(15,-3),center + Vector2(0,32),center + Vector2(-15,-3)], Color("251912"))
	panel.draw_circle(center, 7, JADE if state.equipped else GOLD)
	for i in int(state.max):
		var points := PackedVector2Array()
		for j in 10:
			points.append(Vector2(151 + (i - (state.max - 1) / 2.0) * 32, 283) + Vector2.UP.rotated(j * PI / 5) * (13 if j % 2 == 0 else 6))
		panel.draw_colored_polygon(points, GOLD if i < state.stars else Color("58452e"))
	panel.draw_rect(Rect2(306, 66, 426, 30), Color("392b1d"))
	panel.draw_line(Vector2(310, 168), Vector2(728, 168), rim)
	if state.cost > 0:
		var fill := clampf(float(state.fragments) / state.cost, 0, 1)
		panel.draw_rect(Rect2(316, 207, 406, 7), Color("54412a"))
		panel.draw_rect(Rect2(316, 207, 406 * fill, 7), JADE if fill == 1 else GOLD)

func _text(value: String, x: int, y: int, px: int, ink := MUTED) -> void:
	var l := Label.new()
	l.text = value
	l.position = Vector2(x, y)
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", ink)
	panel.add_child(l)

func _button(key: String, title: String, x: int, y: int, width: int, callback: Callable, enabled := true) -> void:
	var b := Button.new()
	b.name = key
	b.text = title
	BoardSkin.chip(b, key == "Forge" and enabled)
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
	_text("神器锻造", 26, 10, 25, GOLD)
	_button("Refresh", "刷新", 604, 8, 80, GameApp.artifact_action)
	_button("Close", "×", 696, 8, 44, queue_free)
	if not s.has("stars"):
		_text(s.msg, 258, 158, 20)
		return
	_text("曜金之心", 166, 17, 18)
	_text("已装备" if s.equipped else ("未装备" if s.stars else "未合成"), 124, 306, 18, JADE if s.equipped else MUTED)
	_text("装备加成", 316, 69, 17, GOLD)
	_text("当前 %d 星" % s.stars, 460, 69, 17)
	if s.cost:
		_text("锻造后 %d 星" % (s.stars + 1), 556, 69, 17, JADE)
		_text("增量", 678, 69, 17, JADE)
	else:
		_text("已满星", 652, 69, 17, GOLD)
	for i in 2:
		var amount: int = [s.attack, s.defense][i]
		var y := 103 + i * 32
		_text(["物攻 / 魔攻", "物理防御"][i], 316, y, 18)
		_text("+%d" % (amount * s.stars), 468, y, 20, GOLD)
		if s.cost:
			_text("+%d" % (amount * (s.stars + 1)), 575, y, 20, JADE)
			_text("+%d" % amount, 678, y, 18, JADE)
	if s.cost:
		var balance := int(s.fragments) - int(s.cost)
		_text("神器碎片   %d / %d" % [s.fragments, s.cost], 316, 174, 18, GOLD)
		_text("锻造后余 %d 枚" % balance if balance >= 0 else "还差 %d 枚" % -balance, 575, 174, 17, JADE if balance >= 0 else Color("ffab87"))
		_text("普通地图击杀怪物  ·  %d%% 掉落 1 枚（试炼、团本除外）" % s.drop, 316, 221, 15)
	else:
		_text("剩余碎片   %d 枚" % s.fragments, 316, 174, 18, GOLD)
		_text("已达最高星级，不再掉落碎片", 316, 221, 16)
	_button("Forge", ("升星" if s.stars else "合成神器") if s.cost else "已满星", 316, 257, 197, GameApp.artifact_action.bind("upgrade" if s.stars else "combine", s), s.cost > 0 and s.fragments >= s.cost)
	_button("Equip", "卸下" if s.equipped else "装备", 525, 257, 197, GameApp.artifact_action.bind("unequip" if s.equipped else "equip", s), s.stars > 0)
	var hint := "属性已生效 · 卸下保留星级" if s.equipped else "装备后属性生效"
	if not s.stars: hint = "合成后需装备才生效"
	_text(hint, 316, 311, 16, JADE)
	if s.msg: _text(s.msg, 316, 17, 16, GOLD)
