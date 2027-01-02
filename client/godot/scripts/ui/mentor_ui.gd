extends Control

const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const MU = preload("res://scripts/ui/mu_theme.gd")
const DIM := Color("c3ab84")
const JADE := Color("8ddcb3")
var panel := Control.new()
var target := LineEdit.new()
var state: Dictionary = {}
var remove: Array[Button] = []
var suggest: Button
var invite: Button
var accept: Button
var decline: Button
var confirm := ""
var status := ""
var shop_tab: Button
var shopping := false
var buy: Array[Button] = []
var selected := -1
var roster: Array[Button] = []
var focus_name := ""
var task_level := 0
var task_paid := 0
var next_level := 0
var guidance := ""
var remaining_rewards := ""

var jumps: Array[Button] = []
var gifts: Array[Button] = []
const GIFT_NAMES := ["灵魂宝石 ×3", "玛雅之石 ×2"]

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	z_index = 22
	var shade := ColorRect.new()
	shade.color = MU.PANEL_SHADE
	add_child(shade)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(panel)
	panel.size = Vector2(788, 364)
	panel.draw.connect(_paint)
	resized.connect(_fit)
	_fit()
	var close := _button("✕", 726, 7, 44)
	MU.apply_close_button(close)
	close.pressed.connect(queue_free)
	panel.add_child(target)
	target.position = Vector2(24, 282)
	target.size = Vector2(296, 44)
	target.placeholder_text = "输入在线角色名"
	target.add_theme_font_override("font", MU.body_font())
	target.add_theme_font_size_override("font_size", 17)
	target.add_theme_stylebox_override("normal", PanelSkin.face(false))
	target.max_length = 32
	suggest = _button("匹配在线师父", 46, 216, 166, true)
	suggest.pressed.connect(func(): GameApp.mentor_action("suggest"))
	invite = _button("发起邀请", 330, 282, 120, true)
	invite.pressed.connect(func():
		if target.editable:
			GameApp.mentor_action("invite", target.text)
		else:
			GameApp.mentor_action("info")
	)
	accept = _button("接受", 278, 282, 82, true)
	decline = _button("婉拒", 368, 282, 82)
	accept.pressed.connect(func(): GameApp.mentor_action("accept", str(state.invite)))
	decline.pressed.connect(func(): GameApp.mentor_action("decline", str(state.invite)))
	for i in 3:
		var b := _button("解除", 368, 102 + i*58, 82)
		b.pressed.connect(_dissolve.bind(i))
		remove.append(b)
		var row := Button.new()
		panel.add_child(row)
		row.flat = true
		row.position = Vector2(24,100+i*58)
		row.size = Vector2(336,49)
		row.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		row.pressed.connect(_select_task.bind(i))
		roster.append(row)
		var jump := _button("传送", 280, 102 + i*58, 78, true)
		jump.tooltip_text = "前往在线徒弟身边 · 冷却 60 秒"
		jump.pressed.connect(_teleport.bind(i))
		jumps.append(jump)
	shop_tab = _button("师徒商店", 574, 7, 130, true)
	shop_tab.pressed.connect(func():
		shopping = not shopping
		_update(state)
		status = ""
	)
	for i in 3:
		var b := _button("兑换", 350, 111 + i*70, 96, true)
		b.pressed.connect(_exchange.bind(i))
		buy.append(b)
	for i in 2:
		var gift := _button(GIFT_NAMES[i], 488+i*141, 310, 135, true)
		gift.pressed.connect(_claim.bind(i))
		gifts.append(gift)
	GameApp.mentor_changed.connect(_update)
	_update({})
	GameApp.mentor_action("info")

func _fit() -> void:
	var k := minf(1.0, minf((size.x-8)/panel.size.x, (size.y-8)/panel.size.y))
	panel.scale = Vector2.ONE * k
	panel.position = ((size-panel.size*k)*0.5).round()

func _button(caption: String, x: int, y: int, w: int, active := false) -> Button:
	var b := Button.new()
	panel.add_child(b)
	PanelSkin.chip(b, active)
	b.add_theme_font_override("font", MU.body_font())
	b.add_theme_font_size_override("font_size", 17)
	b.text = caption
	b.position = Vector2(x,y)
	b.size = Vector2(w,44)
	return b

func _teleport(i: int) -> void:
	GameApp.mentor_action("teleport", str(state.rows[i].name))

func _dissolve(i: int) -> void:
	var who := str(state.rows[i].name)
	if confirm == who:
		GameApp.mentor_action("dissolve", who)
		return
	confirm = who
	for b in remove: b.text = "解除"
	remove[i].text = "确认"
	status = "解除后双方 %d 小时内无法重结师徒" % int(state.rules.hours)
	panel.queue_redraw()

func _balance_preview(cost: int) -> String:
	var left := int(state.points) - cost
	return "兑换后剩 %d 点" % left if left >= 0 else "还差 %d 点" % -left

func _exchange(i: int) -> void:
	if not shopping or buy[i].disabled: return
	var offer: Dictionary = state.rules.shop.offers[i]
	if selected == i:
		selected = -1
		buy[i].text = "兑换"
		status = ""
		GameApp.mentor_buy(int(offer.id), int(offer.cost), int(state.serial))
	else:
		selected = i
		for b in buy: b.text = "不足" if b.disabled else "兑换"
		buy[i].text = "确认"
		status = "花 %d 点换 %s ×1 · %s，确认？" % [int(offer.cost), offer.name, _balance_preview(int(offer.cost))]
	panel.queue_redraw()

func _claim(i: int) -> void:
	if gifts[i].text == "确认领取":
		GameApp.mentor_gift(["soul", "chaos"][i], int(state.giftSerial))
		return
	for j in 2: gifts[j].text = "确认领取" if i == j else GIFT_NAMES[j]
	status = "本份出师礼选择「%s」？" % GIFT_NAMES[i]
	panel.queue_redraw()

func _update(data: Dictionary) -> void:
	state = data
	status = str(data.get("msg", ""))
	confirm = ""
	selected = -1
	var shop: Dictionary = data.get("rules", {}).get("shop", {})
	shop_tab.visible = data.has("serial") and shop.get("offers", []).size() == 3
	shopping = shopping and shop_tab.visible
	for i in 2:
		gifts[i].visible = not shopping and int(data.get("gifts",0)) > 0
		gifts[i].text = GIFT_NAMES[i]
	shop_tab.text = "返回师徒堂" if shopping else "师徒商店"
	for i in 3:
		buy[i].visible = shopping
		if shopping:
			buy[i].disabled = int(data.points) < int(shop.offers[i].cost)
			buy[i].text = "不足" if buy[i].disabled else "兑换"
	var rows: Array = data.get("rows", [])
	for i in 3:
		remove[i].visible = not shopping and i < rows.size()
		jumps[i].visible = remove[i].visible and rows[i].role == "徒弟" and rows[i].online
		remove[i].text = "解除"
		roster[i].visible = remove[i].visible
	var index := 0
	for i in rows.size():
		if rows[i].name == focus_name: index = i
	_select_task(index)
	var pending := str(data.get("invite", "")) != ""
	accept.visible = pending and not shopping
	decline.visible = pending and not shopping
	target.visible = not pending and not shopping
	invite.visible = not pending and not shopping
	var bound: bool = not rows.is_empty() and rows[0].role == "师父"
	var full := rows.size() >= int(data.get("rules", {}).get("capacity", 3))
	var cooling := int(data.get("cooldown", 0)) > 0
	target.editable = target.visible and not (bound or full or cooling)
	invite.text = "发起邀请" if target.editable else "刷新状态"
	if not target.editable: target.clear()
	target.placeholder_text = "输入在线角色名"
	if bound: target.placeholder_text = "已有师父"
	elif full: target.placeholder_text = "徒弟名额已满"
	elif cooling: target.placeholder_text = "解除冷却中"
	suggest.visible = target.visible and rows.is_empty() and int(data.get("level", 0)) < int(data.get("rules", {}).get("below", 0)) and int(data.get("paid", 0)) < 100 and int(data.get("cooldown", 0)) == 0
	if suggest.visible and not str(data.get("suggestion", "")).is_empty():
		target.text = data.suggestion
	panel.queue_redraw()

func _select_task(index: int) -> void:
	var rows: Array = state.get("rows", [])
	var row: Dictionary = {} if rows.is_empty() else rows[index]
	focus_name = str(row.get("name", ""))
	var mine: bool = row.get("role", "") == "师父"
	var progress: Dictionary = state if mine or rows.is_empty() else row
	task_level = int(progress.get("level", 0))
	task_paid = int(progress.get("paid", 0))
	next_level = 0
	var gold := 0
	var gems := 0
	for reward in state.get("rules", {}).get("rewards", []):
		if int(reward.level) <= task_paid: continue
		if next_level == 0: next_level = int(reward.level)
		gold += int(reward.gold)
		gems += int(reward.gems)
	remaining_rewards = "每人还可得 %s 金币、祝福宝石 ×%d" % [_gold_amount(gold), gems] if next_level else "各档奖励已寄送，请查收邮件"
	guidance = ""
	if not rows.is_empty():
		if row.online:
			guidance = "同图组队 · 徒弟经验 +%d%%" % int(state.rules.bonus)
		else:
			guidance = "师父离线 · 可独自升级完成任务" if mine else "徒弟离线 · 上线后可同图组队"
		if confirm:
			confirm = ""
			status = ""
			for b in remove: b.text = "解除"
	panel.queue_redraw()

func _gold_amount(gold: int) -> String:
	return "%d万" % (gold/10000) if gold % 10000 == 0 else str(gold)

func _text(x: int, y: int, s: String, px := 16, color := Color("f5e6cc"), width := -1) -> void:
	panel.draw_string(MU.title_font() if px >= 22 else MU.body_font(), Vector2(x,y), s, HORIZONTAL_ALIGNMENT_LEFT, width, px, color)

func _paint() -> void:
	var rect := Rect2(Vector2.ZERO, panel.size)
	PanelSkin.draw_window(panel, rect)
	MU.draw_gold_corners(panel, rect.grow(-4), 20)
	_text(24, 39, "师徒商店" if shopping else "师徒堂", 26, MU.GOLD_HI)
	_text(156, 37, "师徒值   %d" % int(state.get("points",0)), 18, MU.TEXT_GOLD)
	_text(306, 37, str(state.get("title", "")), 17, JADE)
	var cfg: Dictionary = state.get("rules", {})
	if cfg.is_empty():
		_text(26, 110, status if status else "等待服务器同步…")
		return
	panel.draw_rect(Rect2(469, 72, 1, 270), Color("664c2c"))
	if shopping:
		_paint_shop(cfg)
		return
	_text(409, 36, "徒弟组队经验 +%d%%" % int(cfg.bonus), 15, JADE)
	var rows: Array = state.rows
	var pupil: bool = not rows.is_empty() and rows[0].role == "师父"
	_text(26, 86, "我的师父" if pupil or suggest.visible else "门下弟子    %d / %d" % [rows.size(), int(cfg.capacity)], 18, MU.TEXT_GOLD)
	var online := 0
	for row in rows:
		if row.online: online += 1
	if not rows.is_empty():
		_text(210,85,"我的出师进度" if pupil else "在线 %d/%d    ·    点选查看任务" % [online,rows.size()],15,JADE if online else DIM)
	if pupil:
		_text(36,190,"我的修行    Lv.%d  →  Lv.%d" % [task_level,next_level] if next_level else "已出师",19,MU.TEXT_GOLD)
		_text(36,224,"完成日常、组队打怪，提升等级。",16)
		_text(36,254,"首次达到各档等级，师徒各得一封奖励邮件。",16,DIM)
	if rows.is_empty():
		_text(46, 161, "尚未结为师徒", 20, MU.TEXT_GOLD)
		_text(46, 198, "匹配只填入名字，发起邀请后等对方确认。" if suggest.visible else "输入角色名，邀请好友拜师或收徒。", 16, DIM)
	for i in rows.size():
		var r: Dictionary = rows[i]
		var y: int = 100 + i*58
		panel.draw_style_box(PanelSkin.face(false), Rect2(24,y,336,49))
		if r.name == focus_name:
			panel.draw_rect(Rect2(24,y,336,49),MU.TEXT_GOLD,false,1.5)
		panel.draw_circle(Vector2(40,y+24), 5, JADE if r.online else DIM)
		if not r.online: panel.draw_circle(Vector2(40,y+24), 3, Color("18151b"))
		_text(52,y+30,str(r.name),17,MU.TEXT_MAIN,116)
		_text(173,y+30,"在线" if r.online else "离线",15,JADE if r.online else DIM)
		_text(213,y+30,"Lv.%d" % int(r.level),15,DIM)
		if jumps[i].visible: continue
		var lv := int(state.level if pupil else r.level)
		_text(283,y+22,"%d / 100" % lv,14,MU.TEXT_GOLD)
		panel.draw_rect(Rect2(280,y+31,68,4),Color("100e0c"))
		panel.draw_rect(Rect2(280,y+31,0.68*mini(100,lv),4),MU.GOLD_HI)
	if accept.visible: _text(24,311,"邀请来自  " + str(state.invite),17,MU.TEXT_GOLD,245)
	var hint := "师父 ≥ %d  ·  徒弟 < %d  ·  等级差 ≥ %d" % [int(cfg.min),int(cfg.below),int(cfg.gap)]
	if not rows.is_empty(): hint = guidance
	if int(state.cooldown)>0: hint = "解除冷却剩余 %d 分钟" % ceili(float(state.cooldown)/60)
	_text(26,348,status if status else hint,15,DIM,430)
	_text(490,86,("我的修行" if pupil else focus_name) if rows else "奖励预览",18,MU.TEXT_GOLD,124)
	_text(620,85,"每人一份 · 自动寄送",15,DIM)
	var bonuses: Array = cfg.get("shop",{}).get("bonuses",[])
	for i in cfg.rewards.size():
		var r: Dictionary = cfg.rewards[i]
		var y: int = 98 + 61*i
		var level := int(r.level)
		var done := task_paid >= level and (not rows.is_empty() or int(state.level) < int(cfg.min))
		var active := not rows.is_empty() and level == next_level
		panel.draw_style_box(PanelSkin.face(false),Rect2(488,y,276,56))
		if active: panel.draw_rect(Rect2(488,y,3,56),MU.GOLD_HI)
		var label := "已寄送" if done else "达标奖励"
		if rows and not done: label = "还差 %d 级" % (level-task_level) if level > task_level else "待结算"
		_text(499,y+22,"Lv.%d" % level,16,MU.TEXT_GOLD)
		_text(565,y+22,label,15,JADE if done else (MU.GOLD_HI if active else DIM))
		if i < bonuses.size(): _text(644,y+22,"师父 +%d 师徒值" % int(bonuses[i]),14,DIM)
		var amount := _gold_amount(int(r.gold))
		_text(500,y+46,"金币 %s   ·   祝福宝石 ×%d" % [amount,int(r.gems)],15)
	if gifts[0].visible:
		_text(490,300,"出师礼 ×%d  ·  每份任选其一" % int(state.gifts),16,JADE)
		return
	_text(490,300,remaining_rewards if rows else "每名徒弟每档仅结算一次",15,JADE)
	_text(490,325,"百级出师  ·  称号与自选宝石",17,MU.TEXT_GOLD)
	_text(490,347,"师  一代名师     /     徒  青出于蓝",15,DIM)

func _paint_shop(cfg: Dictionary) -> void:
	_text(26, 87, "宝石兑换", 19, MU.TEXT_GOLD)
	_text(351, 86, "邮件发放", 15, DIM)
	_text(490, 87, "徒弟里程碑", 19, MU.TEXT_GOLD)
	_text(663, 86, "师父奖励", 15, DIM)
	for i in 3:
		var o: Dictionary = cfg.shop.offers[i]
		var y: int = 103 + i*70
		panel.draw_style_box(PanelSkin.face(false), Rect2(24,y,316,60))
		var icon := load("res://assets/ui/icons/item_%d.png" % int(o.id)) as Texture2D
		if icon: panel.draw_texture_rect(icon, Rect2(33,y+6,48,48),false)
		if selected == i: panel.draw_rect(Rect2(24,y,316,60),MU.GOLD_HI,false,1.5)
		_text(92,y+25,"%s ×1" % o.name,18)
		_text(229,y+25,"%d 师徒值" % int(o.cost),16,MU.GOLD_HI)
		_text(92,y+48,_balance_preview(int(o.cost)),16,Color("ffad91") if buy[i].disabled else JADE)
		panel.draw_style_box(PanelSkin.face(false), Rect2(488,y,276,60))
		_text(506,y+36,"首次达 Lv.%d" % int(cfg.rewards[i].level),17)
		_text(630,y+36,"+%d 师徒值" % int(cfg.shop.bonuses[i]),17,JADE)
	_text(26,338,status if status else "点兑换后再次确认 · 邮箱领取 · 出师后余额保留",16,MU.TEXT_GOLD,425)
	_text(490,338,"每级 +%d 师徒值  ·  活跃度等额计入" % int(cfg.points),14,DIM)
