## Inventory / shop / vault / gear / stats S2C handlers + related C2S helpers.
extends RefCounted
var app: Node

func _init(owner: Node) -> void:
	app = owner


func routes() -> Dictionary:
	return {
		Proto.S2C_ENHANCE_RESULT: handle_gear_result,
		Proto.S2C_INHERIT_RESULT: handle_gear_result,
		Proto.S2C_ATTUNE_RESULT: handle_gear_result,
		Proto.S2C_REFORGE_RESULT: handle_gear_result,
		Proto.S2C_CHAOS_RESULT: handle_gear_result,
		Proto.S2C_UNSOCKET_RESULT: handle_gear_result,
		Proto.S2C_INVENTORY_SYNC: handle_inventory_sync,
		Proto.S2C_VAULT_SYNC: handle_vault_sync,
		Proto.S2C_SHOP_RESULT: handle_shop_result,
		Proto.S2C_EQUIP_RESULT: handle_equip_result,
		Proto.S2C_GEAR_SCORE: handle_bag_result,
		Proto.S2C_DISCARD_RESULT: handle_bag_result,
		Proto.S2C_EXPAND_BAG_RESULT: handle_bag_result,
		Proto.S2C_RECYCLE_RESULT: handle_recycle_result,
		Proto.S2C_SALVAGE_RESULT: handle_salvage_result,
		Proto.S2C_RUNE_RESULT: handle_rune_result,
		Proto.S2C_GEM_RESULT: handle_gem_result,
		Proto.S2C_DAILY_STATE: handle_daily_state,
		Proto.S2C_DAILY_RESULT: handle_daily_result,
		Proto.S2C_OFFLINE_SUMMARY: handle_offline_summary,
		Proto.S2C_OFFLINE_CLAIM_RESULT: handle_offline_claim,
		Proto.S2C_DYE_RESULT: handle_gear_result,
		Proto.S2C_ADD_STAT_RESULT: handle_add_stat_result,
	}

func handle_daily_state(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		app.set_daily_state(payload)

func handle_daily_result(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		app.toast.emit(("领取成功 · " if payload.get("ok", false) else "领取失败 · ") + str(payload.get("msg", "")))

func handle_offline_summary(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		app.set_offline_rewards(payload)

func handle_offline_claim(_cmd: int, _seq: int, payload: Variant) -> void:
	if not payload is Dictionary:
		return
	if payload.get("ok", false):
		app.set_offline_rewards({})
		app.toast.emit("离线收益已领取")
	else:
		app.toast.emit(str(payload.get("msg", "领取失败，请重试")))

func handle_gem_result(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		app.gem_result.emit(payload)
		app.toast.emit(str(payload.get("msg", "")))

func handle_rune_result(_cmd: int, seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		if seq == 0 and payload.get("msg", "") != "":
			app.toast.emit(str(payload.msg))
		app.rune_result.emit(payload)

func handle_salvage_result(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		app.salvage_result.emit(payload)

func handle_recycle_result(_cmd: int, _seq: int, payload: Variant) -> void:
	if not payload is Dictionary:
		return
	if payload.get("ok", false):
		if payload.get("sold", false):
			app.toast.emit("已出售 %d 件 · 金币 +%d" % [payload.count, payload.gold])
			return
		app.toast.emit("已回收 %d 件 · 金币 +%d · 经验 +%d" % [payload.count, payload.gold, payload.exp])
	else:
		app.toast.emit("批量操作失败：" + str(payload.get("msg", "")))

func handle_bag_result(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		app.toast.emit(("操作成功：" if bool(payload.get("ok", false)) else "操作失败：") + str(payload.get("msg", "")))

func handle_gear_result(cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		gear_result(cmd, payload)

func handle_inventory_sync(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		var was_full: bool = app.inventory.bag.size() >= app.inventory.capacity
		app.inventory.apply_sync(payload)
		if not was_full and app.inventory.bag.size() >= app.inventory.capacity:
			app.toast.emit("背包已满 · 打开背包回收或扩容，溢出物品请查邮件")

func handle_vault_sync(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		apply_vault_sync(payload)

func handle_shop_result(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		# Do not apply result.gold or mutate items: 1026 is authoritative.
		app.shop_result.emit(payload)
		app.toast.emit(("交易成功：" if bool(payload.get("ok", false)) else "交易失败：") + str(payload.get("msg", "")))

func handle_equip_result(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		app.inventory.apply_equip_result(payload)
		app.toast.emit(("穿脱成功：" if bool(payload.get("ok", false)) else "穿脱失败：") + str(payload.get("msg", "")))

func handle_add_stat_result(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		apply_add_stat_result(payload)

func activate_bag_slot(slot: int) -> void:
	var item: Dictionary = app.inventory.bag.get(slot, {})
	var tpl_id := int(item.get("tplId", 0))
	match ServerRules.item_type(tpl_id):
		"hp", "mp", "treasure": send_use_item(tpl_id)
		"equip": send_inventory_cmd(Proto.C2S_EQUIP, {"slot": slot})

func send_use_item(tpl_id: int) -> void:
	if ServerRules.item_type(tpl_id) in ["hp", "mp", "treasure"]:
		send_inventory_cmd(Proto.C2S_USE_ITEM, {"tplId": tpl_id})

func send_unequip(slot: String) -> void:
	if app.inventory.equip.has(slot):
		send_inventory_cmd(Proto.C2S_UNEQUIP, {"equipSlot": slot})


func shop_buy_payload(shop_id: int, tpl_id: int, count: int) -> Dictionary:
	var npc_id: int = app.shop_npc_id
	if int(ServerRules.NPC_SHOPS.get(npc_id, 0)) != shop_id:
		npc_id = (9201 if shop_id == 1 else 9202) if app.map_id == "devias" else shop_id
	return {"npcId": npc_id, "tplId": tpl_id, "count": count}

func shop_sell_payload(bag_slot: int, count: int) -> Dictionary:
	return {"npcId": app.shop_npc_id, "slot": bag_slot, "count": count}

func send_shop_buy(shop_id: int, tpl_id: int, count: int, expected := 0) -> bool:
	var offers: Dictionary = ServerRules.SHOPS.get(shop_id, {})
	if tpl_id < 0 and count == 1 and not offers.is_empty():
		var receipt: Dictionary = app.inventory.buybacks.get(-tpl_id, {})
		if receipt.is_empty():
			app.toast.emit("回购记录已失效")
			return false
		offers = {tpl_id: int(receipt.price)}
	if not offers.has(tpl_id) or count < 1 or count > 999:
		app.toast.emit("无效商品或数量")
		return false
	var unit := expected if expected > 0 else int(offers[tpl_id])
	if app.inventory.gold < unit * count:
		app.toast.emit("金币不足")
		return false
	var payload := shop_buy_payload(shop_id, tpl_id, count)
	if expected > 0:
		payload.expectedUnit = expected
	app.shop_npc_id = int(payload.npcId)
	return send_shop_cmd(Proto.C2S_SHOP_BUY, payload)

func send_shop_sell(bag_slot: int, count: int, expected := 0) -> bool:
	var item: Dictionary = app.inventory.bag.get(bag_slot, {})
	if app.shop_npc_id <= 0 or count <= 0 or count != int(item.get("count", 0)) or ServerRules.sell_price(int(item.get("tplId", 0))) <= 0:
		app.toast.emit("只能出售可交易的整组物品")
		return false
	var payload := shop_sell_payload(bag_slot, count)
	if expected > 0:
		payload.expectedUnit = expected
	return send_shop_cmd(Proto.C2S_SHOP_SELL, payload)

func send_shop_cmd(cmd: int, payload: Dictionary) -> bool:
	if app.offline or not app.client.is_open():
		app.toast.emit("未连接服务器")
		return false
	if app.client.send_cmd(cmd, payload) < 0:
		return false
	app.shop_send_count += 1
	return true

func add_stat_payload(stat: String) -> Dictionary:
	return {"stat": str(stat)}

func request_add_stat(stat: String) -> bool:
	var key := str(stat).strip_edges()
	if key not in ["str", "agi", "vit", "ene"]:
		app.toast.emit("加点失败：无效属性")
		return false
	return send_add_stat_cmd(Proto.C2S_ADD_STAT_POINT, add_stat_payload(key))

func send_add_stat_cmd(cmd: int, payload: Dictionary) -> bool:
	app.inventory_command_requested.emit(cmd, payload)
	if app.offline or not app.client.is_open():
		app.toast.emit("未连接服务器")
		return false
	if not app.client.game_commands_enabled:
		app.toast.emit("会话未就绪，正在恢复连接")
		return false
	if app.client.send_cmd(cmd, payload) < 0:
		return false
	return true

func apply_add_stat_result(payload: Dictionary) -> void:
	if not (payload is Dictionary):
		return
	var ok := bool(payload.get("ok", false))
	if payload.has("str"):
		app.stat_str = int(payload.get("str", app.stat_str))
	if payload.has("agi"):
		app.stat_agi = int(payload.get("agi", app.stat_agi))
	if payload.has("vit"):
		app.stat_vit = int(payload.get("vit", app.stat_vit))
	if payload.has("ene"):
		app.stat_ene = int(payload.get("ene", app.stat_ene))
	if payload.has("freePoints"):
		app.free_points = int(payload.get("freePoints", app.free_points))
	# Keep latest_attrs in sync so equip/item_detail read the same numbers.
	if not app.latest_attrs.is_empty() or ok:
		app.latest_attrs["str"] = app.stat_str
		app.latest_attrs["agi"] = app.stat_agi
		app.latest_attrs["vit"] = app.stat_vit
		app.latest_attrs["ene"] = app.stat_ene
		app.latest_attrs["freePoints"] = app.free_points
	app.stat_points_changed.emit()
	if not ok:
		var reason := str(payload.get("msg", "失败")).strip_edges()
		app.toast.emit("加点失败：%s" % (reason if not reason.is_empty() else "未知错误"))

func vault_req_payload(npc_id: int, slot: int = 0) -> Dictionary:
	return {"npcId": int(npc_id), "slot": int(slot)}

func request_vault_open(npc_id: int) -> bool:
	app.vault_npc_id = int(npc_id)
	return send_vault_cmd(Proto.C2S_VAULT_OPEN, vault_req_payload(app.vault_npc_id, 0))

func request_vault_put(slot: int) -> bool:
	if app.vault_npc_id <= 0:
		app.toast.emit("请从仓库 NPC 对话打开")
		return false
	return send_vault_cmd(Proto.C2S_VAULT_PUT, vault_req_payload(app.vault_npc_id, slot))

func request_vault_take(slot: int) -> bool:
	if app.vault_npc_id <= 0:
		app.toast.emit("请从仓库 NPC 对话打开")
		return false
	return send_vault_cmd(Proto.C2S_VAULT_TAKE, vault_req_payload(app.vault_npc_id, slot))

func send_vault_cmd(cmd: int, payload: Dictionary) -> bool:
	app.inventory_command_requested.emit(cmd, payload)
	if app.offline or not app.client.is_open():
		app.toast.emit("未连接服务器")
		return false
	if not app.client.game_commands_enabled:
		app.toast.emit("会话未就绪，正在恢复连接")
		return false
	if app.client.send_cmd(cmd, payload) < 0:
		return false
	app.vault_send_count += 1
	return true

func apply_vault_sync(payload: Dictionary) -> void:
	if not (payload is Dictionary):
		return
	if not bool(payload.get("ok", false)):
		var reason := str(payload.get("msg", "失败")).strip_edges()
		if not reason.is_empty() and reason != "ok":
			app.toast.emit("仓库：" + reason)
		app.vault_sync.emit(payload)
		return
	app.vault_slots.clear()
	for item in payload.get("slots", []):
		if not (item is Dictionary):
			continue
		var index := int(item.get("slot", -1))
		if index >= 0 and index < clampi(int(payload.get("capacity", 40)), 40, 120) and int(item.get("tplId", 0)) > 0 and int(item.get("count", 0)) > 0:
			app.vault_slots[index] = item.duplicate(true)
	app.vault_sync.emit(payload)

func enhance_payload(item_slot: int, jewel_slot: int, use_charm := false) -> Dictionary:
	return {"itemSlot": item_slot, "jewelSlot": jewel_slot, "useCharm": use_charm}

func unsocket_payload(item_slot: int, jewel_slot: int, socket: int = 0) -> Dictionary:
	return {"itemSlot": item_slot, "jewelSlot": jewel_slot, "socket": socket}

func chaos_payload(npc_id: int, slots: Array) -> Dictionary:
	return {"npcId": npc_id, "slots": slots.duplicate()}

func send_enhance(item_slot: int, jewel_slot: int, use_charm := false) -> bool:
	return send_gear_cmd(Proto.C2S_ENHANCE, enhance_payload(item_slot, jewel_slot, use_charm))

func send_unsocket(item_slot: int, jewel_slot: int, socket: int = 0) -> bool:
	return send_gear_cmd(Proto.C2S_UNSOCKET, unsocket_payload(item_slot, jewel_slot, socket))

func send_chaos(npc_id: int, slots: Array) -> bool:
	return send_gear_cmd(Proto.C2S_CHAOS_COMBINE, chaos_payload(npc_id, slots))

func dye_payload(slot: String, color_r: int, color_g: int, color_b: int) -> Dictionary:
	return {"equipSlot": String(slot), "color": {"r": int(color_r), "g": int(color_g), "b": int(color_b)}}

func send_dye(slot: String, color: Color) -> bool:
	return send_gear_cmd(Proto.C2S_DYE, dye_payload(slot, int(color.r * 255), int(color.g * 255), int(color.b * 255)))

func send_gear_cmd(cmd: int, payload: Dictionary) -> bool:
	app.inventory_command_requested.emit(cmd, payload)
	if app.offline or not app.client.is_open():
		app.toast.emit("未连接服务器")
		return false
	return app.client.send_cmd(cmd, payload) >= 0

func gear_result(cmd: int, payload: Dictionary) -> void:
	# Results never own inventory/gold; the server follows spent results with 1026.
	if cmd == Proto.S2C_INHERIT_RESULT:
		app.inherit_result.emit(payload)
	elif cmd == Proto.S2C_ATTUNE_RESULT:
		app.attune_result.emit(payload)
		app.toast.emit(str(payload.get("msg", "")))
	elif cmd == Proto.S2C_REFORGE_RESULT:
		app.reforge_result.emit(payload)
	elif cmd == Proto.S2C_ENHANCE_RESULT:
		app.enhance_result.emit(payload)
		app.toast.emit(("强化成功 +%d" if payload.get("success", false) else "强化未成功 · 当前 +%d") % int(payload.get("level", 0)) if payload.get("ok", false) else str(payload.get("msg", "强化被拒绝")))
	elif cmd == Proto.S2C_UNSOCKET_RESULT:
		app.unsocket_result.emit(payload)
		if payload.get("ok", false):
			app.toast.emit("卸孔成功 · 孔%d" % int(payload.get("socket", 0)) if payload.get("success", false) else "卸孔未成功 · 宝石/金币已消耗")
		else:
			app.toast.emit(str(payload.get("msg", "卸孔被拒绝")))
	elif cmd == Proto.S2C_DYE_RESULT:
		if payload is Dictionary and bool(payload.get("ok", false)):
			var slot: String = str(payload.get("equipSlot", ""))
			var c: Variant = payload.get("color", null)
			if not slot.is_empty() and c is Dictionary:
				app.inventory.equip[slot] = {
					"tplId": int(app.inventory.equip.get(slot, {}).get("tplId", 0)),
					"color": Color(float(c.get("r", 0)) / 255.0, float(c.get("g", 0)) / 255.0, float(c.get("b", 0)) / 255.0, 1.0),
				}
				app.inventory.changed.emit()
		app.dye_result.emit(payload)
		app.toast.emit("染色成功 · 部件已变色" if payload.get("ok", false) else str(payload.get("msg", "染色被拒绝")))
	else:
		app.chaos_result.emit(payload)
		app.toast.emit("合成成功 · " + ServerRules.item_name(int(payload.get("resultTplId", 0))) if payload.get("success", false) else ("合成失败，材料与金币已消耗" if payload.get("ok", false) else str(payload.get("msg", "合成被拒绝"))))


func send_inventory_cmd(cmd: int, payload: Dictionary) -> void:
	app.inventory_command_requested.emit(cmd, payload)
	if app.offline or not app.client.is_open():
		app.toast.emit("未连接服务器")
		return
	app.client.send_cmd(cmd, payload)

