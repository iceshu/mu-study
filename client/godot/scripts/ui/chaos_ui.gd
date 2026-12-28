extends "res://scripts/ui/gear_panel.gd"
var npc_id := 0
var slots: Array = []

func _ready() -> void:
	build("混沌机器 · 翅膀合成")
	GameApp.chaos_result.connect(result)
	rebuild()

func materials() -> Dictionary:
	var maya := 0
	var base := 0
	var lv := 0
	var bonus := 0
	var invalid := false
	for slot in slots:
		var it: Dictionary = GameApp.inventory.bag.get(slot,{})
		var tpl := int(it.get("tplId",0))
		var d := ServerRules.item_data(tpl)
		match tpl:
			203: maya += 1
			201: bonus += 5 * int(it.get("count",0))
			202: bonus += 4 * int(it.get("count",0))
			_:
				if d.get("type","") == "equip" and d.get("slot","") != "wings":
					base += 1
					lv = int(it.get("lvl",0))
				else: invalid = true
	var why := ""
	if maya != 1: why = "需要且只能选择一组玛雅之石"
	elif base != 1 or lv < 4: why = "需要一件 +4 或以上非翅膀装备"
	elif invalid: why = "有无效材料"
	elif GameApp.inventory.gold < 5000: why = "金币不足 5000"
	elif npc_id <= 0: why = "请从混沌 NPC 对话打开"
	return {"reason":why,"rate":mini(75,20+5*lv+bonus)}

func rebuild() -> void:
	clear_rows()
	rows.add_child(label("必需：1 颗玛雅之石 + 一件 ≥+4 非翅膀装备 + 5000 金币\n成功率 = 20% + 装备等级×5% + 祝福颗数×5% + 灵魂颗数×4%，上限75%。\n祝福/灵魂整组消耗，玛雅仅一颗。无论成败，装备和所选材料、金币均消耗！"))
	for slot in GameApp.inventory.bag:
		var it: Dictionary = GameApp.inventory.bag[slot]
		var tpl := int(it.tplId)
		var d := ServerRules.item_data(tpl)
		if tpl in [201,202,203] or (d.get("type","") == "equip" and d.get("slot","") != "wings"):
			button(rows,("✓ " if slots.has(slot) else "□ ") + item_text(it), toggle.bind(int(slot)))
	var m := materials()
	summary.text = "金币 %d / 5000 · 已选 %d 格 · 成功率 %d%%\n%s" % [GameApp.inventory.gold,slots.size(),m.rate,m.reason]
	confirm.text = "确认合成 · 消耗所选材料与 5000 金币"
	confirm.disabled = pending or waiting_sync or not str(m.reason).is_empty()

func toggle(slot: int) -> void:
	if pending or waiting_sync: return
	if slots.has(slot): slots.erase(slot)
	else: slots.append(slot)
	rebuild()

func submit() -> void:
	if pending or waiting_sync or not str(materials().reason).is_empty(): return
	pending = GameApp.send_chaos(npc_id,slots)
	if pending: message.text = "等待服务器结果…"
	rebuild()

func result(p: Dictionary) -> void:
	if not pending: return
	waiting_sync = bool(p.get("ok",false))
	var success := bool(p.get("success",false))
	result_icon.hide()
	var text := "未消耗 · " + str(p.get("msg","请求被拒绝"))
	if waiting_sync:
		text = "合成失败 · 材料与 5000 金币已消耗 · 本次 %d%%" % int(p.get("rate",0))
		if success:
			var tpl := int(p.get("resultTplId",0))
			text = "合成成功！%s (#%d) · 本次 %d%%" % [ServerRules.item_name(tpl),tpl,int(p.get("rate",0))]
			var path := "res://assets/ui/icons/item_%d.png" % tpl
			result_icon.texture = load(path) if ResourceLoader.exists(path) else null
			result_icon.show()
	feedback(text,success)
	rebuild()

func synced() -> void:
	if waiting_sync: slots.clear()
	super.synced()
