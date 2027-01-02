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
		var b := _button("查看", 642, 79 + i * 78, 90)
		b.pressed.connect(_inspect.bind(i))
		actions.append(b)
	previous = _button("上一页", 492, 304, 90)
	next = _button("下一页", 642, 304, 90)
	previous.pressed.connect(_turn.bind(-1))
	next.pressed.connect(_turn.bind(1))
	GameApp.inventory.changed.connect(_refresh)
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
	if item.is_empty():
		return 0
	return int(ServerRules.item_data(int(item.get("tplId", 0))).get("setId", 0))

func _set_name(set_id: int) -> String:
	return str(ServerRules.SETS.get(set_id, {}).get("name", "")) if set_id > 0 else ""

func _set_count(equip: Dictionary, set_id: int) -> int:
	if set_id <= 0:
		return 0
	var count := 0
	for item in equip.values():
		if _set_id(item) == set_id:
			count += 1
	return count

func _set_tier(set_id: int, count: int) -> Dictionary:
	var best := {}
	for bonus in ServerRules.SETS.get(set_id, {}).get("bonuses", []):
		if int(bonus.get("count", 0)) <= count and int(bonus.get("count", 0)) > int(best.get("count", 0)):
			best = bonus
	return best

## Human-readable set delta: explicitly shows when a candidate breaks or completes a tier.
func _set_preview(item: Dictionary) -> String:
	var slot := str(ServerRules.item_data(int(item.get("tplId", 0))).get("slot", ""))
	var worn: Dictionary = GameApp.inventory.equip.get(slot, {})
	var current_id := _set_id(worn)
	var candidate_id := _set_id(item)
	var current_count := _set_count(GameApp.inventory.equip, current_id)
	var projected: Dictionary = GameApp.inventory.equip.duplicate(true)
	if not slot.is_empty():
		projected[slot] = item
	var candidate_count := _set_count(projected, candidate_id)
	var current_name := _set_name(current_id)
	var candidate_name := _set_name(candidate_id)
	if candidate_id == 0 and current_id == 0:
		return "套装：无套装加成"
	if current_id == candidate_id:
		var tier := _set_tier(candidate_id, candidate_count)
		var label := "%s %d/6" % [candidate_name, candidate_count]
		if not tier.is_empty(): label += " · 已激活%d件" % int(tier.count)
		return "套装：" + label
	var before := "%s %d/6" % [current_name if current_name else "散件", current_count]
	var after := "%s %d/6" % [candidate_name if candidate_name else "散件", candidate_count]
	var before_tier := _set_tier(current_id, current_count)
	var after_tier := _set_tier(candidate_id, candidate_count)
	var tier_change := ""
	if int(after_tier.get("count", 0)) > int(before_tier.get("count", 0)):
		tier_change = " · 激活%d件档" % int(after_tier.count)
	elif int(after_tier.get("count", 0)) < int(before_tier.get("count", 0)):
		tier_change = " · 失去%d件档" % int(before_tier.count)
	return "套装：%s → %s%s" % [before, after, tier_change]

func _hint(item: Dictionary) -> String:
	var set_hint := _set_preview(item)
	if not item.has("powerDelta"): return "战力未同步 · %s · 查看属性与穿戴要求" % set_hint
	var delta := int(item.powerDelta)
	var gain := int(item.get("enhanceGain", 0))
	var tip := "建议换装" if delta > 0 else ("保留当前装备" if delta < 0 else "战力持平")
	if gain > 0:
		if delta <= 0 and delta + gain > 0: tip = "可先强化再换装"
		tip += " · 强化至 +%d 后战力 %+d" % [int(item.get("lvl", 0)) + 1, delta + gain]
	return "%s · %s · %s" % [tip, set_hint, "评分 %+d" % int(item.get("scoreDelta", 0)) if item.has("scoreDelta") else "评分未同步"]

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
		var y := 65 + i * 78
		var delta := int(item.get("powerDelta", 0))
		var ink := Color("91ebbc") if delta > 0 else (Color("ff9987") if delta < 0 else MuTheme.TEXT_SUB)
		panel.draw_rect(Rect2(19, y, 726, 72), Color("192629") if delta > 0 else Color("201f23"))
		panel.draw_rect(Rect2(19, y, 3, 72), ink)
		_text(34, y + 28, _piece(worn), 16, MuTheme.TEXT_SUB, 132)
		_text(170, y + 28, "→", 18, MuTheme.TEXT_GOLD)
		_text(198, y + 28, _piece(item), 16, MuTheme.TEXT_MAIN, 142)
		var score := "评分 —"
		if item.has("score") and item.has("scoreDelta"):
			score = "评分 %d → %d" % [int(item.score) - int(item.scoreDelta), int(item.score)]
		_text(346, y + 28, score, 16, MuTheme.TEXT_GOLD, 156)
		_text(506, y + 28, "战力 %+d" % delta if item.has("powerDelta") else "战力 —", 17, ink)
		_text(34, y + 56, _hint(item), 15, ink, 696)
	_text(28, 332, "评分只比较单件；换装战力包含套装变化。", 15, MuTheme.TEXT_SUB)
	_text(592, 332, "%d/%d" % [page + 1, _pages()], 15, MuTheme.TEXT_GOLD)
