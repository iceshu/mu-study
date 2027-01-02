extends ScrollContainer

signal request(action: String, id: int)
const Row = preload("res://scripts/ui/social_row.gd")
const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const Ink = preload("res://scripts/ui/mu_theme.gd")
var rows := VBoxContainer.new()

func _ready() -> void:
	horizontal_scroll_mode = SCROLL_MODE_DISABLED
	rows.size_flags_horizontal = SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 6)
	add_child(rows)

func render(tab: String, data: Dictionary) -> void:
	visible = tab in ["shop", "warehouse", "skills", "pact"]
	if not visible:
		return
	for old in rows.get_children():
		rows.remove_child(old)
		old.queue_free()
	var supply: Dictionary = data.get("supply", {})
	var mine: Dictionary = {}
	for row in data.get("members", []):
		if int(row.accountId) == GameApp.my_account_id:
			mine = row
	if mine.is_empty() or supply.is_empty():
		Row.cell(rows, "请先加入战盟" if mine.is_empty() else "战盟物资暂未开放", Ink.TEXT_SUB)
		return
	var level := int(data.level)
	var balance := int(mine.balance)
	var leader := GameApp.my_account_id == int(data.leaderId)
	if tab == "pact":
		_pacts(supply, leader)
		return
	if tab == "skills":
		var funds := int(supply.funds)
		Row.cell(rows, "战盟资金  %d     ·     盟主研究，全员生效     ·     双线汇合解锁破阵" % funds, Ink.TEXT_GOLD)
		var learned := {0: true}
		var names := {}
		for skill in supply.skills:
			var id := int(skill.id)
			var parent := int(skill.parent)
			learned[id] = skill.active
			names[id] = skill.name
			var also := int(skill.get("also", 0))
			var line := _line(skill.active)
			Row.cell(line, "   %02d   %s" % [id, skill.name], Ink.TEXT_GOLD, 92)
			var benefit: String = "经验 +%d%%" % skill.exp if skill.exp else "金币 +%d%%" % skill.gold
			if skill.get("raid", 0):
				benefit = "远征 +%d%%" % skill.raid
			Row.cell(line, benefit, Ink.TEXT_MAIN)
			var requires := str(names[parent]) if parent else "基础"
			if also:
				requires += " + " + str(names[also])
			Row.cell(line, "前置  " + requires if parent else requires, Ink.TEXT_SUB, 136)
			Row.cell(line, "%d 资金" % skill.cost, Ink.TEXT_SUB, 80)
			var lock := ""
			if skill.active:
				lock = "已激活"
			elif level < skill.level:
				lock = "盟 Lv.%d" % skill.level
			elif not learned[parent] or not learned[also]:
				lock = "未解锁"
			elif not leader:
				lock = "仅盟主"
			elif funds < skill.cost:
				lock = "经验不足"
			_action(line, "激活", lock, "learn", id)
		return
	var vault := tab == "warehouse"
	var hint := "备货消耗贡献，与商店共用限额 · 全盟可领" if vault else "每日零点重置限购 · 兑换后邮件发放"
	var earned := int(mine.get("contribution", balance))
	var tiers := [0]
	for item in supply.offers:
		var threshold := int(item.get("earned", 0))
		if not tiers.has(threshold):
			tiers.append(threshold)
	tiers.sort()
	var tier := tiers.bsearch(earned, false)
	var next := "已满阶" if tier == tiers.size() else "晋阶还差 %d" % (int(tiers[tier]) - earned)
	if tiers.size() > 1:
		hint = "本盟累计 %d  ·  %d 阶  ·  %s  ·  %s" % [earned, tier, next, "备货共限额" if vault else "邮件发放"]
	Row.cell(rows, "可用贡献  %d     ·     %s" % [balance, hint], Ink.TEXT_GOLD)
	for offer in supply.offers:
		var tpl := int(offer.tpl)
		var left := int(offer.daily) - int(mine.get("bought", {}).get(str(tpl), 0))
		var takes := int(offer.daily) - int(mine.get("taken", {}).get(str(tpl), 0))
		var need := int(offer.get("earned", 0))
		var locked := level < int(offer.level) or earned < need
		var line := _line(not locked and (offer.stock > 0 if vault else left > 0))
		var icon := TextureRect.new()
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.custom_minimum_size.x = 54
		var path := "res://assets/ui/icons/item_%d.png" % tpl
		if ResourceLoader.exists(path):
			icon.texture = load(path)
		line.add_child(icon)
		if tiers.size() > 1:
			Row.cell(line, "%d 阶" % tiers.bsearch(need, false), Ink.TEXT_GOLD if earned >= need else Ink.TEXT_SUB, 42)
		Row.cell(line, str(offer.name), Ink.TEXT_MAIN)
		Row.cell(line, "%d 贡献" % offer.cost, Ink.TEXT_GOLD, 84)
		var lock := ""
		if earned < need:
			lock = "累计 %d" % need
		elif locked:
			lock = "盟 Lv.%d" % offer.level
		elif left <= 0:
			lock = "已兑完"
		elif balance < offer.cost:
			lock = "贡献不足"
		if vault:
			Row.cell(line, "库存 %d" % offer.stock, Ink.TEXT_SUB, 68)
			_action(line, "备货", lock, "stock", tpl)
			var reason := "已领完" if takes <= 0 else ("暂无" if offer.stock <= 0 else "")
			_action(line, "领取 ×1", lock if locked else reason, "take", tpl)
		else:
			Row.cell(line, "今日可兑  %d / %d" % [left, offer.daily], Ink.TEXT_SUB, 140)
			_action(line, "兑换", lock, "buy", tpl)

func _pacts(supply: Dictionary, leader: bool) -> void:
	Row.cell(rows, "双盟协约   ·   双方远征伤害 +%d%%   ·   盟主签订，仅限一盟" % supply.pactRaid, Ink.TEXT_GOLD)
	var lock := "" if leader else "仅盟主"
	if supply.partners.is_empty():
		Row.cell(rows, "暂无可结盟的战盟，请稍后刷新", Ink.TEXT_SUB)
	for peer in supply.partners:
		var id := int(peer.id)
		var line := _line(peer.state in ["allied", "incoming"])
		Row.crown(line)
		Row.cell(line, "  " + str(peer.name), Ink.TEXT_GOLD)
		match peer.state:
			"incoming":
				Row.cell(line, "邀我结盟", Ink.TEXT_MAIN)
				_action(line, "婉拒", lock, "pact_decline", id)
				_action(line, "接受", lock, "pact_accept", id)
			"outgoing":
				Row.cell(line, "等待对方确认", Ink.TEXT_SUB)
				_action(line, "撤回", lock, "pact_cancel", id)
			"allied":
				Row.cell(line, "已结盟  ·  增益生效中", Ink.TEXT_MAIN)
				_action(line, "解除联盟", lock, "pact_break", id)
			_:
				Row.cell(line, "可缔约", Ink.TEXT_SUB)
				_action(line, "邀请结盟", lock, "pact_offer", id)

func _line(lit: bool) -> HBoxContainer:
	var line := HBoxContainer.new()
	line.custom_minimum_size.y = 56
	Row.band(line, lit)
	rows.add_child(line)
	return line

func _action(line: Control, title: String, reason: String, action: String, id: int) -> void:
	var btn := Button.new()
	btn.name = action
	btn.text = title if reason.is_empty() else reason
	btn.disabled = not reason.is_empty()
	btn.custom_minimum_size = Vector2(90, 44)
	btn.size_flags_vertical = SIZE_SHRINK_CENTER
	btn.add_theme_font_size_override("font_size", Ink.FS_SMALL)
	PanelSkin.chip(btn, not btn.disabled and action != "stock")
	btn.pressed.connect(func(): request.emit(action, id))
	line.add_child(btn)
