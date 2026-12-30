extends "res://scripts/ui/gear_panel.gd"
var pity_row: HBoxContainer
var pity_label: Label
var charm_btn: Button
var use_charm := false
var summary_scroll: ScrollContainer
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
	build("装备强化 / 追加 / 镶嵌 · +15")
	unsocket_btn = button(confirm.get_parent(), "卸下镶嵌 · 清最高孔", submit_unsocket)
	unsocket_btn.move_to_front()
	confirm.move_to_front()
	var box := confirm.get_parent()
	# Socketed gear can add nine summary lines. Keep the header and actions
	# reachable even when the full summary is taller than a phone screen.
	summary_scroll = ScrollContainer.new()
	summary_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(summary_scroll)
	box.move_child(summary_scroll, summary.get_index())
	pity_row = HBoxContainer.new()
	box.add_child(pity_row)
	box.move_child(pity_row, summary_scroll.get_index())
	pity_label = label("")
	pity_label.size_flags_horizontal = SIZE_EXPAND_FILL
	pity_label.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	pity_row.add_child(pity_label)
	charm_btn = button(pity_row, "", toggle_charm)
	summary.reparent(summary_scroll)
	summary.size_flags_horizontal = SIZE_EXPAND_FILL
	summary.minimum_size_changed.connect(fit, CONNECT_DEFERRED)
	var header := box.get_child(0)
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
	if summary_scroll:
		summary_scroll.custom_minimum_size.y = minf(summary.get_combined_minimum_size().y, maxf(54, size.y - 320))
	super.fit()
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
	for b in [wing_tab, forge_tab, inherit_tab, element_tab]:
		b.visible = not opening or b == toggle
	if opening:
		tab.slot = item_slot
	else:
		item_slot = tab.slot
	for child in confirm.get_parent().get_children():
		if child.get_index() > 0:
			child.visible = not opening and child not in [result_icon, reforge, inheritance, element]
	tab.visible = opening
	toggle.text = "  返回强化  " if opening else "  %s  " % title
	message.text = ""
	var heading := confirm.get_parent().get_child(0).get_child(0) as Label
	heading.text = title + "  /  装备工坊" if opening else "装备强化 / 追加 / 镶嵌 · +15"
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
	var heading := confirm.get_parent().get_child(0).get_child(0) as Label
	heading.text = "翅膀合成  /  装备工坊" if wings else "装备强化 / 追加 / 镶嵌 · +15"
	heading.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	message.text = ""
	wing_slot = item_slot
	if wings: GameApp.mount_action()
	rebuild()
	fit.call_deferred()

func wing_rows() -> void:
	unsocket_btn.hide()
	confirm.disabled = true
	confirm.text = "合成二代翅膀"
	summary.text = "等待服务器同步"
	var recipe = GameApp.mounts.get("wings")
	if not recipe is Dictionary: return
	var q: Dictionary = recipe.recipe
	var title := label("一代  ·  %s     →     二代  ·  %s      防御 +%d    增伤 +%d%%    吸收 +%d%%" % [recipe.from, recipe.to, int(recipe.def), int(recipe.damage), int(recipe.absorb)])
	title.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	rows.add_child(title)
	var found := false
	for slot in GameApp.inventory.bag:
		var it: Dictionary = GameApp.inventory.bag[slot]
		if int(it.tplId) != int(recipe.base): continue
		found = true
		var selected := wing_slot == int(slot)
		var b := button(rows, ("✓  " if selected else "选择  ") + item_text(it), select_wing.bind(int(slot)))
		b.disabled = pending
		if selected: confirm.disabled = pending or int(q.have) < int(q.count) or GameApp.inventory.gold < int(q.gold)
	if not found: rows.add_child(label("请先卸下本职业一代翅膀，或前往混沌哥布林合成。"))
	rows.add_child(label("天空之羽掉落：雪人王、骷髅王    /    成功继承强化与属性"))
	summary.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	summary.text = "%s  %d / %d     金币  %d / %d     成功率  %d%%     再 %d 次必成\n失败保留一代翅膀，扣除%s。" % [q.name,int(q.have),int(q.count),GameApp.inventory.gold,int(q.gold),int(q.rate),int(q.pity)-int(q.failures),"材料与金币" if q.failConsume else "金币"]

func select_wing(slot: int) -> void:
	wing_slot = slot
	rebuild()

func synced() -> void:
	use_charm = false
	super.synced()

func open_item(slot: int) -> void:
	use_charm = false
	item_slot = slot
	displayed_level = int(GameApp.inventory.bag.get(slot,{}).get("lvl",0))
	rebuild()

func catalog_upgrades() -> Array:
	var cat := ServerRules.read_catalog_file(ServerRules.CACHE_PATH)
	if str(cat.get("version","")) != ServerRules.version:
		cat = ServerRules.read_catalog_file(ServerRules.BUNDLED_PATH)
	if str(cat.get("version","")) != ServerRules.version:
		return []
	return cat.get("upgrades", [])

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

func show_pity(it: Dictionary, rule: Dictionary) -> int:
	var rate := int(rule.get("rate", 0))
	var p: Dictionary = GameApp.inventory.pity_rules
	if p.is_empty() or rule.get("kind", "enhance") != "enhance" or ServerRules.item_data(int(it.get("tplId", 0))).get("type", "") != "equip":
		use_charm = false
		return rate
	pity_row.show()
	var cap := int(p.cap)
	var n := mini(cap, int(it.get("pity", 0)))
	charm_btn.visible = not rule.is_empty()
	if rule.is_empty():
		use_charm = false
		var hint := "下次必成" if n == cap else "每次失败 +%d%%" % int(p.step)
		pity_label.text = "强化保底  %d / %d    %s" % [n, cap, hint]
		return rate
	var have := 0
	for entry in GameApp.inventory.bag.values():
		if int(entry.tplId) == int(p.charm): have += int(entry.count)
	rate = 100 if n >= cap else mini(100, rate + n * int(p.step))
	if have == 0 or rate == 100: use_charm = false
	charm_btn.disabled = pending or waiting_sync or have == 0 or rate == 100
	charm_btn.text = ("✓ 消耗" if use_charm else "使用") + "幸运符 +%d%%  ·  持有 %d" % [int(p.boost), have]
	if use_charm: rate = mini(100, rate + int(p.boost))
	var detail := "本次必成" if rate == 100 else "每次失败 +%d%%" % int(p.step)
	pity_label.text = "强化保底  %d / %d    %s    成功率 %d%%" % [n, cap, detail, rate]
	return rate

func rebuild() -> void:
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
	if wings:
		wing_rows()
		return
	summary.add_theme_color_override("font_color", MuTheme.TEXT_MAIN)
	rows.add_child(label("祝福/灵魂强化；生命宝石追加；种子宝石镶嵌。\n每次消耗一颗宝石及规则金币；追加/镶嵌失败保留原属性。\n卸孔：对已镶嵌装备消耗种子宝石清最高孔。"))
	for slot in GameApp.inventory.bag:
		var it: Dictionary = GameApp.inventory.bag[slot]
		var tpl := int(it.tplId)
		if ServerRules.item_data(tpl).get("type","") == "equip":
			button(rows, ("✓ " if slot == item_slot else "") + item_text(it), select_item.bind(int(slot)))
		elif ServerRules.item_data(tpl).get("type","") == "jewel":
			button(rows, ("✓ " if slot == jewel_slot else "") + item_text(it), select_jewel.bind(int(slot)))
	for it in GameApp.inventory.equip.values():
		button(rows,"已穿戴 · " + item_text(it) + "（先在装备详情卸下）",func() -> void: message.text = "服务端只接受背包索引，请先卸下再强化")
	var it: Dictionary = GameApp.inventory.bag.get(item_slot,{})
	var jewel: Dictionary = GameApp.inventory.bag.get(jewel_slot,{})
	var rule := selected_rule(it,jewel)
	var rate := show_pity(it, rule)
	var u_rule := selected_unsocket_rule(it,jewel)
	var sockets := int(ItemAttrView.parse_exc(it).socket) if not it.is_empty() else 0
	# B4: full config — 强化 / 追加 / 镶嵌孔 / 卓越短名; next-tier rate/gold kept.
	if it.is_empty():
		summary.text = "选择装备与宝石"
	else:
		summary.text = ItemAttrView.config_summary(it)
	if not rule.is_empty():
		var kind := str(rule.get("kind", ""))
		var kind_cn := kind
		match kind:
			"enhance":
				kind_cn = "强化"
			"add":
				kind_cn = "追加"
			"socket":
				kind_cn = "镶嵌"
		summary.text += "\n下一档 · %s → %d · 成功率 %d%% · 金币 %d" % [kind_cn, int(rule.get("target", 0)), rate, int(rule.get("gold", 0))]
		if kind == "enhance" and rate < 100:
			summary.text += "\n失败后强化等级 +%d" % int(rule.get("failLevel", 0))
	if sockets > 0:
		if not u_rule.is_empty():
			summary.text += "\n卸孔 · 清最高孔 %d · 成功率 %d%% · 金币 %d" % [sockets, int(u_rule.get("rate", 0)), int(u_rule.get("gold", 0))]
		else:
			summary.text += "\n卸孔 · 已镶嵌 %d 孔（需种子宝石）" % sockets
	if not jewel.is_empty():
		summary.text += "\n宝石：" + item_text(jewel)
	confirm.text = "确认强化 · 消耗 1 颗宝石" + (" + 1 张幸运符" if use_charm else "")
	confirm.disabled = pending or waiting_sync or not reason().is_empty()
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
	use_charm = false
	item_slot = slot
	displayed_level = int(GameApp.inventory.bag[slot].get("lvl",0))
	rebuild()

func select_jewel(slot: int) -> void:
	if pending or waiting_sync: return
	use_charm = false
	jewel_slot = slot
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
	pending = GameApp.send_enhance(item_slot,jewel_slot,use_charm)
	use_charm = false
	if pending: message.text = "等待服务器结果…"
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
		feedback(("强化成功！当前 +%d" if p.get("success",false) else "操作失败 · 宝石/金币已消耗，装备保留，当前 +%d") % displayed_level, bool(p.get("success",false)))
	else:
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
