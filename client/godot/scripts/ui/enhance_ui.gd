extends "res://scripts/ui/gear_panel.gd"
var reforge: Control
var forge_tab: Button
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
	var header := box.get_child(0)
	forge_tab = button(header, "  卓越洗练  ", switch_tab)
	header.move_child(forge_tab, 1)
	reforge = preload("res://scripts/ui/reforge_tab.gd").new()
	reforge.hide()
	box.add_child(reforge)
	panel.minimum_size_changed.connect(fit, CONNECT_DEFERRED)
	GameApp.enhance_result.connect(result)
	GameApp.unsocket_result.connect(unsocket_result)
	rebuild()

func fit() -> void:
	super.fit()
	if reforge and reforge.visible:
		panel.size.y = minf(size.y-16,440)
		panel.position = (size-panel.size)/2

func switch_tab() -> void:
	if pending or waiting_sync or reforge.busy: return
	var show_forge := not reforge.visible
	if show_forge:
		reforge.slot = item_slot
	else:
		item_slot = reforge.slot
	for child in confirm.get_parent().get_children():
		if child.get_index() > 0:
			child.visible = not show_forge and child != result_icon
	reforge.visible = show_forge
	forge_tab.text = "  返回强化  " if show_forge else "  卓越洗练  "
	message.text = ""
	var heading := confirm.get_parent().get_child(0).get_child(0) as Label
	heading.text = "卓越洗练  /  装备工坊" if show_forge else "装备强化 / 追加 / 镶嵌 · +15"
	heading.add_theme_color_override("font_color",MuTheme.TEXT_GOLD)
	rebuild()
	fit.call_deferred()

func open_item(slot: int) -> void:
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

func rebuild() -> void:
	if reforge and reforge.visible:
		reforge.refresh()
		return
	clear_rows()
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
		summary.text += "\n下一档 · %s → %d · 成功率 %d%% · 金币 %d" % [kind_cn, int(rule.get("target", 0)), int(rule.get("rate", 0)), int(rule.get("gold", 0))]
		if kind == "enhance":
			summary.text += "\n失败后强化等级 +%d" % int(rule.get("failLevel", 0))
	if sockets > 0:
		if not u_rule.is_empty():
			summary.text += "\n卸孔 · 清最高孔 %d · 成功率 %d%% · 金币 %d" % [sockets, int(u_rule.get("rate", 0)), int(u_rule.get("gold", 0))]
		else:
			summary.text += "\n卸孔 · 已镶嵌 %d 孔（需种子宝石）" % sockets
	if not jewel.is_empty():
		summary.text += "\n宝石：" + item_text(jewel)
	confirm.text = "确认强化 · 消耗 1 颗宝石"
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
	item_slot = slot
	displayed_level = int(GameApp.inventory.bag[slot].get("lvl",0))
	rebuild()

func select_jewel(slot: int) -> void:
	if pending or waiting_sync: return
	jewel_slot = slot
	rebuild()

func submit() -> void:
	if pending or waiting_sync or not reason().is_empty(): return
	mode = "enhance"
	pending = GameApp.send_enhance(item_slot,jewel_slot)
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
