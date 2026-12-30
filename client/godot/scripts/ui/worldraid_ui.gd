extends Control

const BoardSkin = preload("res://scripts/ui/hud_panel_style.gd")
const DESIGN := Vector2(780, 358)
const GOLD := Color("ffda91")
const SAND := Color("d7bd95")
const JADE := Color("76edc4")
var panel := Control.new()
var state := {}

func _ready() -> void:
	name = "WorldRaidUI"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	panel.size = DESIGN
	panel.draw.connect(_paint)
	add_child(panel)
	resized.connect(_fit)
	_fit()
	GameApp.worldraid_changed.connect(refresh)
	refresh({"msg":"正在查询世界团本…"})
	GameApp.worldraid_action()

func _fit() -> void:
	var factor := minf(1.55, minf((size.x - 20) / DESIGN.x, (size.y - 20) / DESIGN.y))
	panel.scale = Vector2.ONE * factor
	panel.position = (size - DESIGN * factor) / 2

func _paint() -> void:
	BoardSkin.draw_window(panel, Rect2(Vector2.ZERO, DESIGN))
	if not state.has("tiers"): return
	var center := Vector2(165, 169)
	var ember := Color("ff633c")
	for r in [108, 100, 78]:
		panel.draw_arc(center, r, 0, TAU, 96, Color(GOLD, 0.38), 1, true)
	for i in 32:
		panel.draw_circle(center + Vector2.UP.rotated(i * TAU / 32) * 104, 2 if i % 4 == 0 else 1, GOLD)
	# Mirrored facets of the horned war mask.
	for side in [-1, 1]:
		panel.draw_set_transform(center, 0, Vector2(side, 1))
		panel.draw_colored_polygon([Vector2(32,-30), Vector2(68,-52), Vector2(84,-92), Vector2(82,-28), Vector2(50,1)], Color("99632f"))
		panel.draw_colored_polygon([Vector2(32,-30), Vector2(68,-52), Vector2(84,-92), Vector2(71,-41)], GOLD)
		panel.draw_colored_polygon([Vector2(0,-76), Vector2(60,-20), Vector2(42,44), Vector2(0,89)], Color("633321"))
		panel.draw_colored_polygon([Vector2(0,-72), Vector2(58,-19), Vector2(0,9)], Color("d59847"))
		panel.draw_colored_polygon([Vector2(0,-61), Vector2(32,-21), Vector2(0,9)], Color("382022"))
		panel.draw_colored_polygon([Vector2(0,14), Vector2(56,-13), Vector2(0,76)], Color("160f13"))
		panel.draw_colored_polygon([Vector2(8,15), Vector2(42,1), Vector2(28,20)], ember if state.hp else SAND)
		panel.draw_line(Vector2(0,82), Vector2(42,33), GOLD, 2, true)
	panel.draw_set_transform(Vector2.ZERO)
	panel.draw_rect(Rect2(303, 107, 445, 10), Color("503824"))
	panel.draw_rect(Rect2(303, 107, 445 * float(state.hp) / state.max_hp, 10), ember)
	for i in state.tiers.size():
		var card := Rect2(303 + i * 113, 164, 106, 66)
		panel.draw_rect(card, Color("13332b") if i < state.tier else Color("18130f"))
		panel.draw_rect(card, JADE if i < state.tier else Color("715737"), false)

func _label(text: String, x: int, y: int, width: int, px: int, ink := SAND) -> void:
	var l := Label.new()
	l.position = Vector2(x, y)
	l.size.x = width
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
	for c in panel.get_children():
		panel.remove_child(c)
		c.queue_free()
	panel.queue_redraw()
	_label("世界团本", 20, 10, 134, 25, GOLD)
	_button("Refresh", "刷新", 618, 8, 80, GameApp.worldraid_action)
	_button("Close", "×", 712, 8, 44, queue_free)
	if not s.has("tiers"):
		_label(s.msg, 0, 160, 780, 19)
		return
	_label("跨盟共战   ·   每周一北京 0 点重置", 155, 17, 340, 16)
	_label("烬冠魔王" if s.hp else "魔王已败", 25, 286, 280, 24, GOLD)
	_label("全服生命", 290, 67, 124, 20, GOLD)
	_label("%d  /  %d" % [s.hp, s.max_hp], 430, 67, 320, 20)
	_label("我的贡献   %d" % s.damage, 296, 128, 162, 18, JADE)
	_label("达标即寄金币 · 绿色已发", 474, 130, 274, 16)
	for i in s.tiers.size():
		var t: Dictionary = s.tiers[i]
		_label("%d 贡献" % t.damage, 303+i*113, 169, 106, 16)
		_label("+%d" % t.gold, 303+i*113, 193, 106, 20, JADE if i < s.tier else GOLD)
	var left := int(s.limit - s.used)
	_label("剩余  %d / %d 次" % [left, s.limit], 300, 253, 192, 18)
	var action: String = "出击   ·   伤害 %d" % s.power if left else "次数已用完"
	_button("Strike", action if s.hp else "本周已击败", 508, 244, 240, GameApp.worldraid_action.bind(s.week, int(s.used)), s.hp > 0 and left > 0)
	_label(s.msg if s.msg else "贡献按实际伤害计算，刷新查看全服进度", 300, 301, 450, 16, GOLD)
