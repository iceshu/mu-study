extends Control

const MU = preload("res://scripts/ui/mu_theme.gd")
const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const DESIGN := Vector2(800, 372)
var panel := Control.new()
var state := {}
var busy := false
var message := ""
var deadline := 0
var left := 0
var home: Button
var visit: Button
var buy: Button
var rest: Button
var items: Array[Button] = []

func _ready() -> void:
	name = "HousingUI"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(panel)
	panel.size = DESIGN
	panel.draw.connect(_paint)
	resized.connect(_fit)
	_fit()
	home = _button("我的住宅", 489, 7, 106, _request.bind("info"))
	visit = _button("访友  ›", 604, 7, 121, _visit)
	MU.apply_close_button(_button("✕", 738, 7, 44, queue_free))
	buy = _button("", 24, 207, 328, _upgrade)
	rest = _button("", 24, 283, 328, _request.bind("rest"))
	for i in 6:
		items.append(_button("", 604, 68 + i * 49, 172, _toggle.bind(i)))
	GameApp.housing_changed.connect(_reply)
	_request("info")

func _button(caption: String, x: int, y: int, width: int, action: Callable) -> Button:
	var b := Button.new()
	panel.add_child(b)
	PanelSkin.chip(b, true)
	b.add_theme_font_override("font", MU.body_font())
	b.add_theme_font_size_override("font_size", 16)
	b.text = caption
	b.position = Vector2(x, y)
	b.size = Vector2(width, 44)
	b.pressed.connect(action)
	return b

func _fit() -> void:
	var factor := minf(1.5, minf((size.x - 16) / DESIGN.x, (size.y - 16) / DESIGN.y))
	panel.scale = Vector2.ONE * factor
	panel.position = (size - DESIGN * factor) * 0.5

func _request(action: String, id := 0, peer := "") -> void:
	if busy: return
	busy = true
	_refresh()
	GameApp.housing_action(action, id, peer)

func _visit() -> void:
	var names: Array = state.friends
	_request("info", 0, names[(names.find(state.peer) + 1) % names.size()])

func _upgrade() -> void:
	_request("buy", int(state.house.tier) + 1)

func _placed(i: int) -> bool:
	return (int(state.house.placed) & (1 << i)) != 0

func _toggle(i: int) -> void:
	_request("remove" if _placed(i) else "place", i + 1)

func _reply(data: Dictionary) -> void:
	busy = false
	message = data.get("msg", "")
	state = data if data.has("house") else {}
	left = int(data.get("left", 0))
	deadline = Time.get_ticks_msec() + left * 1000
	_refresh()

func _process(_delta: float) -> void:
	if left <= 0: return
	var seconds := maxi(0, ceili((deadline - Time.get_ticks_msec()) / 1000.0))
	if seconds != left:
		left = seconds
		_refresh()

func _count() -> int:
	var n := 0
	for i in items.size():
		if _placed(i): n += 1
	return n

func _refresh() -> void:
	panel.queue_redraw()
	home.disabled = busy
	visit.disabled = busy or state.is_empty() or state.friends.is_empty()
	var own: bool = not state.is_empty() and state.peer == ""
	buy.visible = own
	rest.visible = own
	for b in items: b.visible = own
	if state.is_empty(): return
	var tier := int(state.house.tier)
	var slots := int(state.tiers[tier - 1].slots) if tier else 0
	var full := _count() >= slots
	buy.disabled = true
	buy.text = "住宅已满级"
	if tier < state.tiers.size():
		var next: Dictionary = state.tiers[tier]
		buy.text = "%s%s   /   %d 金币" % ["升级" if tier else "购置", next.name, next.price]
		if state.gold < next.price:
			buy.text = "%s · 还差 %d 金币" % [next.name, next.price - state.gold]
		buy.disabled = busy or state.gold < next.price
	rest.text = "休息   ·   持续 %d 秒" % state.seconds if not left else "休息中  +%d%%    %02d:%02d" % [state.bonus, left / 60, left % 60]
	if not tier: rest.text = "入住后可休息"
	rest.disabled = busy or not tier or left > 0
	for i in items.size():
		var owned := (int(state.house.owned) & (1 << i)) != 0
		var price := int(state.furniture[i].price)
		var b := items[i]
		b.text = "收起" if _placed(i) else ("摆放" if owned else "购置摆放  /  %d" % price)
		if not _placed(i):
			if not tier: b.text = "入住后可摆放"
			elif full: b.text = "请先收起一件"
			elif not owned and state.gold < price: b.text = "还差 %d 金币" % (price - state.gold)
		b.disabled = busy or (not _placed(i) and (full or (not owned and state.gold < price)))
		PanelSkin.chip(b, not _placed(i))

func _text(x: int, y: int, caption: String, px: int, ink: Color, width := -1) -> void:
	panel.draw_string(MU.body_font(), Vector2(x,y), caption, HORIZONTAL_ALIGNMENT_LEFT, width, px, ink)

# Moonlit skyline; each upgrade adds a wing to the silhouette.
func _estate(tier: int) -> void:
	panel.draw_rect(Rect2(24,70,328,95), Color("182135"))
	panel.draw_circle(Vector2(288,104), 25, Color("fce1a1"))
	for i in 24:
		panel.draw_circle(Vector2(33 + (i * 83) % 309, 77 + (i * 11) % 39), 1, MU.GOLD_HI)
	for i in 15:
		var x := 37 + i * 21
		panel.draw_colored_polygon(PackedVector2Array([Vector2(x-12,165),Vector2(x,121+i*13%29),Vector2(x+12,165)]), Color("0c1019"))
	for i in tier:
		var x := [188,128,248][i] as int
		var y := 109 if i == 0 else 129
		panel.draw_rect(Rect2(x-29,y,58,165-y), Color("352925"))
		var roof := PackedVector2Array([Vector2(x-36,y+4),Vector2(x,y-31),Vector2(x+36,y+4)])
		panel.draw_colored_polygon(roof, Color("130f17"))
		panel.draw_polyline(roof, MU.GOLD_DIM, 2, true)
		for dx in [-17, 0, 17]:
			panel.draw_rect(Rect2(x+dx-4,y+11,8,13), MU.GOLD_HI)
	panel.draw_rect(Rect2(24,70,328,95), MU.GOLD_DIM, false)

func _paint() -> void:
	var box := Rect2(Vector2.ZERO, DESIGN)
	PanelSkin.draw_window(panel, box)
	MU.draw_gold_corners(panel, box.grow(-4), 18)
	_text(23,39,"家园住宅",25,MU.GOLD_HI)
	if state.is_empty():
		_text(295,190,message,18,MU.TEXT_SUB)
		return
	var own: bool = state.peer == ""
	var tier := int(state.house.tier)
	var current: Dictionary = state.tiers[tier - 1] if tier else {"name":"尚未入住", "slots":0, "bonus":0}
	_text(163,36,"金币   %d" % state.gold if own else "拜访   ·   " + state.peer,18,MU.TEXT_SUB,310)
	_estate(tier)
	_text(25,193,current.name,21,MU.GOLD_HI)
	_text(218,191,"家具摆放   %d / %d" % [_count(), current.slots],16,MU.TEXT_MAIN)
	if own:
		if tier < state.tiers.size():
			var next: Dictionary = state.tiers[tier]
			_text(285,35,"%s · %d 个摆位 / 基础 +%d%%" % ["升级" if tier else "入住", next.slots, next.bonus],14,MU.GOLD_HI,200)
		var label := "下次休息" if left else "休息加成"
		_text(30,274,"%s   ·   物理与魔法倍率 +%d%%" % [label, current.bonus + _count()] if tier else "先购置住宅，再摆放家具提高休息加成",16,MU.TEXT_OK)
		var hint := "每件摆放家具 +1%  ·  收起后可免费再摆"
		if left: hint = "休息中调整家具或升级，下次休息才生效"
		_text(26,351,message if message else hint,15,MU.TEXT_SUB,333)
	else:
		_text(26,252,"访客模式   /   仅可参观",18,MU.TEXT_SUB)
		_text(26,285,"返回我的住宅可布置家具、休息",16,MU.TEXT_MUTED)
	panel.draw_line(Vector2(369,70),Vector2(369,355),MU.GOLD_DIM)
	for i in items.size():
		var y := 96 + i * 49
		_text(390,y,"%02d" % (i + 1),15,MU.GOLD_DIM)
		_text(431,y,state.furniture[i].name,18,MU.TEXT_MAIN,105)
		var stored := own and (int(state.house.owned) & (1 << i)) != 0
		_text(537,y,"已摆放" if _placed(i) else ("已收起" if stored else "—"),15,MU.TEXT_OK if _placed(i) else MU.TEXT_MUTED)
		if i < 5: panel.draw_line(Vector2(390,y+18), Vector2(776,y+18),Color("504029"))
