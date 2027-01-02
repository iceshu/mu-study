extends VBoxContainer

const Chrome = preload("res://scripts/ui/mu_theme.gd")
var slot := -1
var lock := ""
var revision := ""
var busy := false
var awaiting_sync := false
var notice := ""
var options: Array = []
var action_button: Button

func _ready() -> void:
	size_flags_vertical = SIZE_EXPAND_FILL
	GameApp.reforge_result.connect(result)
	GameApp.inventory.changed.connect(synced)

func line(parent: Node, text: String, color := Chrome.TEXT_MAIN, font := 16) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.size_flags_horizontal = SIZE_EXPAND_FILL
	l.add_theme_color_override("font_color", color)
	l.add_theme_font_size_override("font_size", font)
	parent.add_child(l)
	return l

func btn(parent: Node, text: String, fn: Callable, primary := false) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(48,44)
	b.text = text
	b.disabled = busy
	b.add_theme_color_override("font_color",Chrome.GOLD_HI)
	var face := Chrome.card_style(primary)
	face.bg_color = Color("654013") if primary else Color("191716")
	b.add_theme_stylebox_override("normal",face)
	b.add_theme_stylebox_override("disabled",Chrome.button_box("disabled"))
	b.add_theme_stylebox_override("hover",Chrome.button_box("hover"))
	b.add_theme_stylebox_override("pressed",Chrome.button_box("pressed"))
	b.pressed.connect(fn)
	parent.add_child(b)
	return b

func row() -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation",10)
	add_child(h)
	return h

func card(parent: Node, title: String, highlight: bool) -> VBoxContainer:
	var p := PanelContainer.new()
	p.size_flags_horizontal = SIZE_EXPAND_FILL
	var style := Chrome.card_style(highlight)
	style.bg_color = Color("201b12") if highlight else Color("101012")
	p.add_theme_stylebox_override("panel",style)
	parent.add_child(p)
	var v := VBoxContainer.new()
	p.add_child(v)
	line(v,title,Chrome.TEXT_GOLD)
	return v

func cycle(step: int) -> void:
	slot = options[posmod(options.find(slot)+step,options.size())]
	notice = ""
	refresh()

func toggle(code: String) -> void:
	lock = "" if lock == code else code
	notice = ""
	refresh()

func refresh() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var bag: Dictionary = GameApp.inventory.bag
	options = bag.keys().filter(func(i): return bag[i].has("reforge"))
	if options.is_empty():
		line(self,"背包中没有卓越装备 · 请先卸下已穿戴的装备",Chrome.TEXT_SUB).size_flags_vertical = SIZE_EXPAND_FILL
		return
	if not options.has(slot): slot = options[0]
	var item: Dictionary = bag[slot]
	var view: Dictionary = item.reforge
	var key := "%d:%s" % [slot,view.token]
	if key != revision:
		revision = key
		lock = view.get("lock", "")
	var current: Array = ItemAttrView.parse_exc(item).excellent
	var rolled: Array = view.get("pending",[])
	var preview := not rolled.is_empty()
	var selector := row()
	btn(selector,"◀",cycle.bind(-1)).disabled = busy or options.size()==1
	var path := "res://assets/ui/icons/item_%d.png" % int(item.tplId)
	if ResourceLoader.exists(path):
		var icon := TextureRect.new()
		icon.texture = load(path)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.custom_minimum_size.x = 44
		selector.add_child(icon)
	line(selector,"%s    ·    %d / %d" % [ItemAttrView.title_info(item).text,options.find(slot)+1,options.size()],Chrome.ATTR_EXCELLENT,19)
	line(selector,"幸运值  %d / %d" % [view.pity,view.pityCap],Chrome.TEXT_GOLD)
	btn(selector,"▶",cycle.bind(1)).disabled = busy or options.size()==1
	var compare := row()
	compare.size_flags_vertical = SIZE_EXPAND_FILL
	var left := card(compare,"当前属性",false)
	var right := card(compare,"洗练预览",preview)
	for code in current:
		var title: String = ItemAttrView.EXC_LABELS.get(code,code)
		if preview or current.size()==1:
			line(left,("[锁]  " if lock==code else "")+title,Chrome.TEXT_MAIN,15).size_flags_vertical = SIZE_EXPAND_FILL
		else:
			var b := btn(left,("已锁定  ·  " if lock==code else "锁定  ·  ")+title,toggle.bind(code),lock==code)
			b.add_theme_font_size_override("font_size",14)
	if preview:
		for code in rolled:
			var text: String = ItemAttrView.EXC_LABELS.get(code,code)
			line(right,("[锁]  " if lock==code else "")+text,Chrome.TEXT_MAIN if current.has(code) else Chrome.ATTR_EXCELLENT,15).size_flags_vertical = SIZE_EXPAND_FILL
	else:
		line(right,"未出高阶属性时，幸运值提升\n幸运值越高，高阶属性概率越高",Chrome.TEXT_MUTED,15).size_flags_vertical = SIZE_EXPAND_FILL
	var actions := HBoxContainer.new()
	var mult := 1 if lock.is_empty() else int(view.lockMultiplier)
	var gold := int(view.gold)*mult
	var count := int(view.count)*mult
	var owned := 0
	for it in bag.values():
		if int(it.tplId)==int(view.jewel): owned += int(it.count)
	var poor: bool = GameApp.inventory.gold < gold or owned < count
	if preview:
		var price := "重洗覆盖预览 · %d 金币 + %s ×%d" % [gold,ServerRules.item_name(int(view.jewel)),count]
		line(self,"等待服务器…" if busy else price + ("（材料不足）" if poor else ""),Chrome.TEXT_WARN if poor else Chrome.TEXT_SUB,15)
		btn(actions,"保留原属性",submit.bind("keep")).size_flags_horizontal = SIZE_EXPAND_FILL
		var again := btn(actions,"锁定重洗" if lock else "再次洗练",submit.bind("reroll"))
		again.size_flags_horizontal = SIZE_EXPAND_FILL
		again.disabled = busy or poor
		action_button = btn(actions,"确认替换",submit.bind("confirm"),true)
	else:
		var cost := "消耗  %d 金币（持有 %d）    ·    %s ×%d（持有 %d）" % [gold,GameApp.inventory.gold,ServerRules.item_name(int(view.jewel)),count,owned]
		line(self,notice if notice else cost,Chrome.TEXT_WARN if poor or notice else Chrome.TEXT_SUB,15)
		if current.size()>1: line(actions,"最多锁定 1 条 · 费用 ×%d" % view.lockMultiplier,Chrome.TEXT_MUTED,14)
		action_button = btn(actions,"消耗材料并预览",submit.bind("preview"),true)
		action_button.disabled = busy or poor
	action_button.size_flags_horizontal = SIZE_EXPAND_FILL
	add_child(actions)

func submit(action: String) -> void:
	if busy: return
	var item: Dictionary = GameApp.inventory.bag[slot]
	busy = GameApp.send_reforge({"slot":slot,"itemId":item.tplId,"action":action,"token":item.reforge.token,"lock":lock})
	notice = "等待服务器…" if busy else "未连接服务器"
	refresh()

func result(p: Dictionary) -> void:
	if not busy or int(p.get("slot",-1))!=slot: return
	awaiting_sync = p.get("ok",false)
	busy = awaiting_sync
	notice = p.get("msg","")
	if not busy:
		GameApp.toast.emit(notice)
		notice = ""
		refresh()

func synced() -> void:
	if awaiting_sync:
		busy = false
		awaiting_sync = false
		notice = ""
	if not busy and visible:
		refresh()
