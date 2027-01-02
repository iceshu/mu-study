extends "res://scripts/ui/gear_panel.gd"
var actions: HBoxContainer
var batch_btn: Button
var batch: Array = []
var batch_tpl := 0
var batch_rule_version := ""
var expected_stack := 0
var pity_row: HBoxContainer
var pity_label: Label
var pity_meter: ProgressBar
var charm_btn: Button
var use_charm := false
var summary_scroll: ScrollContainer
var growth: VBoxContainer
var source_btn: Button
var sources_open := false
var list_scroll: ScrollContainer
var upgrades_version := ""
var upgrades: Array = []
var element: Control
var element_tab: Button
var inheritance: Control
var inherit_tab: Button
var reforge: Control
var forge_tab: Button
var wing_tab: Button
var wings := false
var wing_slot := -1
var item_slot := -1
var jewel_slot := -1
var displayed_level := -1
var unsocket_btn: Button
var mode := "enhance" # enhance | unsocket

func _ready() -> void:
	build("装备成长")
	unsocket_btn = button(confirm.get_parent(), "卸下镶嵌 · 清最高孔", submit_unsocket)
	unsocket_btn.move_to_front()
	confirm.move_to_front()
	var box := confirm.get_parent()
	actions = HBoxContainer.new()
	box.add_child(actions)
	confirm.reparent(actions)
	confirm.size_flags_horizontal = SIZE_EXPAND_FILL
	batch_btn = button(actions, "", start_batch)
	batch_btn.size_flags_horizontal = SIZE_EXPAND_FILL
	# Independently scroll inventory and details, keeping actions pinned.
	list_scroll = rows.get_parent()
	var columns := HBoxContainer.new()
	columns.size_flags_vertical = SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 12)
	box.add_child(columns)
	box.move_child(columns, 1)
	list_scroll.reparent(columns)
	list_scroll.custom_minimum_size.x = 234
	var card := PanelContainer.new()
	card.size_flags_horizontal = SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", MuTheme.card_style())
	columns.add_child(card)
	summary_scroll = ScrollContainer.new()
	summary_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	card.add_child(summary_scroll)
	var details := VBoxContainer.new()
	details.size_flags_horizontal = SIZE_EXPAND_FILL
	summary_scroll.add_child(details)
	growth = VBoxContainer.new()
	growth.add_theme_constant_override("separation", 0)
	details.add_child(growth)
	var header := box.get_child(0)
	source_btn = button(header, "材料来源", toggle_sources)
	header.move_child(source_btn, 1)
	summary.reparent(details)
	pity_row = HBoxContainer.new()
	box.add_child(pity_row)
	box.move_child(pity_row, 2)
	var progress := VBoxContainer.new()
	progress.size_flags_horizontal = SIZE_EXPAND_FILL
	progress.size_flags_vertical = SIZE_SHRINK_CENTER
	pity_row.add_child(progress)
	pity_label = label("")
	pity_label.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	progress.add_child(pity_label)
	pity_meter = ProgressBar.new()
	pity_meter.show_percentage = false
	pity_meter.custom_minimum_size.y = 6
	var fill := StyleBoxFlat.new()
	fill.bg_color = MuTheme.TEXT_GOLD
	fill.set_corner_radius_all(3)
	pity_meter.add_theme_stylebox_override("fill", fill)
	progress.add_child(pity_meter)
	charm_btn = button(pity_row, "", toggle_charm)
	summary.size_flags_horizontal = SIZE_EXPAND_FILL
	forge_tab = button(header, "  卓越洗练  ", switch_tab)
	header.move_child(forge_tab, 1)
	wing_tab = button(header, "  翅膀合成  ", switch_wings)
	header.move_child(wing_tab, 2)
	inherit_tab = button(header, "  装备传承  ", switch_inherit)
	header.move_child(inherit_tab, 3)
	element_tab = button(header, "  元素附魔  ", switch_element)
	header.move_child(element_tab, 4)
	element = preload("res://scripts/ui/element_tab.gd").new()
	element.hide()
	box.add_child(element)
	inheritance = preload("res://scripts/ui/inherit_tab.gd").new()
	inheritance.hide()
	box.add_child(inheritance)
	GameApp.mounts_changed.connect(func(data: Dictionary) -> void:
		if wings:
			pending = false
			message.text = str(data.get("msg", ""))
			rebuild())
	reforge = preload("res://scripts/ui/reforge_tab.gd").new()
	reforge.hide()
	box.add_child(reforge)
	panel.minimum_size_changed.connect(fit, CONNECT_DEFERRED)
	GameApp.enhance_result.connect(result)
	GameApp.unsocket_result.connect(unsocket_result)
	rebuild()

func fit() -> void:
	super.fit()
	panel.size.x = minf(size.x - 24, 870)
	panel.position = (size-panel.size)/2
	if wings or (element and element.visible) or (reforge and reforge.visible) or (inheritance and inheritance.visible):
		panel.size.y = minf(size.y-16,440)
		panel.position = (size-panel.size)/2

func switch_tab() -> void:
	toggle_workshop(reforge, forge_tab, "卓越洗练")

func switch_element() -> void:
	toggle_workshop(element, element_tab, "元素附魔")

func switch_inherit() -> void:
	toggle_workshop(inheritance, inherit_tab, "装备传承")

func toggle_workshop(tab: Control, toggle: Button, title: String) -> void:
	use_charm = false
	if pending or waiting_sync or tab.busy: return
	var opening := not tab.visible
	for b in [wing_tab, forge_tab, inherit_tab, element_tab, source_btn]:
		b.visible = not opening or b == toggle
	if opening:
		tab.slot = item_slot
	else:
		item_slot = tab.slot
	for child in actions.get_parent().get_children():
		if child.get_index() > 0:
			child.visible = not opening and child not in [result_icon, reforge, inheritance, element]
	tab.visible = opening
	toggle.text = "  返回强化  " if opening else "  %s  " % title
	message.text = ""
	var heading := actions.get_parent().get_child(0).get_child(0) as Label
	heading.text = title + "  /  装备工坊" if opening else "装备成长"
	heading.add_theme_color_override("font_color",MuTheme.TEXT_GOLD)
	rebuild()
	fit.call_deferred()

func switch_wings() -> void:
	if pending or waiting_sync or reforge.visible: return
	use_charm = false
	wings = not wings
	forge_tab.visible = not wings
	inherit_tab.visible = not wings
	element_tab.visible = not wings
	wing_tab.text = "  返回强化  " if wings else "  翅膀合成  "
	var heading := actions.get_parent().get_child(0).get_child(0) as Label
	heading.text = "翅膀合成  /  装备工坊" if wings else "装备成长"
	heading.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	message.text = ""
	wing_slot = -1
	list_scroll.scroll_vertical = 0
	summary_scroll.scroll_vertical = 0
	if wings: GameApp.mount_action()
	rebuild()
	fit.call_deferred()

func wing_cost(title: String, have: int, need: int) -> bool:
	var missing := need - have
	var status := "还差 %d" % missing if missing > 0 else "已备齐"
	var entry := label("%s   %d / %d   ·   %s" % [title, have, need, status])
	entry.add_theme_color_override("font_color", MuTheme.TEXT_WARN if missing > 0 else MuTheme.TEXT_OK)
	rows.add_child(entry)
	return missing <= 0

func wing_preview(recipe: Dictionary) -> void:
	var base := ServerRules.item_data(int(recipe.base))
	var tiers := HBoxContainer.new()
	growth.add_child(tiers)
	var profession: Dictionary = ServerRules.CLASSES.get(GameApp.my_class, {})
	var target := int(profession.get("wings2", 0))
	for tier in [[int(recipe.base), recipe.from], [target, recipe.to]]:
		if tiers.get_child_count() > 0:
			var arrow := label("  →  ")
			arrow.autowrap_mode = TextServer.AUTOWRAP_OFF
			tiers.add_child(arrow)
		var path := "res://assets/ui/icons/item_%d.png" % int(tier[0])
		if ResourceLoader.exists(path):
			var icon := TextureRect.new()
			icon.texture = load(path)
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon.custom_minimum_size = Vector2(32, 32)
			tiers.add_child(icon)
		var title := label(tier[1])
		title.autowrap_mode = TextServer.AUTOWRAP_OFF
		title.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
		tiers.add_child(title)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("v_separation", 0)
	growth.add_child(grid)
	var cells := ["基础属性", "一代", "二代", "提升"]
	for stat in [["防御", "def", recipe.def, ""], ["增伤", "dmgUp", recipe.damage, "%"], ["吸收", "absorb", recipe.absorb, "%"]]:
		var before := int(base.get(stat[1], 0))
		var after := int(stat[2])
		var delta := "%+d" % (after - before)
		if stat[3] == "%": delta += " 个百分点"
		cells.append_array([stat[0], "—" if base.is_empty() else str(before) + stat[3], str(after) + stat[3], "—" if base.is_empty() else delta])
	for i in cells.size():
		var cell := label(cells[i])
		cell.autowrap_mode = TextServer.AUTOWRAP_OFF
		cell.size_flags_horizontal = SIZE_EXPAND_FILL
		cell.add_theme_color_override("font_color", MuTheme.TEXT_SUB if i < 4 else (MuTheme.TEXT_OK if i % 4 == 3 else MuTheme.TEXT_MAIN))
		grid.add_child(cell)

func wing_rows() -> void:
	unsocket_btn.hide()
	result_icon.hide()
	clear_growth()
	confirm.disabled = true
	confirm.text = "合成二代翅膀"
	summary.text = "等待服务器同步"
	var recipe = GameApp.mounts.get("wings")
	if not recipe is Dictionary: return
	var q: Dictionary = recipe.recipe
	wing_preview(recipe)
	var material := int(q.get("material", 0))
	var have := int(q.have) if material == 0 else 0
	var candidates := []
	for slot in GameApp.inventory.bag:
		var it: Dictionary = GameApp.inventory.bag[slot]
		if int(it.tplId) == material: have += int(it.count)
		if int(it.tplId) == int(recipe.base): candidates.append(slot)
	var stocked := wing_cost(q.name, have, int(q.count))
	var funded := wing_cost("金币", GameApp.inventory.gold, int(q.gold))
	if material == 207 or q.name == "天空之羽":
		rows.add_child(label("天空之羽掉落  ·  雪人王 / 骷髅王"))
	if not candidates.has(wing_slot): wing_slot = -1
	if candidates.is_empty():
		var worn := int(GameApp.inventory.equip.get("wings", {}).get("tplId", 0)) == int(recipe.base)
		rows.add_child(label("请先卸下%s" % recipe.from if worn else "缺少%s，请前往混沌哥布林合成" % recipe.from))
	else:
		rows.add_child(label("选择一代翅膀  ·  成功继承强化与属性"))
	for slot in candidates:
		var selected := wing_slot == int(slot)
		var caption := ("已选  " if selected else "选择  ") + item_text(GameApp.inventory.bag[slot])
		var b := button(rows, caption, select_wing.bind(int(slot)), "primary" if selected else "secondary")
		b.tooltip_text = caption
		b.clip_text = true
		b.disabled = pending
	confirm.disabled = pending or wing_slot < 0 or not stocked or not funded
	if wing_slot < 0: confirm.text = "请先选择一代翅膀"
	elif not stocked or not funded: confirm.text = "请补齐材料与金币"
	elif pending: confirm.text = "合成中…"
	else: confirm.text = "合成 %s  ·  消耗 %d 金币" % [recipe.to, int(q.gold)]
	var remaining := int(q.pity) - int(q.failures)
	var pity := "本次必成" if int(q.rate) == 100 else "最多再 %d 次必成" % remaining
	line("成功率 %d%%   ·   %s" % [int(q.rate), pity], MuTheme.TEXT_GOLD)
	summary.add_theme_color_override("font_color", MuTheme.TEXT_MAIN)
	if int(q.rate) == 100:
		summary.text = "成功后在原背包格替换为二代翅膀。"
	else:
		summary.text = "失败保留一代翅膀，扣除%s。" % ("材料与金币" if q.failConsume else "金币")

func select_wing(slot: int) -> void:
	wing_slot = slot
	rebuild()

# Only quote consecutive levels affordable with the selected stack. A success
# resets pity; subsequent rolls use the base rate and never spend a charm.
func batch_plan() -> Array:
	var plan := []
	if use_charm or not reason().is_empty(): return plan
	var it: Dictionary = GameApp.inventory.bag[item_slot].duplicate()
	var jewel: Dictionary = GameApp.inventory.bag[jewel_slot]
	var gold := int(GameApp.inventory.gold)
	for i in mini(3, int(jewel.count)):
		var rule := selected_rule(it, jewel)
		if rule.get("kind") != "enhance": break
		gold -= int(rule.get("gold", 0))
		if gold < 0: break
		plan.append(rule)
		it.lvl = int(rule.target)
	return plan

func start_batch() -> void:
	if pending or waiting_sync or not batch_btn.visible or batch_btn.disabled: return
	batch = batch_plan()
	if batch.size() < 2:
		batch.clear()
		return
	batch_tpl = int(GameApp.inventory.bag[item_slot].tplId)
	batch_rule_version = ServerRules.version
	submit()

func synced() -> void:
	use_charm = false
	var advance := waiting_sync and not batch.is_empty()
	super.synced()
	if not advance: return
	var it: Dictionary = GameApp.inventory.bag.get(item_slot, {})
	var plan := batch_plan()
	var jewel: Dictionary = GameApp.inventory.bag.get(jewel_slot, {})
	var matching_gear := int(it.get("tplId",0)) == batch_tpl and int(it.get("lvl",0)) == displayed_level
	var matching_cost := int(jewel.get("count",0)) == expected_stack and plan.slice(0, batch.size()) == batch
	if not is_visible_in_tree() or is_queued_for_deletion() or not matching_gear or not matching_cost or ServerRules.version != batch_rule_version:
		batch.clear()
		message.text = "连强停止 · 请核对装备与材料"
		return
	submit()

func open_item(slot: int) -> void:
	if pending or waiting_sync: return
	sources_open = false
	summary_scroll.scroll_vertical = 0
	use_charm = false
	item_slot = slot
	displayed_level = int(GameApp.inventory.bag.get(slot,{}).get("lvl",0))
	rebuild()

func catalog_upgrades() -> Array:
	# Selection, cost, pity and validation all consult the same catalog.
	if not upgrades.is_empty() and upgrades_version == ServerRules.version:
		return upgrades
	var cat := ServerRules.read_catalog_file(ServerRules.CACHE_PATH)
	if str(cat.get("version","")) != ServerRules.version:
		cat = ServerRules.read_catalog_file(ServerRules.BUNDLED_PATH)
	if str(cat.get("version","")) != ServerRules.version:
		return []
	upgrades_version = ServerRules.version
	upgrades = cat.get("upgrades", [])
	return upgrades

func reason() -> String:
	var it: Dictionary = GameApp.inventory.bag.get(item_slot,{})
	var j: Dictionary = GameApp.inventory.bag.get(jewel_slot,{})
	if ServerRules.item_data(int(it.get("tplId",0))).get("type","") != "equip": return "请选择背包装备（已穿戴的请先卸下）"
	var rule := selected_rule(it, j)
	if rule.is_empty(): return "请选择匹配的宝石；已满级或规则尚未同步"
	if int(GameApp.inventory.gold) < int(rule.get("gold",0)): return "金币不足"
	return ""

func unsocket_reason() -> String:
	var it: Dictionary = GameApp.inventory.bag.get(item_slot,{})
	var j: Dictionary = GameApp.inventory.bag.get(jewel_slot,{})
	if ServerRules.item_data(int(it.get("tplId",0))).get("type","") != "equip": return "请选择背包装备（已穿戴的请先卸下）"
	if ServerRules.item_data(int(it.get("tplId",0))).get("slot","") == "wings": return "翅膀不可卸孔"
	var sockets := int(ItemAttrView.parse_exc(it).socket)
	if sockets < 1: return "该装备没有镶嵌孔可卸"
	var rule := selected_unsocket_rule(it, j)
	if rule.is_empty(): return "请选择种子宝石；卸孔规则尚未同步"
	if int(GameApp.inventory.gold) < int(rule.get("gold",0)): return "金币不足"
	return ""

func selected_rule(it: Dictionary, jewel: Dictionary) -> Dictionary:
	for rule in catalog_upgrades():
		if int(rule.get("jewel",0)) != int(jewel.get("tplId",0)): continue
		var kind := str(rule.get("kind",""))
		if kind == "unsocket": continue
		var rank := int(it.get("lvl",0)) if kind == "enhance" else 0
		if kind != "enhance":
			if ServerRules.item_data(int(it.get("tplId",0))).get("slot","") == "wings": continue
			for code in it.get("exc",[]):
				if str(code).begins_with(kind + ":"): rank = maxi(rank,int(str(code).get_slice(":",1)))
		if int(rule.get("target",0)) == rank + 1: return rule
	return {}

func selected_unsocket_rule(it: Dictionary, jewel: Dictionary) -> Dictionary:
	var sockets := int(ItemAttrView.parse_exc(it).socket)
	if sockets < 1: return {}
	for rule in catalog_upgrades():
		if str(rule.get("kind","")) != "unsocket": continue
		if int(rule.get("jewel",0)) != int(jewel.get("tplId",0)): continue
		if int(rule.get("target",0)) == sockets: return rule
	return {}

func toggle_charm() -> void:
	if charm_btn.disabled: return
	use_charm = not use_charm
	rebuild()

func pity_rate(it: Dictionary, base: int) -> int:
	var p: Dictionary = GameApp.inventory.pity_rules
	if p.is_empty(): return base
	var n := int(it.get("pity",0))
	return 100 if n >= int(p.cap) else mini(100, base + n * int(p.step))

func show_pity(it: Dictionary, rule: Dictionary) -> int:
	var rate := int(rule.get("rate", 0))
	var p: Dictionary = GameApp.inventory.pity_rules
	if p.is_empty() or rule.get("kind", "enhance") != "enhance" or ServerRules.item_data(int(it.get("tplId", 0))).get("type", "") != "equip":
		use_charm = false
		return rate
	pity_row.show()
	var cap := int(p.cap)
	var n := mini(cap, int(it.get("pity", 0)))
	pity_meter.max_value = cap
	pity_meter.value = n
	charm_btn.visible = not rule.is_empty()
	if rule.is_empty():
		use_charm = false
		var hint := "下次必成" if n == cap else "每次失败 +%d%%" % int(p.step)
		pity_label.text = "强化保底  %d / %d    %s" % [n, cap, hint]
		return rate
	var have := 0
	for entry in GameApp.inventory.bag.values():
		if int(entry.tplId) == int(p.charm): have += int(entry.count)
	rate = pity_rate(it, rate)
	if have == 0 or rate == 100: use_charm = false
	charm_btn.disabled = pending or waiting_sync or have == 0 or rate == 100
	var boosted := mini(100, rate + int(p.boost))
	charm_btn.text = "用幸运符  %d%% → %d%%  ·  持有 %d" % [rate, boosted, have]
	if use_charm: charm_btn.text = "取消幸运符  %d%% → %d%%  ·  剩余 %d 张" % [boosted, rate, have - 1]
	if rate == 100: charm_btn.text = "已必成 · 无需幸运符"
	if use_charm: rate = boosted
	var detail := "本次必成" if rate == 100 else "再失败 %d 次后必成" % (cap - n)
	pity_label.text = "本次 %d%%  ·  保底 %d / %d  ·  %s  ·  成功清零" % [rate, n, cap, detail]
	return rate

func choice(it: Dictionary, selected: bool, callback: Callable) -> void:
	var b := button(rows, ("◆  " if selected else "") + item_text(it), callback, "pressed" if selected else "secondary")
	b.clip_text = true
	b.tooltip_text = item_text(it)
	if selected: b.add_theme_color_override("font_color", Color("90f2cc"))

func toggle_sources() -> void:
	sources_open = not sources_open
	summary_scroll.scroll_vertical = 0
	rebuild()

func line(text: String, color := MuTheme.TEXT_MAIN) -> void:
	var entry := label(text)
	entry.add_theme_color_override("font_color", color)
	growth.add_child(entry)

func set_progress(data: Dictionary) -> String:
	var id := int(data.get("setId", 0))
	var rule: Dictionary = ServerRules.SETS.get(id, {})
	if rule.is_empty(): return "套装  ·  非套装部件"
	var worn := int(ItemAttrView.set_counts().get(id, 0))
	var title := "%s  ·  已穿 %d 件" % [rule.name, worn]
	for tier in rule.get("bonuses", []):
		if int(tier.count) > worn:
			return title + "  /  再穿 %d 件激活 %d 件效果" % [int(tier.count)-worn, int(tier.count)]
	return title + "  /  全部激活"

func clear_growth() -> void:
	for child in growth.get_children():
		growth.remove_child(child)
		child.queue_free()

func enhance_rule(level: int) -> Dictionary:
	for rule in catalog_upgrades():
		if rule.kind == "enhance" and int(rule.target) == level + 1:
			return rule
	return {}

func failure_preview(it: Dictionary, rule: Dictionary) -> String:
	var level := int(rule.get("failLevel", 0))
	var text := "失败回 +%d" % level
	var p: Dictionary = GameApp.inventory.pity_rules
	var failures := int(it.get("pity", 0)) + 1
	if not p.is_empty():
		failures = mini(failures, int(p.cap))
		text += "  ·  保底 %d/%d" % [failures, p.cap]
	# A downgrade can change both the required jewel and the base rate.
	var retry := enhance_rule(level)
	if not retry.is_empty():
		var chance := pity_rate({"pity": failures}, int(retry.rate))
		text += "  ·  下次用%s冲 +%d（无符 %d%%）" % [ServerRules.item_name(int(retry.jewel)), retry.target, chance]
	return text

func show_growth(it: Dictionary, selected: Dictionary, rate: int) -> void:
	clear_growth()
	source_btn.text = "返回预览" if sources_open else "材料来源"
	if sources_open:
		# monsters.yaml / events.yaml / shops.yaml: shop 2 stocks all four.
		line("祝福、灵魂、生命、种子宝石", MuTheme.TEXT_GOLD)
		line("掉落  ·  勇者大陆 (50, 35)  世界首领 暗黑魔王")
		line("购买  ·  勇者大陆 (44, 62)  仓库管理员")
		line("购买  ·  冰风谷 (57, 46)  老板娘莉娜")
		line("商店也出售幸运符，单次强化可选用 1 张。", MuTheme.TEXT_SUB)
		return
	if it.is_empty():
		line("装备成长  /  从左侧选择背包装备", MuTheme.TEXT_GOLD)
		line("已穿戴的装备请先卸下。祝福、灵魂用于强化，生命用于追加，种子用于镶嵌或卸孔。")
		return
	var data := ServerRules.item_data(int(it.tplId))
	var level := int(it.get("lvl", 0))
	var view: Dictionary = it.get("reforge", {})
	var refine := "洗练未开放" if view.is_empty() else "洗练幸运 %d / %d" % [view.pity, view.pityCap]
	if not view.get("pending", []).is_empty(): refine = "洗练待确认"
	line("%s  +%d    /    %s" % [ServerRules.item_name(int(it.tplId)), level, refine], MuTheme.TEXT_GOLD)
	line(set_progress(data))
	if selected.get("kind") in ["socket", "add"]:
		var action := "镶嵌" if selected.kind == "socket" else "追加"
		line("本次%s → %d  ·  金币 %d  ·  %d%%  ·  失败保留属性" % [action, int(selected.target), int(selected.get("gold",0)), rate], Color("90f2cc"))
	var next := enhance_rule(level)
	if not next.is_empty():
		var id := int(next.jewel)
		var have := 0
		for cell in GameApp.inventory.bag.values():
			if int(cell.tplId) == id: have += int(cell.count)
		var unboosted := pity_rate(it, int(next.rate))
		var success := rate if selected.get("kind") == "enhance" else unboosted
		var cost := int(next.get("gold",0))
		var ready := have > 0 and int(GameApp.inventory.gold) >= cost
		var funds := "%d 金币" % cost if cost > 0 else "免金币"
		var materials := ServerRules.item_name(id) + " ×1" + (" + 幸运符 ×1" if use_charm else "")
		line("强化 +%d  ·  成功率 %d%%  ·  %s  ·  %s" % [level+1, success, materials, funds], MuTheme.TEXT_OK if ready else MuTheme.TEXT_WARN)
		if it.has("enhanceGain") and it.has("powerDelta") and GameApp.latest_attrs.has("power"):
			var before := int(GameApp.latest_attrs.power) + int(it.powerDelta)
			line("穿戴战力  %d → %d   (%+d)  ·  强化成功" % [before,before+int(it.enhanceGain),int(it.enhanceGain)], Color("90f2cc"))
		var tips := PackedStringArray()
		if have == 0: tips.append("材料来源 › 补充 1 颗" + ServerRules.item_name(id))
		elif selected.get("kind") != "enhance": tips.append("左侧选择" + ServerRules.item_name(id))
		if GameApp.inventory.gold < cost: tips.append("还差 %d 金币" % (cost - GameApp.inventory.gold))
		if not tips.is_empty(): line("  ·  ".join(tips), MuTheme.TEXT_GOLD)
		var base := int(next.rate)
		var odds := "基础 %d%%" % base
		if unboosted > base: odds += " + 保底 %d%%" % (unboosted - base)
		if use_charm: odds += " + 幸运符 %d%%" % (success - unboosted)
		if success < 100:
			odds += "  ·  失败仍扣全部费用"
		line(odds, MuTheme.TEXT_SUB)
		if success < 100: line(failure_preview(it, next), MuTheme.TEXT_WARN)
		var balance := "持有 → 扣费后" if ready else "持有"
		var jewels := "%d → %d" % [have, have - 1] if ready else str(have)
		var coins := "%d → %d" % [GameApp.inventory.gold, GameApp.inventory.gold - cost] if ready else str(GameApp.inventory.gold)
		line("%s  ·  %s %s  /  金币 %s" % [balance, ServerRules.item_name(id), jewels, coins])
	else:
		var advice := "建议查看卓越洗练" if not view.is_empty() else "建议检查套装搭配"
		line("强化已满级  ·  " + advice if level >= 15 else "等待强化规则同步", MuTheme.TEXT_GOLD)
	if not view.is_empty():
		line("洗练  ›  处理待确认属性" if view.has("pending") and not view.pending.is_empty() else "洗练基础消耗  ·  %s ×%d  /  金币 %d" % [ServerRules.item_name(int(view.jewel)),int(view.count),int(view.gold)])

func rebuild() -> void:
	batch_btn.hide()
	pity_row.hide()
	if element and element.visible:
		element.refresh()
		return
	if inheritance and inheritance.visible:
		inheritance.refresh()
		return
	if reforge and reforge.visible:
		reforge.refresh()
		return
	clear_rows()
	message.visible = not message.text.is_empty()
	source_btn.visible = not wings
	summary.visible = wings or not sources_open
	list_scroll.custom_minimum_size.x = 350 if wings else 234
	if wings:
		wing_rows()
		return
	summary.add_theme_color_override("font_color", MuTheme.TEXT_MAIN)
	rows.add_child(label("背包  /  选择装备与宝石"))
	for slot in GameApp.inventory.bag:
		var it: Dictionary = GameApp.inventory.bag[slot]
		var tpl := int(it.tplId)
		if ServerRules.item_data(tpl).get("type","") == "equip":
			choice(it, slot == item_slot, select_item.bind(int(slot)))
		elif ServerRules.item_data(tpl).get("type","") == "jewel":
			choice(it, slot == jewel_slot, select_jewel.bind(int(slot)))
	for it in GameApp.inventory.equip.values():
		var worn := button(rows,"已穿 · " + item_text(it),func() -> void:
			message.text = "请先在装备详情卸下，再选择背包装备"
			message.show())
		worn.clip_text = true
	var it: Dictionary = GameApp.inventory.bag.get(item_slot,{})
	var jewel: Dictionary = GameApp.inventory.bag.get(jewel_slot,{})
	var rule := selected_rule(it,jewel)
	var rate := show_pity(it, rule)
	show_growth(it, rule, rate)
	var u_rule := selected_unsocket_rule(it,jewel)
	var sockets := int(ItemAttrView.parse_exc(it).socket) if not it.is_empty() else 0
	# Preserve detailed modifiers below the compact growth preview.
	if it.is_empty():
		summary.text = "选择装备与宝石"
	else:
		summary.text = ItemAttrView.config_summary(it)
	if sockets > 0:
		if not u_rule.is_empty():
			summary.text += "\n卸孔 · 清最高孔 %d · 成功率 %d%% · 金币 %d" % [sockets, int(u_rule.get("rate", 0)), int(u_rule.get("gold", 0))]
		else:
			summary.text += "\n卸孔 · 已镶嵌 %d 孔（需种子宝石）" % sockets
	if not jewel.is_empty():
		summary.text += "\n宝石：" + item_text(jewel)
	var action: String = {"add":"追加", "socket":"镶嵌"}.get(rule.get("kind", ""), "强化")
	confirm.text = "确认%s · 消耗 1 颗宝石" % action + (" + 1 张幸运符" if use_charm else "")
	if rule.get("kind") == "enhance":
		var cost := int(rule.get("gold", 0))
		var price := "%d 金币" % cost if cost else "免金币"
		confirm.text = "强化 +%d · %s ×1%s · %s" % [rule.target, ServerRules.item_name(int(rule.jewel)), " + 幸运符 ×1" if use_charm else "", price]
	confirm.disabled = pending or waiting_sync or not reason().is_empty()
	if rule.get("kind") == "enhance" and not sources_open and not use_charm:
		var plan := batch_plan()
		if plan.size() >= 2:
			var total := 0
			var all_success := 1.0
			var risks := PackedStringArray()
			for step in plan:
				total += int(step.get("gold",0))
				var chance := rate if step == plan.front() else int(step.rate)
				all_success *= chance / 100.0
				if chance < 100: risks.append("+%d (%d%%) 失败回 +%d" % [step.target, chance, step.get("failLevel",0)])
			batch_btn.show()
			batch_btn.disabled = pending or waiting_sync
			batch_btn.text = "%d 连强至 +%d · 全成 %.1f%% · 最多 %d 颗 / %d 金" % [plan.size(), plan.back().target, all_success * 100, plan.size(), total]
			line("连强 · 失败即停，逐次扣费" if not risks.is_empty() else "连强 · 全程必成，逐次扣费", MuTheme.TEXT_GOLD)
			if not risks.is_empty(): line("  /  ".join(risks), MuTheme.TEXT_WARN)
	if unsocket_btn:
		unsocket_btn.visible = sockets > 0
		unsocket_btn.disabled = pending or waiting_sync or not unsocket_reason().is_empty()
		unsocket_btn.text = "卸下镶嵌 · 清最高孔"
	if not reason().is_empty():
		summary.text += "\n强化：" + reason() if sockets > 0 else "\n" + reason()
	if sockets > 0 and not unsocket_reason().is_empty():
		summary.text += "\n卸孔：" + unsocket_reason()

func select_item(slot: int) -> void:
	if pending or waiting_sync: return
	open_item(slot)

func select_jewel(slot: int) -> void:
	if pending or waiting_sync: return
	use_charm = false
	jewel_slot = slot
	sources_open = false
	summary_scroll.scroll_vertical = 0
	rebuild()

func submit() -> void:
	if wings:
		if pending or confirm.disabled: return
		pending = not GameApp.offline and GameApp.client.is_open()
		GameApp.mount_action("wings", wing_slot, int(GameApp.mounts.wings.recipe.gold))
		rebuild()
		return
	if pending or waiting_sync or not reason().is_empty(): return
	mode = "enhance"
	if not batch.is_empty(): expected_stack = int(GameApp.inventory.bag[jewel_slot].count) - 1
	pending = GameApp.send_enhance(item_slot,jewel_slot,use_charm)
	use_charm = false
	if pending:
		message.text = "等待服务器结果…" if batch.is_empty() else "连强中 · 正在尝试 +%d，失败即停" % batch.front().target
	elif not batch.is_empty():
		batch.clear()
		message.text = "连强停止 · 请求未发送"
	rebuild()

func submit_unsocket() -> void:
	if pending or waiting_sync or not unsocket_reason().is_empty(): return
	mode = "unsocket"
	# socket=0 → server clears the highest filled hole.
	pending = GameApp.send_unsocket(item_slot, jewel_slot, 0)
	if pending: message.text = "等待卸孔结果…"
	rebuild()

func result(p: Dictionary) -> void:
	if mode != "enhance": return
	if not pending or int(p.get("itemSlot",-1)) != item_slot: return
	waiting_sync = bool(p.get("ok",false))
	if waiting_sync:
		displayed_level = int(p.get("level",0))
		var success := bool(p.get("success",false))
		var prefix := ""
		if not batch.is_empty():
			if success and displayed_level == int(batch.front().target):
				batch.pop_front()
				prefix = "连强完成 · " if batch.is_empty() else "连强中 · "
			else:
				batch.clear()
				prefix = "连强停止 · "
		feedback(prefix + (("强化成功！当前 +%d" if success else "操作失败 · 宝石/金币已消耗，装备保留，当前 +%d") % displayed_level), success)
	else:
		batch.clear()
		feedback("未消耗 · " + str(p.get("msg","请求被拒绝")),false)
	rebuild()

func unsocket_result(p: Dictionary) -> void:
	if mode != "unsocket": return
	if not pending or int(p.get("itemSlot",-1)) != item_slot: return
	waiting_sync = bool(p.get("ok",false))
	var hole := int(p.get("socket", 0))
	if waiting_sync:
		if p.get("success", false):
			feedback("卸孔成功 · 已清除孔%d" % hole, true)
		else:
			feedback("卸孔失败 · 宝石/金币已消耗，孔位保留", false)
	else:
		feedback("未消耗 · " + str(p.get("msg","请求被拒绝")),false)
	rebuild()
