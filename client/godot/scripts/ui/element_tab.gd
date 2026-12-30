extends VBoxContainer

var slot := -1 # Preserve the workshop's bag selection; attune only the worn weapon.
var busy := false
var awaiting_sync := false
var selected := ""
var weapon := Label.new()
var choices := HBoxContainer.new()
var targets := Label.new()
var cost := Label.new()
var action := Button.new()
var notice := ""

func _ready() -> void:
	size_flags_vertical = SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 8)
	add_child(weapon)
	weapon.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	weapon.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	add_child(choices)
	choices.add_theme_constant_override("separation", 10)
	for key in ItemAttrView.ELEMENTS:
		var b := Button.new()
		b.name = key
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.custom_minimum_size.y = 84
		b.pressed.connect(choose.bind(key))
		b.draw.connect(draw_seal.bind(b, key))
		choices.add_child(b)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	add_child(scroll)
	targets.size_flags_horizontal = SIZE_EXPAND_FILL
	targets.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	targets.add_theme_constant_override("line_spacing", 5)
	scroll.add_child(targets)
	var footer := HBoxContainer.new()
	add_child(footer)
	footer.add_child(cost)
	cost.size_flags_horizontal = SIZE_EXPAND_FILL
	cost.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	footer.add_child(action)
	action.custom_minimum_size = Vector2(180, 46)
	action.add_theme_stylebox_override("normal", MuTheme.button_box("primary"))
	action.add_theme_stylebox_override("hover", MuTheme.button_box("hover"))
	action.pressed.connect(submit)
	GameApp.attune_result.connect(result)
	GameApp.inventory.changed.connect(synced)

func draw_seal(b: Button, key: String) -> void:
	var tint: Color = ItemAttrView.TINT[key]
	var center := Vector2(b.size.x / 2, 29)
	b.draw_circle(center, 22, Color(tint, 0.09))
	b.draw_arc(center, 21, 0, TAU, 48, Color(tint, 0.5), 1.2, true)
	b.draw_set_transform(center)
	match key:
		"fire":
			b.draw_colored_polygon(PackedVector2Array([Vector2(-2,-16),Vector2(10,0),Vector2(8,10),Vector2(0,15),Vector2(3,5),Vector2(-2,0),Vector2(-5,12),Vector2(-11,5),Vector2(-9,-6),Vector2(-5,-1)]), tint)
		"ice":
			for i in 6:
				b.draw_set_transform(center, i*TAU/6)
				b.draw_line(Vector2.ZERO, Vector2(0,-16), tint, 2, true)
				b.draw_polyline(PackedVector2Array([Vector2(-5,-12),Vector2(0,-7),Vector2(5,-12)]),tint,2,true)
		"lightning":
			b.draw_colored_polygon(PackedVector2Array([Vector2(8,-17),Vector2(-12,3),Vector2(-2,3),Vector2(-7,17),Vector2(12,-4),Vector2(2,-4)]),tint)
		"poison":
			b.draw_circle(Vector2(0,3),10,tint)
			b.draw_colored_polygon(PackedVector2Array([Vector2(0,-16),Vector2(-9,-1),Vector2(9,-1)]),tint)
			b.draw_arc(Vector2(0,3),6,0,1.6,12,Color.BLACK,2,true)
	b.draw_set_transform(Vector2.ZERO)
	b.draw_string(b.get_theme_font("font"),Vector2(0,74),ItemAttrView.ELEMENTS[key],HORIZONTAL_ALIGNMENT_CENTER,b.size.x,17,tint)

func choose(key: String) -> void:
	selected = key
	notice = ""
	refresh()

func refresh() -> void:
	var it: Dictionary = GameApp.inventory.equip.get("weapon", {})
	var view: Dictionary = it.get("attune", {})
	var current := ItemAttrView.affinity(it)
	if selected.is_empty(): selected = current if current != "" else "fire"
	for b in choices.get_children():
		var active: bool = b.name == selected
		var tint: Color = ItemAttrView.TINT[str(b.name)]
		var style := MuTheme._flat_box(Color("17151a").lerp(tint, 0.15 if active else 0.02), tint if active else Color("74583a"), 2 if active else 1)
		b.add_theme_stylebox_override("normal", style)
		b.add_theme_stylebox_override("hover", MuTheme._flat_box(style.bg_color,tint,2))
		b.disabled = busy or view.is_empty()
	weapon.text = "请先装备武器" if it.is_empty() else "主手  /  %s     ·     当前元素：%s" % [ItemAttrView.title_info(it).text, ItemAttrView.ELEMENTS.get(current,"未附魔")]
	targets.add_theme_color_override("font_color", ItemAttrView.TINT[selected])
	targets.text = "等待服务器提供附魔规则" if view.is_empty() else "%s克制   /   对以下怪物伤害 +%d%%\n%s" % [ItemAttrView.ELEMENTS[selected], view.bonus, "、".join(view.weakness[selected])]
	var price := int(view.get("gold",0))
	var poor: bool = GameApp.inventory.gold < price
	cost.text = notice if notice != "" else "持有  %d 金币" % GameApp.inventory.gold
	cost.add_theme_color_override("font_color",Color("ff9777") if poor else MuTheme.TEXT_GOLD)
	action.disabled = busy or view.is_empty() or poor or current == selected
	action.text = "无法附魔" if view.is_empty() else ("已附魔" if current == selected else "附魔 · %d 金币" % price)

func submit() -> void:
	if busy or action.disabled: return
	var view: Dictionary = GameApp.inventory.equip.weapon.attune
	busy = GameApp.send_attune({"element":selected,"token":view.token})
	notice = "等待服务器…" if busy else "未连接服务器"
	refresh()

func result(p: Dictionary) -> void:
	if not busy: return
	awaiting_sync = p.get("ok",false)
	busy = awaiting_sync
	notice = str(p.get("msg",""))
	refresh()

func synced() -> void:
	if awaiting_sync:
		busy = false
		awaiting_sync = false
	if visible: refresh()
