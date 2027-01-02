extends Control

const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const GOLD := Color("f6cb77")
const PAPER := Color("f8edd8")
const DIM := Color("b7aa94")
const METRICS := {"codex":"图鉴收录", "pass":"领取通行证 30 阶奖励", "sevenday":"七日大奖", "rebirth":"转生次数", "level":"角色等级", "kills":"击杀怪物", "boss":"击杀首领", "enhance":"强化等级", "excellent":"穿戴卓越词条", "tower":"万魔塔层数", "wins":"竞技场获胜", "rank":"获胜后排名", "market":"交易行购买", "guild":"战盟贡献", "dungeon":"组队通关", "signin":"累计签到", "gold":"赚取金币", "wings":"穿戴翅膀阶数"}
var panel: Control
var scroll: ScrollContainer
var list: VBoxContainer
var tabs: Array[Button] = []
const SHOP := "点数商店"
var shop_button: Button
const NEAR := "即将达成"
var near_button: Button
var claim_button: Button
var preview: Control
var selected := ""
var total := 0
var completed := 0

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	z_index = 22
	var shade := ColorRect.new()
	shade.color = MuTheme.PANEL_SHADE
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(shade)
	shade.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed: queue_free())
	panel = Control.new()
	add_child(panel)
	panel.size = Vector2(742, 368)
	panel.draw.connect(_paint)
	var close := _button(panel, "✕", Vector2(683,6), 44)
	MuTheme.apply_close_button(close)
	close.pressed.connect(queue_free)
	shop_button = _button(panel, SHOP, Vector2(358,6), 101)
	shop_button.pressed.connect(_select.bind(SHOP))
	var closet := _button(panel, "时装衣柜", Vector2(467,6), 101)
	closet.name = "WardrobeButton"
	closet.pressed.connect(_open_wardrobe)
	var codex := _button(panel, "收集图鉴", Vector2(574,6), 101)
	codex.name = "CodexButton"
	codex.pressed.connect(_open_codex)
	near_button = _button(panel, NEAR, Vector2(147,62), 118)
	near_button.pressed.connect(_select.bind(NEAR))
	claim_button = _button(panel, "一键领取", Vector2(608,62), 118)
	claim_button.pressed.connect(GameApp.claim_all_achievements)
	scroll = ScrollContainer.new()
	panel.add_child(scroll)
	scroll.position = Vector2(147, 67)
	scroll.size = Vector2(579, 286)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list = VBoxContainer.new()
	scroll.add_child(list)
	list.size_flags_horizontal = SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	resized.connect(_fit)
	_fit()
	GameApp.achievements_changed.connect(_update)
	_update(GameApp.achievements)
	GameApp.achievement_action()

func _open_wardrobe() -> void:
	var closet := preload("res://scripts/ui/wardrobe.gd").new()
	closet.name = "Wardrobe"
	add_child(closet)
	panel.hide()
	closet.tree_exited.connect(panel.show)

func _open_codex() -> void:
	var book := preload("res://scripts/ui/codex_ui.gd").new()
	book.name = "CodexUI"
	add_child(book)
	panel.hide()
	book.tree_exited.connect(panel.show)

func _fit() -> void:
	var fit := minf(1.0, minf((size.x - 16) / panel.size.x, (size.y - 12) / panel.size.y))
	panel.scale = Vector2.ONE * fit
	panel.position = ((size - panel.size * fit) * 0.5).floor()

func _button(parent: Control, caption: String, pos: Vector2, width: int) -> Button:
	var b := Button.new()
	parent.add_child(b)
	PanelSkin.chip(b)
	b.text = caption
	b.position = pos
	b.size = Vector2(width,44)
	b.add_theme_font_override("font", MuTheme.body_font())
	b.add_theme_font_size_override("font_size", 16)
	return b

func _update(state: Dictionary) -> void:
	if is_instance_valid(preview): preview.queue_free()
	var rows: Array = state.get("rows", [])
	var groups: Array[String] = []
	shop_button.visible = state.get("shop", {}).get("offers") is Array
	total = 0
	completed = 0
	for row in rows:
		if row.metric == "shop": continue
		total += 1
		if row.done: completed += 1
		if not groups.has(row.group): groups.append(row.group)
	groups.append("称号")
	if selected != NEAR and not groups.has(selected) and not (selected == SHOP and shop_button.visible): selected = groups[0] if total else ""
	for tab in tabs: tab.queue_free()
	tabs.clear()
	for group in groups:
		var tab := _button(panel, "称号墙" if group == "称号" else group, Vector2(17,67 + tabs.size()*48), 115)
		tab.pressed.connect(_select.bind(group))
		tabs.append(tab)
	_select(selected, false)
	panel.queue_redraw()

func _select(group: String, reset := true) -> void:
	selected = group
	var wall := selected == "称号" and GameApp.achievements.has("wall")
	PanelSkin.chip(shop_button, selected == SHOP)
	var normal := selected not in [SHOP, "称号"]
	near_button.visible = normal
	claim_button.visible = normal
	PanelSkin.chip(near_button, selected == NEAR)
	PanelSkin.chip(claim_button, int(GameApp.achievements.get("pending",0)) > 0)
	scroll.position.y = 114 if normal else (142 if wall or selected == SHOP else 67)
	scroll.size.y = 353 - scroll.position.y
	panel.queue_redraw()
	for tab in tabs: PanelSkin.chip(tab, tab.text == ("称号墙" if selected == "称号" else selected))
	for c in list.get_children():
		list.remove_child(c)
		c.queue_free()
	if reset: scroll.scroll_vertical = 0
	if selected == SHOP:
		_shop_cards(GameApp.achievements.shop)
		return
	var rows: Array = GameApp.achievements.get("rows", [])
	if selected == NEAR:
		rows = rows.filter(func(r): return not r.done and r.metric != "shop")
		rows.sort_custom(_closer)
	for row in rows:
		if selected != NEAR and row.group != selected and not (selected == "称号" and row.title != ""): continue
		var card := Control.new()
		card.set_meta("achievement_id", int(row.id))
		card.custom_minimum_size.y = 74 if normal else 66
		card.mouse_filter = MOUSE_FILTER_PASS
		list.add_child(card)
		card.draw.connect(_paint_row.bind(card, row))
		if row.done and row.title != "":
			var worn := int(GameApp.achievements.equipped) == int(row.id)
			var equip := _button(card, _wear_action(row) if selected == "称号" else ("卸下" if worn else "佩戴"), Vector2(486,14 if normal else 11), 70)
			PanelSkin.chip(equip, not worn)
			equip.pressed.connect(GameApp.achievement_action.bind(0 if worn else int(row.id)))

		if row.title != "":
			var show_title := _button(card, "预览", Vector2(409 if row.done else 486,14 if normal else 11), 70)
			show_title.pressed.connect(_preview_title.bind(row))

func _ratio(r: Dictionary) -> float:
	if r.done: return 1.0
	if r.metric == "rank": return minf(1.0, float(r.goal)/r.count) if r.count else 0.0
	return clampf(float(r.count)/maxi(1,int(r.goal)), 0.0, 1.0)

func _closer(a: Dictionary, b: Dictionary) -> bool:
	var delta := _ratio(a) - _ratio(b)
	return a.id < b.id if delta == 0 else delta > 0

func _preview_title(row: Dictionary) -> void:
	if is_instance_valid(preview): return
	preview = ColorRect.new()
	preview.color = Color(0.02,0.015,0.01,0.86)
	preview.size = panel.size
	panel.add_child(preview)
	var plaque := Control.new()
	preview.add_child(plaque)
	plaque.position = Vector2(141,15)
	plaque.size = Vector2(460,338)
	plaque.draw.connect(_paint_preview.bind(plaque,row))
	var to_shop: bool = not row.done and row.metric == "shop" and shop_button.visible
	var actionable: bool = row.done or to_shop
	_button(plaque,"返回",Vector2(88 if actionable else 168,278),124).pressed.connect(preview.queue_free)
	if actionable:
		var caption := "前往商店" if to_shop else _wear_action(row)
		var action := _button(plaque, caption, Vector2(228,278),144)
		PanelSkin.chip(action, true)
		action.pressed.connect(preview.queue_free)
		if to_shop:
			action.pressed.connect(_select.bind(SHOP))
		else:
			action.pressed.connect(GameApp.achievement_action.bind(0 if row.id == GameApp.achievements.equipped else int(row.id)))

func _wear_action(r: Dictionary) -> String:
	if not r.done: return "解锁并佩戴"
	if r.id == GameApp.achievements.equipped: return "卸下"
	return "替换" if GameApp.achievements.equipped else "佩戴"

func _unlock_hint(r: Dictionary, compact := false) -> String:
	if r.metric == "shop":
		var shop: Dictionary = GameApp.achievements.get("shop", {})
		for offer in shop.get("offers", []):
			if int(offer.id) != int(r.id): continue
			var gate := int(offer.tier)
			if gate > shop.tier and gate <= shop.tiers.size():
				return "%d 阶开放 · 累计还差 %d 点" % [gate, shop.tiers[gate-1] - shop.lifetime]
			if shop.balance < offer.cost: return "兑换还差 %d 点" % (offer.cost - shop.balance)
			return "可前往点数商店兑换"
		return "前往点数商店兑换"
	if r.metric == "rank":
		return "获胜后进入前 %d 名" % r.goal + (" · 当前 %d" % r.count if r.count else "")
	if r.metric == "sevenday": return "领取七日目标大奖"
	if r.metric == "pass": return METRICS.pass
	var gap := maxi(0, int(r.goal) - int(r.count))
	if not gap: return "目标已达成 · 等待解锁"
	var progress := "%s  %d / %d" % [METRICS.get(r.metric,r.metric),r.count,r.goal]
	return progress if compact else progress + " · 还差 %d" % gap

func _next_tier(wall: Dictionary) -> Dictionary:
	for tier in wall.get("tiers", []):
		if tier.count > wall.owned: return tier
	return {}

func _title_stats(r: Dictionary) -> Dictionary:
	var state: Dictionary = GameApp.achievements
	var wall: Dictionary = state.get("wall", {})
	var base := int(wall.get("defense", 0))
	var worn := 0
	var title := "未佩戴"
	for row in state.rows:
		if int(row.id) == int(state.equipped):
			worn = int(row.defense)
			title = row.title
			break
	var projected := base
	var tier := _next_tier(wall)
	if not r.done and tier and wall.owned + 1 == tier.count: projected = int(tier.defense)
	var target := 0 if r.id == state.equipped else int(r.defense)
	return {"base":base, "projected":projected, "current":base+worn, "after":projected+target,
		"title":title, "worn":worn, "target":target, "delta":projected+target-base-worn}

func _delta_text(delta: int) -> String:
	return "不变" if delta == 0 else "%+d" % delta

func _paint_preview(c: Control, r: Dictionary) -> void:
	PanelSkin.draw_window(c, Rect2(Vector2.ZERO,c.size))
	MuTheme.draw_gold_corners(c, Rect2(Vector2(5,5), c.size - Vector2(10,10)))
	c.draw_rect(Rect2(24,47,412,80), Color("101722"))
	for x in [44,362]: c.draw_line(Vector2(x,74),Vector2(x+54,74),GOLD)
	var stats := _title_stats(r)
	var delta := int(stats.delta)
	var source := "%s / %s  ·  %s" % [r.group,r.name,"已收藏" if r.done else "未收藏"]
	var hint := "只可佩戴一枚 · 卸下保留收藏加成" if r.done else _unlock_hint(r)
	var bonus := "常驻 +%d → +%d     ·     佩戴 +%d → +%d" % [stats.base,stats.projected,stats.worn,stats.target]
	var compare := "称号物防合计   +%d  →  +%d   (%s)" % [stats.current,stats.after,_delta_text(delta)]
	var heading := "%s预览   ·   当前：%s" % [_wear_action(r),stats.title]
	var lines := [heading, "【%s】" % r.title, GameApp.my_name, source, hint, bonus, compare]
	for i in lines.size():
		c.draw_string(MuTheme.body_font(),Vector2(24,[34,81,111,152,180,217,252][i]),lines[i],HORIZONTAL_ALIGNMENT_CENTER,412,[16,24,18,16,16,16,19][i],[DIM,GOLD,PAPER,DIM,PAPER,PAPER,Color("f09681") if delta < 0 else Color("76dfca")][i])

func _text(c: Control, x: int, y: int, s: String, ink: Color, px := 15) -> void:
	c.draw_string(MuTheme.body_font(), Vector2(x,y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, ink)

func _paint() -> void:
	PanelSkin.draw_window(panel, Rect2(Vector2.ZERO,panel.size))
	MuTheme.draw_gold_corners(panel, Rect2(Vector2(5,5), panel.size - Vector2(10,10)))
	_text(panel, 22, 37, "成就殿堂", GOLD, 22)
	_text(panel, 150, 35, "已解锁   %d / %d" % [completed,total], PAPER, 16)
	panel.draw_rect(Rect2(274,26,66,6), Color("443729"))
	panel.draw_rect(Rect2(274,26,66.0 * completed / maxi(1,total),6), GOLD)
	var pending := int(GameApp.achievements.get("pending", 0))
	if near_button.visible:
		var hint := "全类按进度排序" if selected == NEAR else "全类达标自动发奖"
		_text(panel, 282, 90, hint + ("   ·   待领宝石 ×%d" % pending if pending else "   ·   可手动补领"), GOLD if pending else DIM, 15)
		if selected == NEAR and total and completed == total: _text(panel, 360, 228, "全部成就已解锁", GOLD, 18)
	if selected == SHOP: _paint_shop(GameApp.achievements.shop)
	if not total: _text(panel, 326, 207, "等待服务器同步", DIM, 18)
	if selected == "称号" and GameApp.achievements.has("wall"):
		_paint_tiers(GameApp.achievements.wall)

func _shop_cards(shop: Dictionary) -> void:
	var owned := {}
	for row in GameApp.achievements.rows:
		if row.metric == "shop" and row.done: owned[int(row.id)] = true
	for offer in shop.offers:
		var card := Control.new()
		card.custom_minimum_size.y = 65
		card.mouse_filter = MOUSE_FILTER_PASS
		list.add_child(card)
		var collected := owned.has(int(offer.id))
		var gated: bool = offer.tier > shop.tier
		var caption := "兑换"
		if collected: caption = "已收藏"
		elif gated: caption = "%d 阶开放" % offer.tier
		elif offer.cost > shop.balance: caption = "点数不足"
		var buy := _button(card, caption, Vector2(460,10), 104)
		buy.disabled = collected or gated or offer.cost > shop.balance
		PanelSkin.chip(buy, not buy.disabled)
		buy.pressed.connect(GameApp.buy_achievement.bind(int(offer.id)))
		card.draw.connect(_paint_offer.bind(card, offer, gated))

func _paint_shop(shop: Dictionary) -> void:
	panel.draw_rect(Rect2(147,67,579,68), Color("151310"))
	panel.draw_rect(Rect2(147,67,579,68), Color("785b32"), false)
	_text(panel, 162, 93, "可用  %d 点" % shop.balance, GOLD, 19)
	_text(panel, 308, 92, "累计 %d 点   ·   %d 阶" % [shop.lifetime, shop.tier], PAPER, 16)
	_text(panel, 511, 92, "每项成就 +10  ·  消费不降阶", DIM, 14)
	var width: float = 555.0 / shop.tiers.size()
	for i in shop.tiers.size():
		var x: float = 160 + i * width
		var active: bool = i < shop.tier
		panel.draw_rect(Rect2(x,102,width-4,25), Color("533819") if active else Color("2d2823"))
		_text(panel, int(x)+14,120,"%d 阶    ·    %d 点" % [i+1, shop.tiers[i]], GOLD if active else DIM,14)

func _paint_offer(c: Control, o: Dictionary, gated: bool) -> void:
	var gem: bool = o.gems > 0
	var ink := DIM if gated else GOLD
	var accent := Color("72dad7") if gem else ink
	c.draw_rect(Rect2(Vector2.ZERO,c.size), Color("211e1c") if gated else Color("302419"))
	c.draw_rect(Rect2(Vector2.ZERO,c.size), Color("534433") if gated else Color("886436"), false)
	c.draw_circle(Vector2(35,32),24,Color("151411"))
	c.draw_arc(Vector2(35,32),24,0,TAU,48,accent,1.0,true)
	var icon := [Vector2(20,28),Vector2(27,20),Vector2(43,20),Vector2(50,28),Vector2(35,46),Vector2(20,28),Vector2(50,28)] if gem else [Vector2(21,24),Vector2(29,31),Vector2(35,20),Vector2(41,31),Vector2(49,24),Vector2(45,40),Vector2(25,40),Vector2(21,24)]
	c.draw_polyline(PackedVector2Array(icon),accent,2,true)
	c.draw_polyline(PackedVector2Array([Vector2(29,28),Vector2(35,46),Vector2(41,28)] if gem else [Vector2(25,44),Vector2(45,44)]),accent,1.5,true)
	_text(c, 75,27,"祝福宝石 ×%d" % o.gems if gem else "【%s】" % o.title,accent,18)
	_text(c, 75,50,"强化材料  ·  可重复兑换" if gem else "永久称号  ·  佩戴防御 +%d" % o.defense,DIM,14)
	_text(c, 346,39,"%d 点" % o.cost,ink,18)

func _paint_tiers(wall: Dictionary) -> void:
	panel.draw_rect(Rect2(147,67,579,68), Color("171411"))
	panel.draw_rect(Rect2(147,67,579,68), Color("785b32"), false)
	_text(panel, 160, 91, "称号收藏   %d / %d" % [wall.owned,wall.total], GOLD, 17)
	_text(panel, 330, 91, "常驻防御 +%d" % wall.defense, PAPER, 16)
	var next := _next_tier(wall)
	var hint := "常驻已满档" if wall.get("tiers") else ""
	if next: hint = "再收集 %d 枚 · 常驻再加 %d" % [next.count-wall.owned,next.defense-wall.defense]
	_text(panel, 491, 91, hint, Color("76dfca"), 15)
	if not wall.get("tiers"):
		_text(panel, 160, 121, "收藏加成暂未开放", DIM)
		return
	var width: float = 560.0 / wall.tiers.size()
	for i in wall.tiers.size():
		var tier: Dictionary = wall.tiers[i]
		var active: bool = wall.owned >= tier.count
		var x: float = 157 + i * width
		panel.draw_rect(Rect2(x,101,width-3,26), Color("503818") if active else Color("29241f"))
		_text(panel, int(x)+10, 120, "%d 枚  ·  防御 +%d" % [tier.count,tier.defense], GOLD if active else DIM, 14)

func _paint_row(c: Control, r: Dictionary) -> void:
	var done: bool = r.done
	var ink := GOLD if done else DIM
	var edge := Color("96703b") if done else Color("453b30")
	var box := Rect2(Vector2.ZERO, c.size)
	c.draw_rect(box, Color("332818") if done else Color("231f1c"))
	c.draw_rect(box, edge, false, 1)
	var center := Vector2(31,33)
	for radius in [22,17]:
		var pts := PackedVector2Array()
		for i in 9: pts.append(center + Vector2.UP.rotated(i*PI/4)*radius)
		c.draw_polyline(pts, edge, 1.5, true)
	_text(c, 21, 40, "★" if done else "◇", ink, 20)
	if selected == "称号":
		var worn: bool = r.id == GameApp.achievements.equipped
		var mint := Color("76dfca")
		if worn: c.draw_rect(box, mint, false, 2)
		_text(c, 63, 27, r.title, mint if worn else (GOLD if done else PAPER), 18)
		_text(c, 63, 50, "佩戴物防 +%d" % r.defense if r.defense else "装饰称号", DIM, 14)
		_text(c, 196, 26, "%s / %s" % [r.group,r.name], PAPER)
		if done:
			_text(c, 196, 50, "正在佩戴" if worn else "已收藏", mint if worn else GOLD, 14)
		else:
			_text(c, 196, 50, _unlock_hint(r, true), GOLD, 14)
			_text(c, 416, 26, "未收藏", DIM, 14)
			if r.metric != "shop":
				c.draw_rect(Rect2(196,57,196,3), Color("504537"))
				c.draw_rect(Rect2(196,57,196*_ratio(r),3), mint)
		var delta := int(_title_stats(r).delta)
		var action := _wear_action(r) + "物防" if done else "戴上"
		_text(c, 268 if done else 402, 50, "%s %s" % [action,_delta_text(delta)], mint if delta >= 0 else Color("f09681"), 14)
		return
	_text(c, 63, 25, r.name, GOLD if done else PAPER, 17)
	if selected == NEAR: _text(c, 167, 25, "%d%%" % floori(100*_ratio(r)), Color("76dfca"), 16)
	var goal := int(r.goal)
	var count := int(r.count)
	var progress := "%d / %d" % [mini(count, goal),goal]
	if r.metric == "rank": progress = (str(count) if count else "—") + " · 前%d" % goal
	_text(c, 63, 45, str(METRICS.get(r.metric, r.metric)) + "   " + progress, DIM, 13)
	c.draw_rect(Rect2(63,56,175,5), Color("504537"))
	c.draw_rect(Rect2(63,56,175*_ratio(r),5), GOLD if done else Color("76dfca"))
	var reward := "转生专属称号" if r.metric == "rebirth" else "金币 +%d" % int(r.gold)
	if r.metric == "codex": reward = "图鉴里程碑"
	if r.metric == "pass": reward = "赛季专属称号"
	if r.metric == "sevenday": reward = "七日专属称号"
	if r.gems: reward += "   祝福宝石 ×%d" % int(r.gems)
	_text(c, 255, 29 if r.title else 42, reward, PAPER, 14)
	if r.title:
		_text(c, 249, 53, "【%s】" % r.title + (" 防御 +%d" % int(r.defense) if r.defense else ""), GOLD, 14)
	if not done or not r.title: _text(c, 419 if r.title else 491, 42, "已解锁" if done else "未解锁", ink)
