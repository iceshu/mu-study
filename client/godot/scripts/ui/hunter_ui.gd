extends Control

const BoardSkin =  preload("res://scripts/ui/hud_panel_style.gd")
const MU = preload("res://scripts/ui/mu_theme.gd")
const DESIGN := Vector2(800, 364)
const GOLD := Color("f4cc78")
const SOFT := Color("cfbea3")
const JADE := Color("87dbc2")
var panel := Control.new()

func _ready() -> void:
	name = "HunterUI"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	panel.size = DESIGN
	panel.draw.connect(_draw_board)
	add_child(panel)
	resized.connect(_fit)
	_fit()
	GameApp.hunter_changed.connect(refresh)
	refresh()
	GameApp.request_hunter()

func _fit() -> void:
	var factor := minf(1.45, minf((size.x - 16) / DESIGN.x, (size.y - 16) / DESIGN.y))
	panel.scale = Vector2.ONE * factor
	panel.position = (size - DESIGN * factor) / 2

func _draw_board() -> void:
	BoardSkin.draw_window(panel, Rect2(Vector2.ZERO, DESIGN))
	var s: Dictionary = GameApp.hunter
	if s.is_empty(): return
	for i in 3:
		var y := 96 + 70 * i
		var hunt: Dictionary = s.hunts[i]
		var ink := JADE if s.kills >= hunt.goal else GOLD
		for x in [18, 406]:
			panel.draw_style_box(MU._flat_box(Color("231f1a"), Color("59472d"), 1, 4), Rect2(x, y, 376, 64))
		panel.draw_rect(Rect2(19, y + 4, 3, 56), ink)
		panel.draw_rect(Rect2(34, y + 56, 218, 3), Color("514536"))
		panel.draw_rect(Rect2(34, y + 56, 218 * minf(1, float(s.kills) / hunt.goal), 3), ink)
		var path: String = "res://assets/ui/icons/item_%d.png" % s.shop[i].id
		if ResourceLoader.exists(path):
			panel.draw_texture_rect(load(path), Rect2(415, y + 8, 48, 48), false)

func _label(value: String, x: int, y: int, px: int, ink: Color) -> void:
	var l := Label.new()
	l.text = value
	l.position = Vector2(x, y)
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", ink)
	panel.add_child(l)

func _button(title: String, x: int, y: int, width: int, key: String, callback: Callable, enabled := true) -> void:
	var b := Button.new()
	b.name = key
	b.text = title
	BoardSkin.chip(b, enabled)
	b.add_theme_font_size_override("font_size", 16)
	b.position = Vector2(x, y)
	b.size = Vector2(width, 44)
	b.disabled = not enabled
	b.pressed.connect(callback)
	panel.add_child(b)

func refresh() -> void:
	for child in panel.get_children():
		panel.remove_child(child)
		child.queue_free()
	panel.queue_redraw()
	_label("猎人公会", 24, 11, 24, GOLD)
	_button("刷新", 650, 8, 76, "info", GameApp.request_hunter)
	_button("×", 738, 8, 44, "close", queue_free)
	var s: Dictionary = GameApp.hunter
	if s.is_empty():
		_label("连接服务器后查看公会", 308, 164, 18, SOFT)
		return
	_label("◆  " + s.rank, 154, 15, 19, GOLD)
	var target: String = " / %d" % s.next if s.next else " · 满阶"
	_label("声望  %d" % s.points + target, 286, 17, 16, SOFT)
	_label("猎印  %d" % s.tokens, 503, 15, 18, JADE)
	_label("每周追猎", 22, 62, 18, GOLD)
	_label("冰风谷  ·  雪人王", 248, 65, 15, SOFT)
	_label("公会商店", 410, 62, 18, GOLD)
	_label("每次兑换 1 颗", 670, 65, 15, SOFT)
	for i in 3:
		var y := 96 + 70 * i
		var h: Dictionary = s.hunts[i]
		var done: bool = s.kills >= h.goal
		_label("击败精英     %d / %d" % [mini(s.kills, h.goal), h.goal], 34, y + 4, 17, JADE if done else MU.TEXT_MAIN)
		_label("猎印 +%d    声望 +%d" % [h.tokens, h.points], 34, y + 29, 15, SOFT)
		var title := "已领取" if s.claimed[i] else ("领取" if done else "追猎中")
		_button(title, 277, y + 10, 105, "claim_%d" % i, GameApp.request_hunter.bind("claim", i + 1, s.week), done and not s.claimed[i])
		var o: Dictionary = s.shop[i]
		var left := int(o.limit - s.bought[i])
		_label(o.name, 472, y + 6, 17, MU.TEXT_MAIN)
		_label("%d 猎印    周余 %d/%d" % [o.cost, left, o.limit], 472, y + 32, 15, SOFT)
		var locked: bool = s.tier < o.tier
		title = o.rank if locked else ("售罄" if not left else ("猎印不足" if s.tokens < o.cost else "兑换"))
		_button(title, 665, y + 10, 105, "buy_%d" % i, GameApp.request_hunter.bind("buy", i + 1, s.week, s.bought[i]), not locked and left > 0 and s.tokens >= o.cost)
	_label(s.msg if s.msg else "自动累计精英击杀，悬赏与追猎共享声望", 24, 316, 15, GOLD)
	_label("北京时间周一 0 点重置追猎和限购", 541, 317, 14, SOFT)
