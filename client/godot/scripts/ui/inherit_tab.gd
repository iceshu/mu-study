extends VBoxContainer

const Chrome = preload("res://scripts/ui/mu_theme.gd")
var slot := -1
var target := -1
var sockets := false
var busy := false
var awaiting_sync := false
var quote := {}
var status := ""
var action: Button
var transfer: Button

func _ready() -> void:
	size_flags_vertical = SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 8)
	GameApp.inherit_result.connect(result)

func choices(source: bool) -> Array[int]:
	var out: Array[int] = []
	var bag: Dictionary = GameApp.inventory.bag
	for key in bag:
		var tpl := ServerRules.item_data(int(bag[key].tplId))
		if tpl.get("type") != "equip" or tpl.get("slot") == "wings": continue
		if not source:
			if slot == key or not bag.has(slot): continue
			if tpl.slot != ServerRules.item_data(int(bag[slot].tplId)).slot: continue
		out.append(key)
	out.sort()
	return out

func cycle(source: bool, step: int) -> void:
	var ids := choices(source)
	if busy or ids.is_empty(): return
	var pick := ids[posmod(ids.find(slot if source else target) + step, ids.size())]
	if source: slot = pick
	else: target = pick
	refresh()

func refresh() -> void:
	quote.clear()
	if awaiting_sync:
		busy = false
		awaiting_sync = false
	else:
		status = ""
	var ids := choices(true)
	if not ids.has(slot): slot = -1 if ids.is_empty() else ids[0]
	ids = choices(false)
	if not ids.has(target): target = -1 if ids.is_empty() else ids[0]
	draw_tab()

func line(parent: Control, text: String, color: Color, font_size := 16) -> Label:
	var l := Label.new()
	l.text = text
	l.tooltip_text = text
	l.mouse_filter = MOUSE_FILTER_PASS
	l.clip_text = true
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.size_flags_horizontal = SIZE_EXPAND_FILL
	l.add_theme_color_override("font_color", color)
	l.add_theme_font_size_override("font_size", font_size)
	parent.add_child(l)
	return l

func button(parent: Control, text: String, callback: Callable) -> Button:
	var b := Button.new()
	Chrome.apply_chrome_button(b, "secondary")
	b.custom_minimum_size = Vector2(44,44)
	b.text = text
	b.disabled = busy
	b.pressed.connect(callback)
	parent.add_child(b)
	return b

func stats(it: Dictionary) -> String:
	if it.is_empty(): return "—"
	if int(it.count) == 0: return "销毁原装备及剩余属性"
	var attrs := ItemAttrView.parse_exc(it)
	var gems := ItemAttrView.gems(it).size()
	return "+%d  ·  卓越 %d  ·  种子孔 %d  ·  宝石 %d/%d" % [int(it.get("lvl",0)),attrs.excellent.size(),int(attrs.socket),gems,int(it.get("gemSlots",gems))]

func card(parent: Control, source: bool) -> void:
	var id := slot if source else target
	var it: Dictionary = GameApp.inventory.bag.get(id,{})
	var after: Dictionary = quote.get("source" if source else "target",{})
	var frame := PanelContainer.new()
	frame.size_flags_horizontal = SIZE_EXPAND_FILL
	frame.add_theme_stylebox_override("panel",Chrome._flat_box(Color("121013"),Color("977030"),1,5,9,6))
	parent.add_child(frame)
	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	frame.add_child(col)
	var row := HBoxContainer.new()
	col.add_child(row)
	var single := choices(source).size() < 2
	button(row,"‹",cycle.bind(source,-1)).disabled = busy or single
	var title := "原装备" if source else "目标装备"
	if id >= 0: title += "  /  %s  #%d" % [ServerRules.item_name(int(it.tplId)),id+1]
	line(row,title,Chrome.TEXT_GOLD,18)
	button(row,"›",cycle.bind(source,1)).disabled = busy or single
	line(col,"当前    " + stats(it),Chrome.TEXT_MAIN,15)
	var lost := not after.is_empty() and int(after.count)==0
	var inactive := ItemAttrView.gems(after).size() > int(after.get("gemSlots",3))
	line(col,"传承后    " + stats(after),Chrome.TEXT_WARN if lost or inactive else Chrome.TEXT_OK,15)
	var codes: PackedStringArray = []
	for code in ItemAttrView.parse_exc(after if not after.is_empty() else it).excellent:
		codes.append(ItemAttrView.exc_short(code))
	line(col,"  /  ".join(codes) if codes else "无卓越属性",Chrome.TEXT_SUB,14)

func draw_tab() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	var cards := HBoxContainer.new()
	cards.size_flags_vertical = SIZE_EXPAND_FILL
	cards.add_theme_constant_override("separation",12)
	add_child(cards)
	card(cards,true)
	card(cards,false)
	var hint := "选择同部位的背包装备，预览费用与传承结果。"
	if target < 0: hint = "请先将两件同部位的非翅膀装备放入背包。"
	var affordable := true
	if not quote.is_empty():
		var have := 0
		for it in GameApp.inventory.bag.values():
			if int(it.tplId)==int(quote.jewel): have += int(it.count)
		affordable = have >= int(quote.count) and GameApp.inventory.gold >= int(quote.gold)
		hint = "卓越上限 %d 条     /     金币 %d     +     %s × %d" % [int(quote.cap),int(quote.gold),ServerRules.item_name(int(quote.jewel)),int(quote.count)]
		if not affordable: hint += "   ·   金币或宝石不足"
		elif int(quote.source.count) == 0: hint += "   ·   原装备将销毁"
		elif ItemAttrView.gems(quote.source).size() > int(quote.source.get("gemSlots",3)):
			hint += "   ·   原装备超孔宝石将失效"
	if not status.is_empty(): hint = status
	line(self,hint,Chrome.TEXT_GOLD if affordable else Chrome.TEXT_WARN)
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation",12)
	add_child(footer)
	transfer = button(footer,"转移宝石与种子孔  ·  " + ("开" if sockets else "关"),toggle)
	transfer.size_flags_horizontal = SIZE_EXPAND_FILL
	action = button(footer,"预览传承" if quote.is_empty() else "确认传承",submit)
	Chrome.apply_chrome_button(action,"primary")
	action.size_flags_horizontal = SIZE_EXPAND_FILL
	action.disabled = busy or target < 0 or not affordable

func toggle() -> void:
	sockets = not sockets
	refresh()

func submit() -> void:
	if action.disabled: return
	var payload := {"action":"preview" if quote.is_empty() else "confirm","source":slot,"target":target,"sockets":sockets,"token":quote.get("token","")}
	busy = GameApp.send_inherit(payload)
	if busy:
		status = "等待服务器…"
		draw_tab()

func result(p: Dictionary) -> void:
	if not busy or awaiting_sync: return
	quote = p.get("preview",{})
	status = str(p.get("msg",""))
	awaiting_sync = bool(p.get("ok",false)) and quote.is_empty()
	busy = awaiting_sync
	draw_tab()
