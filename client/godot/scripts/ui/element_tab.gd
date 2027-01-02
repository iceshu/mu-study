extends VBoxContainer

var slot := -1 # Preserve the workshop's bag selection; attune only the worn weapon.
var busy := false
var awaiting_sync := false
var selected := ""
var weapon := Label.new()
var choices := HBoxContainer.new()
var targets := Label.new()
var zone := Label.new()
var local_targets := {}
var total_targets := {}
var widest := 0
var equipped := ""
var shown_map := ""
var cost := Label.new()
var action := Button.new()
var notice := ""

func _ready() -> void:
	size_flags_vertical = SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 5)
	add_child(weapon)
	weapon.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	weapon.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	weapon.resized.connect(func():
		if visible: refresh())
	add_child(zone)
	zone.add_theme_font_size_override("font_size", 15)
	zone.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	add_child(choices)
	choices.add_theme_constant_override("separation", 10)
	for key in ItemAttrView.ELEMENTS:
		var b := Button.new()
		b.name = key
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.custom_minimum_size.y = 80
		b.pressed.connect(choose.bind(key))
		b.draw.connect(draw_seal.bind(b, key))
		choices.add_child(b)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	add_child(scroll)
	targets.size_flags_horizontal = SIZE_EXPAND_FILL
	targets.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	targets.add_theme_font_size_override("font_size", 16)
	targets.add_theme_constant_override("line_spacing", 1)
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
	GameApp.catalog_changed.connect(func(_version):
		if visible: refresh())

func _process(_delta: float) -> void:
	if visible and shown_map != GameApp.map_id:
		refresh()

# The catalog identifies only the first spawn, not every habitat.
func update_chart(weakness: Dictionary) -> void:
	shown_map = GameApp.map_id
	var local := {}
	for id in ServerRules.MONSTER_SPAWNS:
		if shown_map != "" and ServerRules.MONSTER_SPAWNS[id].map == shown_map:
			local[ServerRules.MONSTER_NAMES.get(str(id), "")] = true
	var matches := 0
	widest = 0
	for key in ItemAttrView.ELEMENTS:
		var names := PackedStringArray()
		for monster in weakness.get(key, []):
			if local.has(monster): names.append(monster)
		local_targets[key] = names
		total_targets[key] = weakness.get(key, []).size()
		matches += names.size()
		widest = maxi(widest, names.size())
	var coverage := "暂无匹配记录"
	if matches:
		var previous: PackedStringArray = local_targets.get(equipped, PackedStringArray())
		coverage = "收录 %d 种   ·   克制 %d → %d 种" % [matches, previous.size(), local_targets[selected].size()]
	zone.text = "本图弱点  /  %s（按图鉴首个刷怪点）     ·     点选预览，不扣金币" % coverage
	zone.visible = not weakness.is_empty()

func draw_seal(b: Button, key: String) -> void:
	var tint: Color = ItemAttrView.TINT[key]
	var center := Vector2(31, 30)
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
	var font := b.get_theme_font("font")
	var names: PackedStringArray = local_targets.get(key, PackedStringArray())
	var state := "已装备" if key == equipped else ("预览" if key == selected else "")
	b.draw_string(font,Vector2(60,23),ItemAttrView.ELEMENTS[key],HORIZONTAL_ALIGNMENT_LEFT,-1,18,tint)
	b.draw_string(font,Vector2(112,22),state,HORIZONTAL_ALIGNMENT_LEFT,-1,14,MuTheme.TEXT_GOLD)
	var counts := "本图%d  /  全部%d" % [names.size(), total_targets.get(key,0)]
	var leading := widest > 0 and names.size() == widest
	if leading: counts = "本图%d 最多 / 全%d" % [widest, total_targets[key]]
	b.draw_string(font,Vector2(60,46),counts,HORIZONTAL_ALIGNMENT_LEFT,b.size.x-64,15,MuTheme.TEXT_GOLD if leading else Color("eee2cc"))
	var hint := "、".join(names.slice(0,2)) if names.size() else "本图暂无记录"
	if font.get_string_size(hint,HORIZONTAL_ALIGNMENT_LEFT,-1,15).x > b.size.x-28:
		hint = names[0] + "…" if not names.is_empty() else "暂无"
	elif names.size() > 2:
		hint += "…"
	b.draw_string(font,Vector2(6,70),hint,HORIZONTAL_ALIGNMENT_CENTER,b.size.x-12,15,Color("eee2cc") if names.size() else Color("a59e95"))

func choose(key: String) -> void:
	selected = key
	notice = ""
	refresh()

func refresh() -> void:
	var it: Dictionary = GameApp.inventory.equip.get("weapon", {})
	var view: Dictionary = it.get("attune", {})
	equipped = ItemAttrView.affinity(it)
	var current := equipped
	if selected.is_empty(): selected = current if ItemAttrView.ELEMENTS.has(current) else "fire"
	var weakness: Dictionary = view.get("weakness", {})
	update_chart(weakness)
	for b in choices.get_children():
		var active: bool = b.name == selected
		var tint: Color = ItemAttrView.TINT[str(b.name)]
		var style := MuTheme._flat_box(Color("17151a").lerp(tint, 0.15 if active else 0.02), tint if active else Color("74583a"), 2 if active else 1)
		b.add_theme_stylebox_override("normal", style)
		b.add_theme_stylebox_override("hover", MuTheme._flat_box(style.bg_color,tint,2))
		b.disabled = busy or view.is_empty()
		b.queue_redraw()
	var before: String = ItemAttrView.ELEMENTS.get(current,"未附魔")
	var after: String = ItemAttrView.ELEMENTS[selected]
	weapon.text = "请先装备武器" if it.is_empty() else "主手  /  %s     ·     当前：%s" % [ItemAttrView.title_info(it).text, before]
	var overflow := ""
	if current != selected and not view.is_empty():
		weapon.text += "   →   %s（替换原元素）" % after if current != "" else "   →   %s（首次附魔）" % after
		if local_targets.has(current) and not local_targets[current].is_empty():
			var lost: PackedStringArray = local_targets[current]
			var details := "不再克制：" + "、".join(lost)
			var full := weapon.text + "   ·   " + details
			var font := weapon.get_theme_font("font")
			if font.get_string_size(full, HORIZONTAL_ALIGNMENT_LEFT, -1, weapon.get_theme_font_size("font_size")).x > weapon.size.x:
				overflow = details
			else:
				weapon.text = full
	targets.add_theme_color_override("font_color", ItemAttrView.TINT[selected])
	targets.text = "先在背包装备主手武器，再选择元素。" if it.is_empty() else "等待服务器提供附魔规则"
	if not view.is_empty():
		var nearby: PackedStringArray = local_targets[selected]
		var others := PackedStringArray()
		for monster in weakness.get(selected, []):
			if not nearby.has(monster): others.append(monster)
		targets.text = "%s克制  /  减伤前伤害 +%d%%（例：100 → %d）   ·   未列出的怪物及 PvP 无加成" % [after, view.bonus, 100 + int(view.bonus)]
		var groups := PackedStringArray()
		if not nearby.is_empty():
			groups.append("本图：" + "、".join(nearby))
		else:
			groups.append("本图：暂无匹配记录")
		if not others.is_empty():
			groups.append(("全部：" if nearby.is_empty() else "其余：") + "、".join(others))
		if not overflow.is_empty(): groups.insert(1, overflow)
		targets.text += "\n" + "    |    ".join(groups)
	var price := int(view.get("gold",0))
	var poor: bool = GameApp.inventory.gold < price
	cost.text = "持有  %d 金币" % GameApp.inventory.gold
	if not view.is_empty() and current != selected:
		cost.text += "   −   费用 %d   ·   " % price
		cost.text += "还差 %d 金币" % (price - GameApp.inventory.gold) if poor else "附魔后 %d 金币" % (GameApp.inventory.gold - price)
	elif not view.is_empty():
		cost.text += "   ·   切换元素需 %d 金币" % price
		if poor: cost.text += "   ·   还差 %d 金币" % (price - GameApp.inventory.gold)
	if notice != "":
		cost.text = notice
	cost.add_theme_color_override("font_color",Color("ff9777") if poor else MuTheme.TEXT_GOLD)
	action.disabled = busy or view.is_empty() or poor or current == selected
	action.text = "确认附魔 · " + after if current.is_empty() else "确认替换 · " + after
	if view.is_empty(): action.text = "无法附魔"
	elif busy: action.text = "同步中…"
	elif current == selected: action.text = "已附魔 · " + after
	elif poor: action.text = "还差 %d 金币" % (price - GameApp.inventory.gold)
	else: action.text += " · %d" % price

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
	if not busy or awaiting_sync:
		notice = ""
	if awaiting_sync:
		busy = false
		awaiting_sync = false
	if visible: refresh()
