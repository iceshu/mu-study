extends Control

const BoardSkin = preload("res://scripts/ui/hud_panel_style.gd")
const MU = preload("res://scripts/ui/mu_theme.gd")
const DESIGN := Vector2(800, 364)
const GOLD := Color("f4cc78")
const SOFT := Color("cfbea3")
const JADE := Color("87dbc2")
var panel := Control.new()
var selected := -1

func _select(index: int) -> void:
	selected = index
	_rebuild()

func _rank_progress(s: Dictionary) -> float:
	if not s.next: return 1.0
	var step := float(s.next) / (int(s.tier) + 1)
	return clampf(1.0 - (s.next - s.points) / step, 0, 1)

func _promotion(s: Dictionary, points: int) -> String:
	if not s.next: return "已满阶"
	var ranks: Array = s.get("ranks", [])
	var target := int(s.tier) + 1
	if points < s.next:
		var rank_name: String = ranks[target] if target < ranks.size() else "下阶"
		return "距%s差 %d" % [rank_name, s.next - points]
	var step := float(s.next) / target
	if ranks.is_empty(): return "可晋阶"
	return "升至" + str(ranks[mini(int(points / step), ranks.size() - 1)])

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
	panel.draw_rect(Rect2(245, 43, 266, 4), Color("514536"))
	panel.draw_rect(Rect2(245, 43, 266 * _rank_progress(s), 4), GOLD)
	panel.draw_line(Vector2(20, 306), Vector2(780, 306), Color("806334"))
	for i in 3:
		var y := 96 + 70 * i
		var hunt: Dictionary = s.hunts[i]
		var ink := SOFT if s.claimed[i] else (JADE if s.kills >= hunt.goal else GOLD)
		for x in [18, 406]:
			panel.draw_style_box(MU._flat_box(Color("231f1a"), Color("59472d"), 1, 4), Rect2(x, y, 376, 64))
		if selected == i:
			panel.draw_style_box(MU._flat_box(Color("393020"), GOLD, 1, 4), Rect2(18, y, 376, 64))
		panel.draw_rect(Rect2(19, y + 4, 3, 56), ink)
		panel.draw_rect(Rect2(34, y + 56, 218, 3), Color("514536"))
		panel.draw_rect(Rect2(34, y + 56, 218 * minf(1, float(s.kills) / hunt.goal), 3), ink)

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
	selected = -1
	var s: Dictionary = GameApp.hunter
	if not s.is_empty():
		for i in 3:
			if not s.claimed[i]:
				selected = i
				break
	_rebuild()

func _rebuild() -> void:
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
	_label(s.rank, 144, 15, 19, GOLD)
	_label("声望 %d" % s.points + (" / %d" % s.next if s.next else ""), 245, 13, 16, MU.TEXT_MAIN)
	_label(_promotion(s, s.points), 370, 13, 15, GOLD)
	_label("猎印  %d" % s.tokens, 535, 15, 18, JADE)
	_label("周契约", 22, 62, 18, GOLD)
	_label("冰风谷 · 雪人王   本周 %d 只（首领不计）" % s.kills, 100, 65, 15, SOFT)
	_label("公会商店", 410, 62, 18, GOLD)
	_label("每次兑换 1 颗", 670, 65, 15, SOFT)
	for i in 3:
		var y := 96 + 70 * i
		var h: Dictionary = s.hunts[i]
		var done: bool = s.kills >= h.goal
		_label("击败精英    %d / %d" % [mini(s.kills, h.goal), h.goal], 34, y + 4, 17, SOFT if s.claimed[i] else (JADE if done else MU.TEXT_MAIN))
		_label("猎印 +%d    声望 +%d" % [h.tokens, h.points], 34, y + 29, 15, SOFT)
		if not s.claimed[i]:
			var preview := Button.new()
			preview.name = "preview_%d" % i
			preview.flat = true
			preview.position = Vector2(24, y + 2)
			preview.size = Vector2(242, 60)
			preview.pressed.connect(_select.bind(i))
			panel.add_child(preview)
			_label("预览中" if selected == i else "预览", 204, y + 15, 14, GOLD)
		var title: String = "已领取" if s.claimed[i] else ("领取" if done else "还差 %d 只" % (h.goal - s.kills))
		_button(title, 277, y + 10, 105, "claim_%d" % i, GameApp.request_hunter.bind("claim", i + 1, s.week), done and not s.claimed[i])
		var o: Dictionary = s.shop[i]
		var path: String = "res://assets/ui/icons/item_%d.png" % o.id
		if ResourceLoader.exists(path):
			var icon := TextureRect.new()
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.texture = load(path)
			icon.position = Vector2(415, y + 8)
			icon.size = Vector2(48, 48)
			panel.add_child(icon)
		var left := int(o.limit - s.bought[i])
		_label(o.name, 472, y + 6, 17, MU.TEXT_MAIN)
		_label("周余 %d/%d" % [left, o.limit], 588, y + 8, 14, SOFT)
		var delta := int(s.tokens - o.cost)
		var balance := "兑后余 %d" % delta if delta >= 0 else "还缺 %d" % -delta
		_label("%d 猎印" % o.cost + ("  ·  " + balance if left else ""), 472, y + 32, 15, SOFT)
		var locked: bool = s.tier < o.tier
		title = "需" + str(o.rank) if locked else ("售罄" if not left else ("猎印不足" if s.tokens < o.cost else "兑换"))
		_button(title, 665, y + 10, 105, "buy_%d" % i, GameApp.request_hunter.bind("buy", i + 1, s.week, s.bought[i]), not locked and left > 0 and s.tokens >= o.cost)
	var forecast := "本周契约奖励已全部领取"
	if selected >= 0:
		var reward: Dictionary = s.hunts[selected]
		var points := int(s.points + reward.points)
		forecast = "仅领 %d 只档后    猎印 %d    声望 %d    %s" % [reward.goal, s.tokens + reward.tokens, points, _promotion(s, points)]
	_label(forecast, 24, 309, 16, JADE)
	_label(s.msg if s.msg else "自动累计击杀 · 与悬赏共享声望", 24, 333, 14, GOLD)
	_label("北京周一 0 点重置契约与限购，未领奖励失效", 488, 333, 14, SOFT)
