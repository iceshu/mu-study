extends ColorRect

const GOLD := Color("f8d691")
const MUTED := Color("b7ac99")
const COLORS := {"atk":Color("ff6368"), "def":Color("56baff"), "hp":Color("47dfaa"), "crit":Color("c583ff")}
var slot := -1
var gem := 0
var index := 0
var frame := Panel.new()
var picker := OptionButton.new()
var list := VBoxContainer.new()
var scroll := ScrollContainer.new()
var holes: Array[Button] = []
var money: Label
var capacity: Label
var note: Label
var totals: Label
var preview: Label
var recommended := 0
var insert: Button
var remove_gem: Button
var extract_all: Button
var combine: Button
var pending := false
var counts := {}
var message := ""

func box(bg: Color, edge: Color, width := 1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = edge
	s.set_border_width_all(width)
	s.set_corner_radius_all(6)
	return s

func place(c: Control, rect: Rect2) -> void:
	frame.add_child(c)
	c.position = rect.position
	c.size = rect.size

func label_at(text: String, rect: Rect2, fs := 16, tint := GOLD) -> Label:
	var l := Label.new()
	l.text = text
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_color", tint)
	l.add_theme_font_size_override("font_size", fs)
	place(l, rect)
	return l

func style(b: Button, selected := false, tint := GOLD) -> void:
	b.focus_mode = FOCUS_NONE
	b.add_theme_font_size_override("font_size", 16)
	b.add_theme_color_override("font_color", tint)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_disabled_color", Color("867e71"))
	b.add_theme_stylebox_override("normal", box(Color("392a1c") if selected else Color("19191e"), GOLD if selected else Color("645038")))
	b.add_theme_stylebox_override("hover", box(Color("4b3420"), GOLD))
	b.add_theme_stylebox_override("pressed", box(Color("634329"), GOLD))
	b.add_theme_stylebox_override("disabled", box(Color("151519"), Color("39332c")))

func button(text: String, rect: Rect2, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	style(b)
	b.pressed.connect(cb)
	place(b, rect)
	return b

func _ready() -> void:
	z_index = 40
	color = Color(0.015,0.012,0.025,0.82)
	get_viewport().size_changed.connect(center)
	add_child(frame)
	frame.size = Vector2(764,356)
	frame.add_theme_stylebox_override("panel", box(Color("0e0e13"),Color("bd904e"),2))
	center()
	frame.draw.connect(func():
		for y in [52,282]:
			frame.draw_line(Vector2(20,y), Vector2(744,y), Color("705435"))
		frame.draw_line(Vector2(389,66),Vector2(389,268),Color("523e2b")))
	label_at("宝 石 镶 嵌", Rect2(22,6,180,40),23)
	totals = label_at("",Rect2(185,6,365,40),16,Color("9ee9ce"))
	money = label_at("",Rect2(553,6,142,40))
	money.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	button("×",Rect2(706,7,42,39),queue_free)
	label_at("背包装备",Rect2(22,59,130,30))
	capacity = label_at("",Rect2(164,59,202,30),14,MUTED)
	capacity.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	style(picker)
	picker.fit_to_longest_item = false
	place(picker,Rect2(22,94,344,42))
	picker.item_selected.connect(func(i):
		slot = picker.get_item_id(i)
		index = 0
		gem = 0
		message = ""
		refresh())
	for i in 3:
		var b := button("",Rect2(22+118*i,144,108,81),choose_hole.bind(i))
		b.draw.connect(draw_stone.bind(b, Vector2(54,26)))
		holes.append(b)
	note = label_at("",Rect2(22,230,355,46),14,MUTED)
	label_at("宝石背包",Rect2(410,59,125,30))
	label_at("同种同阶  3 合 1",Rect2(619,59,135,30),14,MUTED)
	preview = label_at("",Rect2(410,244,334,32),14,GOLD)
	place(scroll,Rect2(410,94,334,148))
	list.add_theme_constant_override("separation", 4)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.add_child(list)
	insert = button("镶嵌宝石",Rect2(22,295,143,46),submit.bind("socket"))
	MuTheme.apply_chrome_button(insert,"primary")
	remove_gem = button("",Rect2(175,295,191,46),submit.bind("unsocket"))
	extract_all = button("",Rect2(410,295,160,46),submit.bind("extractAll"))
	combine = button("",Rect2(410,295,334,46),submit.bind("combine"))
	GameApp.inventory.changed.connect(sync)
	GameApp.gem_result.connect(result)
	refresh()

func center() -> void:
	size = get_viewport_rect().size
	frame.position = ((size-frame.size)*0.5).floor()

func draw_stone(b: Button, p: Vector2) -> void:
	var tint: Color = b.get_meta("tint",Color("635643"))
	var rim := PackedVector2Array([Vector2(-15,-4),Vector2(-8,-12),Vector2(8,-12),Vector2(15,-4),Vector2(0,14)])
	for i in 5:
		var shade: float = [0.9,1.3,0.7,0.47,0.75][i]
		b.draw_colored_polygon(PackedVector2Array([p+Vector2(0,-3),p+rim[i],p+rim[(i+1)%5]]),tint*Color(shade,shade,shade,1))
		b.draw_line(p+rim[i],p+rim[(i+1)%5],tint.lightened(0.27),1.1,true)

static func icon_for(id: int) -> Texture2D:
	var tint := tint_of(id).to_html(false)
	var tier := int(ServerRules.item_data(id).gem.tier)
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64"><path d="M5 23L18 8H46L59 23L32 52Z" fill="#%s" stroke="#ffedc6" stroke-width="2"/><path d="M5 23L32 52L20 23L18 8Z M44 23L59 23L32 52Z" opacity=".48"/><path d="M18 8L20 23L32 9L44 23L46 8Z M20 23L32 52L44 23Z" fill="white" opacity=".35"/>' % tint
	for i in tier:
		svg += '<circle cx="%d" cy="58" r="2.5" fill="#ffdb80"/>' % [32 + 8*i - 4*(tier-1)]
	var image := Image.new()
	image.load_svg_from_string(svg + "</svg>")
	return ImageTexture.create_from_image(image)

static func tint_of(id: int) -> Color:
	return COLORS.get(ServerRules.item_data(id).get("gem",{}).get("stat",""), Color("594f40"))

func choose_hole(i: int) -> void:
	index = i
	refresh()

func select_gem(id: int) -> void:
	gem = id
	message = ""
	refresh()

func sync() -> void:
	pending = false
	refresh()

func result(payload: Dictionary) -> void:
	message = str(payload.get("msg",""))
	if not payload.get("ok",false): pending = false
	refresh()

func active_total(ids: Array[int], cap: int) -> String:
	var sums := {}
	for i in mini(ids.size(),cap):
		var data: Dictionary = ServerRules.item_data(ids[i]).get("gem", {})
		if not data.is_empty():
			sums[data.stat] = sums.get(data.stat,0) + int(data.value)
	var parts := PackedStringArray()
	for stat in sums:
		parts.append(ItemAttrView.gem_stat(stat,sums[stat]))
	return "本件合计   " + ("   ".join(parts) if parts.size() else "暂无加成")

func recommend(weapon: bool) -> int:
	var preference := ["atk","crit","hp","def"] if weapon else ["def","hp","crit","atk"]
	var best := 0
	var rank := -1
	for id in counts:
		var data: Dictionary = ServerRules.item_data(id).gem
		var score := (4 - preference.find(data.stat)) * 10 + int(data.tier)
		if score > rank:
			best = id
			rank = score
	return best

func refresh() -> void:
	var inv = GameApp.inventory
	money.text = "金币   %d" % inv.gold
	picker.clear()
	counts.clear()
	for key in inv.bag:
		var cell: Dictionary = inv.bag[key]
		var id := int(cell.tplId)
		if cell.has("gemSlots"):
			picker.add_item("  %s   +%d     ·   格 %d" % [ServerRules.item_name(id),int(cell.get("lvl",0)),int(key)+1],key)
		elif ServerRules.item_data(id).has("gem"):
			counts[id] = counts.get(id,0) + int(cell.count)
	picker.disabled = picker.item_count == 0
	if picker.disabled:
		picker.text = "请先将装备放入背包"
		slot = -1
	else:
		picker.select(maxi(0,picker.get_item_index(slot)))
		slot = picker.get_selected_id()
	var item: Dictionary = inv.bag.get(slot,{})
	var ids := ItemAttrView.gems(item)
	var cap := int(item.get("gemSlots",0))
	index = clampi(index,0,maxi(0,ids.size()-1))
	capacity.text = "已镶嵌  %d / %d 孔" % [ids.size(),cap]
	for i in 3:
		var b := holes[i]
		var filled := i < ids.size()
		var id := ids[i] if filled else 0
		style(b, filled and index == i, tint_of(id).lightened(0.3))
		b.disabled = not filled
		b.set_meta("tint",tint_of(id))
		var desc := ItemAttrView.gem_bonus(id) if i < cap else "未激活"
		b.text = "\n\n" + (desc if filled else ("空孔" if i < cap else "未解锁"))
		b.queue_redraw()
	totals.text = active_total(ids,cap)
	var weapon: bool = ServerRules.item_data(int(item.get("tplId",0))).get("slot","") == "weapon"
	recommended = recommend(weapon) if ids.size() < cap else 0
	var choices := counts.keys()
	if recommended:
		choices.erase(recommended)
		choices.push_front(recommended)
	if not counts.has(gem): gem = 0 if choices.is_empty() else choices.front()
	note.text = message
	if message.is_empty():
		if recommended:
			note.text = ("武器优先攻击、暴击" if weapon else "防具优先防御、生命") + " · 同属性优先高阶\n镶嵌后增加：" + ItemAttrView.gem_bonus(gem)
		elif ids.size() > cap:
			note.text = "未激活的宝石不计入合计，可拆卸返还"
		elif cap == 0:
			note.text = "强化或卓越可解锁宝石孔"
		else:
			note.text = "孔位已满 · 选中宝石可拆卸返还" if ids.size() == cap else "选择背包中的宝石进行镶嵌"
	for child in list.get_children():
		list.remove_child(child)
		child.queue_free()
	if counts.is_empty():
		var empty := Label.new()
		empty.text = "暂无宝石 · 挑战首领、万魔塔或副本"
		empty.add_theme_font_size_override("font_size",15)
		list.add_child(empty)
	for id in choices:
		var b := Button.new()
		style(b,id==gem,tint_of(id).lightened(0.35))
		b.custom_minimum_size.y = 34
		b.add_theme_font_size_override("font_size", 14)
		b.text = "         %s   ×%d   %s   %s" % [ServerRules.item_name(id),counts[id],ItemAttrView.gem_bonus(id),"推荐" if id == recommended else ""]
		b.set_meta("tint",tint_of(id))
		b.draw.connect(draw_stone.bind(b,Vector2(23,17)))
		b.pressed.connect(select_gem.bind(id))
		list.add_child(b)
	insert.disabled = pending or not gem or ids.size() >= cap
	remove_gem.text = "拆卸  ·  %d 金币" % inv.unsocket_gold
	remove_gem.disabled = pending or ids.is_empty() or inv.gold < inv.unsocket_gold
	extract_all.visible = ids.size() > 1
	var total: int = ids.size() * inv.unsocket_gold
	extract_all.text = "全拆 %d 颗 · %d 金币" % [ids.size(),total]
	extract_all.add_theme_font_size_override("font_size",14)
	extract_all.disabled = pending or inv.gold < total
	combine.position.x = 578 if extract_all.visible else 410
	combine.size.x = 166 if extract_all.visible else 334
	combine.add_theme_font_size_override("font_size",14 if extract_all.visible else 16)
	var tier := int(ServerRules.item_data(gem).get("gem",{}).get("tier",0))
	combine.disabled = pending or tier >= 5 or counts.get(gem,0) < 3
	combine.text = "已达最高阶" if tier >= 5 else ("合成 1 颗  ·  " + ServerRules.item_name(gem+1) if gem else "合成")
	if extract_all.visible and gem and tier < 5:
		combine.text = "合成 1 颗 · %d 阶" % (tier+1)
	preview.text = ""
	if tier > 0 and tier < 5:
		var n := int(counts[gem])
		if n < 3:
			preview.text = "还差 %d 颗同种同阶宝石" % (3-n)
		else:
			preview.text = "批量预览   %d 颗 → %d 阶 ×%d   ·   余 %d 颗" % [n-n%3,tier+1,floori(n/3.0),n%3]

func submit(action: String) -> void:
	if pending: return
	var item: Dictionary = GameApp.inventory.bag.get(slot,{})
	var id := gem
	if action == "unsocket":
		var ids := ItemAttrView.gems(item)
		if index >= ids.size(): return
		id = ids[index]
	pending = not GameApp.offline and GameApp.client.is_open()
	var request := {"action":action,"slot":slot,"itemId":int(item.get("tplId",0))}
	if action == "extractAll":
		request.expected = ItemAttrView.gems(item)
	else:
		request.merge({"gemId":id,"index":index})
	GameApp.send_gem(request)
	if pending: refresh()
