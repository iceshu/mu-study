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
var journal: Button
var reading := false
var tea_open := false
var tea: Button
var serve: Button
var collect: Button
var wishes: Array[Button] = []
const ROOMS := ["温室", "药房", "星阁"]
const PERKS := ["新种生长期 −10%", "新种收获药草 +2", "杂交种子产量翻倍"]

func _ready() -> void:
	name = "HousingUI"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(panel)
	panel.size = DESIGN
	panel.draw.connect(_paint)
	resized.connect(_fit)
	_fit()
	home = _button("我的住宅", 508, 7, 87, _request.bind("info"))
	visit = _button("访友  ›", 604, 7, 121, _visit)
	MU.apply_close_button(_button("✕", 738, 7, 44, queue_free))
	buy = _button("", 24, 207, 328, _upgrade)
	rest = _button("", 24, 283, 328, _request.bind("rest"))
	for i in 6:
		items.append(_button("", 604, 68 + i * 49, 172, _toggle.bind(i)))
	journal = _button("房间 · 留言簿", 375, 7, 126, _journal)
	tea = _button("茶会套装", 278, 7, 90, _tea)
	serve = _button("", 35, 247, 312, _serve)
	collect = _button("", 35, 300, 312, _request.bind("collect"))
	for i in 3:
		wishes.append(_button("", 382 + 134*i, 309, 130, _sign.bind(i)))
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

func _tea() -> void:
	reading = false
	tea_open = not tea_open
	_refresh()

func _serve() -> void:
	_request("serve" if state.peer == "" else "drink", 0, state.peer)

func _journal() -> void:
	tea_open = false
	reading = not reading
	_refresh()

func _sign(i: int) -> void:
	_request("sign", i+1, state.peer)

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
	journal.visible = state.has("greetings")
	if not journal.visible: reading = false
	journal.disabled = busy
	journal.text = "返回住宅" if reading else "房间 · 留言簿"
	for i in wishes.size():
		var wish := wishes[i]
		wish.visible = reading and not own
		if wish.visible:
			wish.text = state.greetings[i]
			wish.disabled = busy or state.signed or not state.house.tier
	tea.visible = state.has("drank")
	if not tea.visible: tea_open = false
	tea.disabled = busy
	tea.text = "返回住宅" if tea_open else "茶会套装"
	serve.visible = tea_open
	collect.visible = tea_open and own
	if tea_open:
		var cups := int(state.house.tea)
		serve.disabled = busy or not state.house.tier
		if own:
			serve.text = "还有 %d 杯 · 饮尽可续" % cups if cups else "泡三杯花茶  /  3 药草"
			serve.disabled = serve.disabled or cups > 0 or state.herbs < 3
			collect.text = "领取回礼  ·  花粉 ×%d" % state.house.tips
			collect.disabled = busy or not state.house.tips
		else:
			serve.text = "今日已饮茶" if state.drank else ("饮茶  ·  花粉 +1  友情点 +2" if cups else "主人尚未备茶")
			serve.disabled = serve.disabled or cups == 0 or state.drank
		if not state.house.tier: serve.text = "入住后开放茶会"
	buy.visible = own and not reading and not tea_open
	rest.visible = buy.visible
	for b in items: b.visible = buy.visible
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
	_text(163,36,"金币   %d" % state.gold if own else "拜访   ·   " + state.peer,16,MU.TEXT_SUB,110)
	if tea_open:
		_paint_tea(own)
		return
	if reading:
		_paint_journal(own, tier)
		return
	_estate(tier)
	_text(25,193,current.name,21,MU.GOLD_HI)
	_text(218,191,"家具摆放   %d / %d" % [_count(), current.slots],16,MU.TEXT_MAIN)
	if own:
		var label := "下次休息" if left else "休息加成"
		_text(30,274,"%s   ·   物理与魔法倍率 +%d%%" % [label, current.bonus + _count() + int(state.get("setBonus", 0))] if tier else "先购置住宅，再摆放家具提高休息加成",16,MU.TEXT_OK)
		var hint: String = "每件 +1%%  ·  套装额外 +%d%%  ·  收起可免费再摆" % state.get("setBonus", 0)
		if left: hint = "休息中调整家具或升级，下次休息才生效"
		_text(26,351,message if message else hint,15,MU.TEXT_SUB,333)
	else:
		_text(26,252,"访客模式   /   打开留言簿送祝福",18,MU.TEXT_SUB)
		_text(26,285,"返回我的住宅可布置家具、休息",16,MU.TEXT_MUTED)
	panel.draw_line(Vector2(369,70),Vector2(369,355),MU.GOLD_DIM)
	for i in items.size():
		var y := 96 + i * 49
		_text(390,y,"%02d" % (i + 1),15,MU.GOLD_DIM)
		_text(431,y,state.furniture[i].name,18,MU.TEXT_MAIN,105)
		var stored := own and (int(state.house.owned) & (1 << i)) != 0
		_text(537,y,"已摆放" if _placed(i) else ("已收起" if stored else "—"),15,MU.TEXT_OK if _placed(i) else MU.TEXT_MUTED)
		if i < 5: panel.draw_line(Vector2(390,y+18), Vector2(776,y+18),Color("504029"))

func _paint_tea(own: bool) -> void:
	var h: Dictionary = state.house
	_estate(int(h.tier))
	_text(30,193,"花茶  %d / 3 杯" % h.tea,20,MU.GOLD_HI)
	_text(184,192,"药草 %d  ·  花粉 %d" % [state.herbs,state.pollen],16,MU.TEXT_OK,168)
	_text(30,222,"最近饮茶  ·  " + h.lastGuest if h.lastGuest else "还没有好友来饮茶",16,MU.TEXT_SUB,320)
	if not own: _text(36,325,"每日一次  ·  主人也会收到 1 份花粉",16,MU.TEXT_SUB)
	_text(389,90,"家具套装   /   休息额外 +%d%%" % state.setBonus,20,MU.GOLD_HI)
	for i in 2:
		var y := 107 + 96*i
		var n := 0
		for j in 3:
			if _placed(i+j*2): n += 1
		panel.draw_rect(Rect2(385,y,389,85),Color("15302d") if n == 3 else Color("191b27"))
		_text(400,y+30,["星夜雅居","炉火映月"][i] + "    %d / 3" % n,18,MU.GOLD_HI)
		_text(624,y+30,"已激活  +2%" if n == 3 else "摆齐后  +2%",16,MU.TEXT_OK if n == 3 else MU.TEXT_SUB)
		for j in 3:
			var k := i+j*2
			_text(400+j*122,y+64,state.furniture[k].name,17,MU.TEXT_OK if _placed(k) else MU.TEXT_MUTED)
	_text(390,318,"拜访好友饮茶或待客领取花粉",16,MU.TEXT_SUB)
	_text(390,345,message if message else "家园 Lv.4 · 用花粉杂交曙光芙蓉",16,MU.GOLD_HI,385)

func _paint_journal(own: bool, tier: int) -> void:
	var level := int(state.house.level)
	_text(24,87,"家园 Lv.%d   /   住宅 %d 阶" % [level,tier],19,MU.GOLD_HI)
	for i in 3:
		var y := 101 + i*85
		var open := mini(level,tier) > i
		var active := open and _placed(i*2) and _placed(i*2+1)
		var status := "生效中" if active else ("待布置" if open else "需家园 Lv.%d · 住宅 %d 阶" % [i+1,i+1])
		panel.draw_rect(Rect2(23,y,331,78),Color("15302d") if active else Color("191b27"))
		_text(35,y+25,ROOMS[i],19,MU.GOLD_HI)
		_text(110,y+24,status,15,MU.TEXT_OK if active else MU.TEXT_SUB)
		_text(35,y+57,"%s＋%s" % [state.furniture[i*2].name,state.furniture[i*2+1].name],15,MU.TEXT_MAIN)
		_text(211,y+57,PERKS[i],15,MU.TEXT_OK if active else MU.TEXT_SUB)
	_text(389,87,"访客留言   /   最近六条",19,MU.GOLD_HI)
	var count := 0
	for note in state.house.book:
		if note.name == "": continue
		var y := 119 + count*30
		_text(390,y,note.day.right(5),14,MU.TEXT_SUB)
		_text(448,y,note.name,16,MU.GOLD_HI,139)
		_text(595,y,note.text,16,MU.TEXT_MAIN)
		count += 1
	if count == 0: _text(390,159,"还没有好友留下祝福",17,MU.TEXT_SUB)
	var hint := "拜访好友住宅，每天可送出一次祝福" if own else "选择一句祝福 · 每天限一次"
	if not own and state.signed: hint = "今天已经留言，明天再来吧"
	if not tier: hint = "入住后开放留言簿"
	_text(389,341 if own else 298,message if message else hint,15,MU.TEXT_SUB,385)
