extends Control

signal inspect(slot: int)

const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const DESIGN := Vector2(764, 364)
const PAGE := 3
var panel := Control.new()
var rows: Array[Dictionary] = []
var actions: Array[Button] = []
var previous: Button
var next: Button
var page := 0

func _ready() -> void:
	name = "EquipCompare"
	# MuHud may be a zero-size drawing host, so fit to the viewport directly.
	draw.connect(func(): draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.72)))
	add_child(panel)
	panel.size = DESIGN
	panel.draw.connect(_paint)
	get_viewport().size_changed.connect(_fit)
	_fit()
	_button("✕", 704, 7, 44).pressed.connect(queue_free)
	for i in PAGE:
		var b := _button("查看", 642, 73 + i * 81, 90)
		b.pressed.connect(_inspect.bind(i))
		actions.append(b)
	previous = _button("上一页", 492, 304, 90)
	next = _button("下一页", 642, 304, 90)
	previous.pressed.connect(_turn.bind(-1))
	next.pressed.connect(_turn.bind(1))
	GameApp.inventory.changed.connect(_refresh)
	GameApp.attr_sync.connect(func(_payload): panel.queue_redraw())
	_refresh()

func _button(caption: String, x: int, y: int, width: int) -> Button:
	var b := Button.new()
	b.text = caption
	PanelSkin.chip(b, true)
	b.add_theme_font_override("font", MuTheme.body_font())
	b.position = Vector2(x, y)
	b.size = Vector2(width, 44)
	panel.add_child(b)
	return b

func _fit() -> void:
	size = get_viewport_rect().size
	panel.scale = Vector2.ONE * minf(1.3, minf((size.x - 12) / DESIGN.x, (size.y - 12) / DESIGN.y))
	panel.position = (size - DESIGN * panel.scale) / 2

func _refresh() -> void:
	rows.clear()
	for item in GameApp.inventory.bag.values():
		var data := ServerRules.item_data(int(item.tplId))
		if data.get("type") == "equip" and data.has("slot"):
			rows.append(item)
	# Power includes set changes; a higher item score alone need not improve it.
	rows.sort_custom(func(a, b):
		for key in ["powerDelta", "scoreDelta"]:
			if a.has(key) != b.has(key): return a.has(key)
			var diff := int(a.get(key, 0)) - int(b.get(key, 0))
			if diff != 0: return diff > 0
		return a.slot < b.slot)
	_turn(0)

func _pages() -> int:
	return maxi(1, ceili(float(rows.size()) / PAGE))

func _turn(step: int) -> void:
	page = clampi(page + step, 0, _pages() - 1)
	previous.disabled = page == 0
	next.disabled = page + 1 == _pages()
	for i in PAGE:
		actions[i].visible = page * PAGE + i < rows.size()
	panel.queue_redraw()

func _inspect(i: int) -> void:
	var item := rows[page * PAGE + i]
	queue_free()
	inspect.emit(int(item.slot))

func _piece(item: Dictionary) -> String:
	if item.is_empty(): return "空位"
	var lvl := int(item.get("lvl", 0))
	return ServerRules.item_name(int(item.tplId)) + (" +%d" % lvl if lvl else "")

func _set_id(item: Dictionary) -> int:
	if item.is_empty(): return 0
	return int(ServerRules.item_data(int(item.tplId)).get("setId", 0))

# Tiers stack. Only a threshold crossed by this particular set changes its bonus.
func _set_change(id: int, before: int, step: int) -> String:
	var rule: Dictionary = ServerRules.SETS[id]
	var after := before + step
	var label := str(rule.name).trim_suffix("套装") + " %d" % before
	if step != 0: label += "→%d" % after
	label += "件"
	var upcoming := 0
	for bonus in rule.bonuses:
		var tier := int(bonus.count)
		if (before >= tier) != (after >= tier):
			var stats := PackedStringArray()
			for key in ItemAttrView.SET_STATS:
				var value := int(bonus.get(key, 0))
				if value > 0:
					stats.append("%s%d%s" % [ItemAttrView.SET_STATS[key], value, "%" if key.ends_with("Pct") else ""])
			return "%s %s%d件档（%s）" % [label, "激活" if step > 0 else "失去", tier, "、".join(stats)]
		if tier > after and (upcoming == 0 or tier < upcoming): upcoming = tier
	if step < 0: return label + " 加成不变"
	if upcoming == 0: return label + " 全档激活"
	return "%s 还差%d件激活%d件档" % [label, upcoming - after, upcoming]

func _set_preview(item: Dictionary) -> String:
	if item.get("equipBlocked", false): return "未满足穿戴条件 · 不触发套装变化"
	if item.has("setChanges"):
		var changes := PackedStringArray()
		for change in item.setChanges:
			changes.append(ItemAttrView.set_change_text(change))
		return "   /   ".join(changes)
	var slot: String = ServerRules.item_data(int(item.tplId)).slot
	var old := _set_id(GameApp.inventory.equip.get(slot, {}))
	var new_id := _set_id(item)
	var counts := ItemAttrView.set_counts()
	var hints := PackedStringArray()
	if old != new_id and counts.has(old):
		hints.append(_set_change(old, counts[old], -1))
	if ServerRules.SETS.has(new_id):
		hints.append(_set_change(new_id, counts.get(new_id, 0), 0 if old == new_id else 1))
	return "   /   ".join(hints) if not hints.is_empty() else "散件 · 不影响套装"

func _hint(item: Dictionary) -> String:
	if not item.has("powerDelta"): return "战力未同步 · 查看穿戴要求"
	var delta := int(item.powerDelta)
	var gain := int(item.get("enhanceGain", 0))
	# The server also returns zero when requirements are not met.
	var tip := "建议换装" if delta > 0 else ("建议保留" if delta < 0 else "无提升 · 查看穿戴要求")
	if gain > 0:
		if delta <= 0 and delta + gain > 0: tip = "可先强化再换装"
		tip += " · 升至+%d 净战力%+d" % [int(item.get("lvl", 0)) + 1, delta + gain]
	return tip

func _score(item: Dictionary) -> String:
	if not item.has("score") or not item.has("scoreDelta"): return "单件评分未同步"
	var diff := int(item.scoreDelta)
	return "单件评分 %d → %d (%+d)" % [int(item.score) - diff, int(item.score), diff]

func _power(item: Dictionary) -> String:
	if not item.has("powerDelta"): return "战力 —"
	var delta := int(item.powerDelta)
	if not GameApp.latest_attrs.has("power"): return "战力 %+d" % delta
	var base := int(GameApp.latest_attrs.power)
	return "战力 %d → %d (%+d)" % [base, base + delta, delta]

func _text(x: int, y: int, s: String, px: int, color: Color, width := -1) -> void:
	panel.draw_string(MuTheme.body_font(), Vector2(x, y), s, HORIZONTAL_ALIGNMENT_LEFT, width, px, color)

func _paint() -> void:
	PanelSkin.draw_window(panel, Rect2(Vector2.ZERO, DESIGN))
	_text(26, 39, "装备对比", 24, MuTheme.GOLD_HI)
	_text(166, 36, "当前穿戴 → 背包候选    ·    按换装战力变化排序", 16, MuTheme.TEXT_SUB)
	if rows.is_empty():
		_text(157, 184, "背包暂无装备，击败怪物拾取装备后再来对比。", 19, MuTheme.TEXT_GOLD)
	for i in PAGE:
		var index := page * PAGE + i
		if index >= rows.size(): break
		var item := rows[index]
		var slot: String = ServerRules.item_data(int(item.tplId)).slot
		var worn: Dictionary = GameApp.inventory.equip.get(slot, {})
		var y := 57 + i * 81
		var delta := int(item.get("powerDelta", 0))
		var ink := Color("91ebbc") if delta > 0 else (Color("ff9987") if delta < 0 else MuTheme.TEXT_SUB)
		panel.draw_rect(Rect2(19, y, 726, 77), Color("192629") if delta > 0 else Color("201f23"))
		panel.draw_rect(Rect2(19, y, 3, 77), ink)
		_text(34, y + 22, _piece(worn) + "  →  " + _piece(item), 17, MuTheme.TEXT_MAIN, 284)
		_text(324, y + 22, _power(item), 17, ink, 312)
		_text(34, y + 46, _score(item), 15, MuTheme.TEXT_GOLD, 284)
		_text(324, y + 46, _hint(item), 15, ink, 312)
		_text(34, y + 69, "套装预览   " + _set_preview(item), 15, MuTheme.TEXT_SUB, 600)
	_text(28, 332, "评分只比较单件；换装战力包含套装变化。", 15, MuTheme.TEXT_SUB)
	_text(592, 332, "%d/%d" % [page + 1, _pages()], 15, MuTheme.TEXT_GOLD)
