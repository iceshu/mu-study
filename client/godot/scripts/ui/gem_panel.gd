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
var insert: Button
var remove_gem: Button
var combine: Button
var pending := false
var counts := {}
var message := "强化或卓越可解锁宝石孔 · 拆卸完整返还"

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
	money = label_at("",Rect2(477,6,218,40))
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
		refresh())
	for i in 3:
		var b := button("",Rect2(22+118*i,146,108,84),choose_hole.bind(i))
		b.draw.connect(draw_stone.bind(b, Vector2(54,26)))
		holes.append(b)
	note = label_at("",Rect2(22,234,355,36),14,MUTED)
	label_at("宝石背包",Rect2(410,59,125,30))
	label_at("同种同阶  3 合 1",Rect2(619,59,135,30),14,MUTED)
	place(scroll,Rect2(410,94,334,176))
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.add_child(list)
	insert = button("镶嵌宝石",Rect2(22,295,143,46),submit.bind("socket"))
	MuTheme.apply_chrome_button(insert,"primary")
	remove_gem = button("",Rect2(175,295,191,46),submit.bind("unsocket"))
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
	refresh()

func sync() -> void:
	pending = false
	refresh()

func result(payload: Dictionary) -> void:
	message = str(payload.get("msg",""))
	if not payload.get("ok",false): pending = false
	refresh()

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
	note.text = message
	for child in list.get_children():
		list.remove_child(child)
		child.queue_free()
	if not counts.has(gem): gem = 0 if counts.is_empty() else counts.keys()[0]
	if counts.is_empty():
		var empty := Label.new()
		empty.text = "暂无宝石 · 挑战首领、万魔塔或副本"
		empty.add_theme_font_size_override("font_size",15)
		list.add_child(empty)
	for id in counts:
		var b := Button.new()
		style(b,id==gem,tint_of(id).lightened(0.35))
		b.custom_minimum_size.y = 41
		b.text = "      %s    × %d    %s" % [ServerRules.item_name(id),counts[id],ItemAttrView.gem_bonus(id)]
		b.set_meta("tint",tint_of(id))
		b.draw.connect(draw_stone.bind(b,Vector2(25,21)))
		b.pressed.connect(select_gem.bind(id))
		list.add_child(b)
	insert.disabled = pending or not gem or ids.size() >= cap
	remove_gem.text = "拆卸  ·  %d 金币" % inv.unsocket_gold
	remove_gem.disabled = pending or ids.is_empty() or inv.gold < inv.unsocket_gold
	var tier := int(ServerRules.item_data(gem).get("gem",{}).get("tier",0))
	combine.disabled = pending or tier >= 5 or counts.get(gem,0) < 3
	combine.text = "已达最高阶" if tier >= 5 else ("合成  ·  " + ServerRules.item_name(gem+1) if gem else "合成")

func submit(action: String) -> void:
	if pending: return
	var item: Dictionary = GameApp.inventory.bag.get(slot,{})
	var id := gem
	if action == "unsocket":
		var ids := ItemAttrView.gems(item)
		if index >= ids.size(): return
		id = ids[index]
	pending = not GameApp.offline and GameApp.client.is_open()
	GameApp.send_gem({"action":action,"slot":slot,"itemId":int(item.get("tplId",0)),"gemId":id,"index":index})
	if pending: refresh()
