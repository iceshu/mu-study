extends Control
## Character sheet. Only display synchronized stats; a dash is not a zero.
const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const KEYS := ["str", "agi", "vit", "ene"]
const GOLD := Color("f5ca78")
const IVORY := Color("fff2d6")
const SUB := Color("c9bda9")
const LINE := Color("534125")
const SHEET := Vector2(508, 354)
var hud: Control
var plus: Array[Button] = []
var growth := false
var growth_entry: Button
var ritual := false
var quote := {}
var merc_page := false
var confirming := false
var merc_entry: Button
var merc_buttons: Array[Button] = []
var trial := false
var advance: Button
var entry: Button
var back: Button
var action: Button
var sets_entry: Button
var set_back: Button
var set_buttons: Array[Button] = []
var set_page := false
var selected_set_id := 1

func _ready() -> void:
	name = "CharacterPanel"
	hud = get_parent()
	z_index = 22
	size = SHEET
	hide()
	var close := _button("Close", "×", Vector2(454, 8))
	MuTheme.apply_close_button(close)
	close.pressed.connect(_close)
	for i in KEYS.size():
		var b := _button(KEYS[i], "+1", Vector2(197, 104 + 46 * i))
		b.add_theme_font_size_override("font_size", 17)
		b.pressed.connect(_allocate.bind(KEYS[i]))
		plus.append(b)
	growth_entry = _button("Growth", "成长", Vector2(260, 8))
	growth_entry.custom_minimum_size.x = 184
	growth_entry.add_theme_font_size_override("font_size", 16)
	PanelSkin.chip(growth_entry, true)
	growth_entry.pressed.connect(func():
		growth = true
		_refresh())
	sets_entry = _button("Sets", "套装", Vector2(390, 292))
	sets_entry.custom_minimum_size.x = 96
	sets_entry.add_theme_font_size_override("font_size", 15)
	sets_entry.pressed.connect(_show_sets)
	entry = _button("Rebirth", "转生", Vector2(20, 292))
	advance = _button("Advance", "转职进阶", Vector2(132, 292))
	advance.pressed.connect(_show_trial)
	merc_entry = _button("Merc", "佣兵", Vector2(174, 292))
	merc_entry.pressed.connect(_show_merc)
	for i in 3:
		var hire := _button("Hire%d" % i, "招募", Vector2(346, 71 + 64 * i))
		hire.custom_minimum_size.x = 136
		hire.add_theme_font_size_override("font_size", 16)
		hire.pressed.connect(_merc_action.bind(i))
		merc_buttons.append(hire)
	back = _button("Back", "返回属性", Vector2(22, 290))
	set_back = _button("SetBack", "返回角色", Vector2(22, 292))
	set_back.pressed.connect(func():
		set_page = false
		_refresh())
	action = _button("Proceed", "开始转生", Vector2(277, 290))
	for b in [entry, advance, back, set_back, action]:
		b.custom_minimum_size.x = 210
		b.add_theme_font_size_override("font_size", 17)
	PanelSkin.chip(action, true)
	entry.pressed.connect(_show_ritual.bind(true))
	back.pressed.connect(_back)
	action.pressed.connect(_proceed)
	GameApp.inventory.changed.connect(_refresh)
	GameApp.catalog_changed.connect(_refresh)
	GameApp.rebirth_result.connect(_result)
	hud.resized.connect(_layout)
	GameApp.stat_points_changed.connect(_refresh)
	GameApp.attr_sync.connect(_refresh)
	GameApp.achievements_changed.connect(_refresh)
	GameApp.exp_gain.connect(_refresh)
	GameApp.damage_event.connect(_refresh)

func _button(id: String, caption: String, pos: Vector2) -> Button:
	var b := Button.new()
	b.name = id
	b.text = caption
	b.position = pos
	PanelSkin.chip(b, caption == "+1")
	b.add_theme_font_size_override("font_size", 22)
	add_child(b)
	return b

func open() -> void:
	if hud._panel != "" or hud._has_blocking_overlay(): return
	move_to_front()
	growth = false
	merc_page = false
	ritual = false
	trial = false
	quote.clear()
	show()
	_layout()
	_refresh()
	hud._sync_panel_chrome_visibility()

func _close() -> void:
	hide()
	hud._sync_panel_chrome_visibility()

func _layout() -> void:
	if not visible: return
	var area: Rect2 = hud._safe_rect().grow(-10)
	var right: float = hud._skill_cluster_rect(hud._vp()).position.x - 10
	var fit := minf(1.0, minf(area.size.x / SHEET.x, area.size.y / SHEET.y))
	scale = Vector2.ONE * fit
	position = (area.get_center() - SHEET * fit * 0.5).floor()
	position.x = maxf(area.position.x, minf(position.x, right - SHEET.x * fit))

func _input(event: InputEvent) -> void:
	if not visible: return
	if PanelSkin.outside_press(self, event) or (event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE):
		_close()
		get_viewport().set_input_as_handled()

func _process(_delta: float) -> void:
	if visible and hud._panel != "": _close()

func _allocate(key: String) -> void:
	if visible and GameApp.free_points > 0: GameApp.request_add_stat(key)

func _refresh(_payload = null) -> void:
	if not visible: return
	var a: Dictionary = GameApp.latest_attrs.get("advance", {})
	if a.is_empty(): trial = false
	var state: Dictionary = GameApp.latest_attrs.get("merc", {})
	if state.is_empty(): merc_page = false
	for b in merc_buttons: b.hide()
	growth_entry.visible = not growth and not ritual and not trial and not merc_page
	growth_entry.text = "战力 %s  ·  成长 ›" % _combat_value("power")
	merc_entry.visible = not state.is_empty() and growth_entry.visible
	sets_entry.visible = not growth and not ritual and not trial and not merc_page and not set_page
	set_back.visible = set_page
	if set_page:
		_refresh_sets()
		return
	if growth:
		for b in plus: b.hide()
		entry.hide()
		advance.hide()
		back.show()
		back.text = "返回属性"
		action.show()
		action.disabled = GameApp.latest_attrs.get("rebirthOffer", {}).is_empty()
		action.text = "转生预览"
		queue_redraw()
		return
	if merc_page:
		_refresh_merc(state)
		return
	for b in plus:
		b.visible = not ritual and not trial
		b.disabled = GameApp.free_points <= 0
	entry.visible = not ritual and not trial
	entry.text = "转生%s" % _combat_value("rebirth")
	advance.visible = entry.visible and not a.is_empty()
	advance.position.x = 91 if merc_entry.visible else 132
	for b in [entry, advance, merc_entry]:
		b.add_theme_font_size_override("font_size", 15 if merc_entry.visible else 17)
		b.custom_minimum_size.x = 102 if advance.visible else 210
		if merc_entry.visible:
			b.custom_minimum_size.x = 77 if b == advance else 65
		b.size.x = b.custom_minimum_size.x
	var offer: Dictionary = GameApp.latest_attrs.get("rebirthOffer", {})
	entry.disabled = offer.is_empty()
	back.visible = ritual or trial
	action.visible = ritual or trial
	if trial:
		back.text = "返回属性"
		var n := int(a.tier)
		action.disabled = true
		action.text = "已达巅峰"
		if n < a.stages.size():
			var s: Dictionary = a.stages[n]
			action.disabled = GameApp.level < int(s.level) or int(a.kills) < int(s.goal)
			action.text = "试炼进行中" if action.disabled else "进阶 · " + str(s.title)
			if GameApp.level < int(s.level): action.text = "Lv.%d 开启" % s.level
	elif ritual and not offer.is_empty():
		var next := int(GameApp.latest_attrs.rebirth) + 1
		var current := {"next": next, "gold": int(offer.gold), "gems": int(offer.gems)}
		var capped := next > int(offer.max)
		var missing := shortfalls(offer).size() if not capped else 0
		action.disabled = capped or missing > 0
		if quote != current or action.disabled: quote.clear()
		back.text = "返回属性" if quote.is_empty() else "取消"
		if capped: action.text = "已达上限"
		elif missing: action.text = "尚缺 %d 项条件" % missing
		elif quote.is_empty(): action.text = "核对转生费用 ›"
		else: action.text = "确认扣费并转生"
	elif ritual:
		quote.clear()
		back.text = "返回属性"
		action.text = "暂不可用"
		action.disabled = true
	queue_redraw()

func _show_sets() -> void:
	set_page = true
	selected_set_id = 1
	_refresh()

func _refresh_sets() -> void:
	for b in set_buttons:
		b.queue_free()
	set_buttons.clear()
	set_back.show()
	back.hide()
	action.hide()
	for b in plus: b.hide()
	for b in [entry, advance, merc_entry, growth_entry, sets_entry]: b.hide()
	var ids := ServerRules.SETS.keys()
	ids.sort()
	for i in ids.size():
		var id := int(ids[i])
		var b := _button("SetRow%d" % id, "", Vector2(20, 78 + i * 34))
		b.custom_minimum_size = Vector2(220, 28)
		b.size = Vector2(220, 28)
		b.add_theme_font_size_override("font_size", 14)
		b.pressed.connect(func():
			selected_set_id = id
			queue_redraw())
		set_buttons.append(b)
		var counts := ItemAttrView.set_counts()
		var have := int(counts.get(id, 0))
		b.text = "%s   %d / %d" % [str(ServerRules.SETS[id].name).trim_suffix("套装"), have, _set_piece_count(id)]
		PanelSkin.chip(b, id == selected_set_id)
	queue_redraw()

func _set_piece_count(id: int) -> int:
	var n := 0
	for item in ServerRules.ITEMS.values():
		if int(item.get("setId", 0)) == id and str(item.get("slot", "")) != "wings": n += 1
	return n

func _set_missing(id: int) -> PackedStringArray:
	var worn := {}
	for item in GameApp.inventory.equip.values(): worn[int(item.get("tplId", 0))] = true
	var missing := PackedStringArray()
	for item in ServerRules.ITEMS.values():
		if int(item.get("setId", 0)) == id and str(item.get("slot", "")) != "wings" and not worn.has(int(item.get("tplId", 0))):
			missing.append(str(item.get("name", "部件")))
	return missing

func _show_ritual(on: bool) -> void:
	ritual = on
	quote.clear()
	_refresh()

func _show_trial() -> void:
	trial = true
	_refresh()

func _back() -> void:
	growth = false
	merc_page = false
	trial = false
	_show_ritual(not quote.is_empty())

func _result(p: Dictionary) -> void:
	if visible and ritual: _show_ritual(not bool(p.get("ok", false)))

func _gems(tpl: int) -> int:
	var total := 0
	for item in GameApp.inventory.bag.values():
		if int(item.tplId) == tpl: total += int(item.count)
	return total

func _proceed() -> void:
	if action.disabled: return
	if growth:
		growth = false
		_show_ritual(true)
		return
	if merc_page:
		if confirming:
			GameApp.request_merc("dismiss", int(GameApp.latest_attrs.merc.contract.tier), 0)
		confirming = not confirming
		_refresh()
		return
	if trial:
		GameApp.request_class_advance(int(GameApp.latest_attrs.advance.tier) + 1)
		return
	if not ritual: return
	if quote.is_empty():
		var offer: Dictionary = GameApp.latest_attrs.rebirthOffer
		quote = {"next": int(GameApp.latest_attrs.rebirth) + 1, "gold": int(offer.gold), "gems": int(offer.gems)}
	else:
		GameApp.request_rebirth(quote.duplicate())
		quote.clear()
	_refresh()

# Shared map gates and real hunting coordinates from server/configs/{server,spawns,monsters}.yaml.
# Empty unlocks are hunting upgrades within an already accessible region.
const ROUTE := [
	[1, "勇者大陆", "勇者大陆 · 蜘蛛  (50,68)"],
	[10, "仙踪林", "仙踪林 · 哥布林  (24,26)"],
	[20, "冰风谷", "冰风谷 · 雪虫  (32,35)"],
	[30, "地下城", "地下城 · 幽灵  (30,10)"],
	[45, "", "地下城 · 地下城守卫  (50,70)"],
	[70, "罗兰峡谷", "罗兰峡谷 · 巨斧战士  (22,24)"],
	[97, "狼魂要塞", "狼魂要塞 · 刺锤侦察兵  (16,24)"],
	[100, "冰霜之城 / 亚特兰蒂斯", "冰霜之城 · 冰之魔犬  (22,24)"],
	[110, "幻术园 / 幽暗森林", "幽暗森林 · 丛林树精灵  (18,24)"],
	[120, "死亡沙漠", "死亡沙漠 · 污染蝴蝶  (25,32)"],
	[135, "坎特鲁", "坎特鲁 · 分裂之狼  (16,24)"],
	[140, "天空之城", "天空之城 · 图腾魔像  (36,60)"],
	[150, "安宁池", "天空之城 · 图腾魔像  (36,60)"],
	[170, "卡伦特", "卡伦特 · 剧毒勾尾蝎  (16,24)"],
	[175, "卡利马", "卡利马 · 守护者  (16,24)"],
	[195, "", "卡利马 · 死亡天使  (64,24)"],
	[215, "", "卡利马 · 尖啸者  (64,40)"],
]

func roadmap(level: int, attrs: Dictionary) -> Dictionary:
	var spot: String = ROUTE[0][2]
	var gates := {}
	for row in ROUTE:
		if row[0] <= level: spot = row[2]
		elif row[1] != "": gates[row[0]] = row[1]
	var a: Dictionary = attrs.get("advance", {})
	if not a.is_empty():
		for i in range(int(a.tier), a.stages.size()):
			var lv := int(a.stages[i].level)
			if lv <= level: continue
			var prefix := str(gates[lv]) + " · " if gates.has(lv) else ""
			gates[lv] = prefix + "%d 阶试炼" % (i + 1)
	var o: Dictionary = attrs.get("rebirthOffer", {})
	if not o.is_empty() and int(attrs.get("rebirth", 0)) < int(o.max):
		gates[int(o.level)] = "转生条件 · 查看费用与收益"
	var levels := gates.keys()
	levels.sort()
	return {"spot": spot, "levels": levels, "gates": gates}

func _draw_growth() -> void:
	var lv := GameApp.level
	var path := roadmap(lv, GameApp.latest_attrs)
	_text(22, 38, 210, "成长路线    Lv.%d" % lv, GOLD, 21)
	var hint := "已达全部等级门槛"
	if not path.levels.is_empty():
		var diff := int(path.levels[0]) - lv
		hint = "距下一目标还差 %d 级" % diff if diff > 0 else "已达转生等级"
	_text(219, 36, 216, hint, IVORY, 16, true)
	draw_style_box(PanelSkin.face(false), Rect2(20, 57, 468, 42))
	_text(32, 84, 88, "推荐练级", GOLD, 16)
	_text(123, 84, 350, path.spot, IVORY, 17, true)
	for i in mini(3, path.levels.size()):
		var gate: int = path.levels[i]
		var y := 123 + 25 * i
		draw_circle(Vector2(30, y - 6), 4, GOLD if i == 0 else LINE)
		_text(45, y, 78, "Lv.%d" % gate, GOLD if i == 0 else SUB, 16)
		_text(124, y, 355, path.gates[gate], IVORY if i == 0 else SUB, 16)
	_draw_power()

func _draw_power() -> void:
	var samples := GameApp.power_history
	var count := samples.size()
	draw_rect(Rect2(22, 187, 464, 1), LINE)
	_text(24, 211, 230, "战力变化  ·  本次登录", GOLD, 16)
	if count < 2:
		_text(24, 249, 452, "当前战力 %s    ·    战力变化后显示趋势" % _combat_value("power"), SUB)
		return
	var delta: int = samples.back() - samples.front()
	var tint := Color("83dfc6") if delta >= 0 else Color("ff937a")
	_text(228, 211, 253, "最近 %d 次记录    %+d" % [count, delta], tint, 15, true)
	var low: int = samples.min()
	var span := maxi(1, samples.max() - low)
	var points := PackedVector2Array()
	for i in count:
		var p := Vector2(34 + 438.0 * i / (count - 1), 253 - 29.0 * (samples[i] - low) / span)
		points.append(p)
		draw_circle(p, 3, tint)
	draw_polyline(points, tint, 2, true)
	_text(24, 276, 180, str(samples.front()), SUB, 14)
	_text(264, 276, 218, "最新  %d" % samples.back(), IVORY, 14, true)

func _draw_ritual() -> void:
	var o: Dictionary = GameApp.latest_attrs.get("rebirthOffer", {})
	if o.is_empty():
		_text(24, 100, 450, "转生条件暂不可用，请稍后再试", SUB, 17)
		return
	var n := int(GameApp.latest_attrs.rebirth)
	var capped := n >= int(o.max)
	var confirm := not quote.is_empty()
	var red := Color("ff937a")
	_text(22, 38, 200, "确认转生" if confirm else "角色转生", GOLD, 22)
	var mint := Color("83dfc6")
	var progress := "转生 %d / %d" % [n, o.max]
	if not capped: progress += "   ·   下次 %d 转" % (n + 1)
	_text(160, 36, 275, progress, IVORY, 17, true)
	for i in int(o.max):
		draw_rect(Rect2(23 + i * 46.5, 54, 42, 4), GOLD if i < n else (mint if i == n else LINE))
	var pts := int(o.points)
	var pct := int(o.percent)
	if capped:
		_text(24, 108, 450, "已达转生上限 · 永久收益", GOLD, 19)
		_text(24, 150, 450, "累计转生属性点  %d    ·    当前可分配  %d" % [n * pts, GameApp.free_points], IVORY, 17)
		_text(24, 185, 450, "生命、魔力、双攻双防  +%d%%" % (n * pct), IVORY, 17)
		return
	if confirm:
		_text(24, 81, 460, "不可撤销   Lv.1 · 经验、天赋、原加点及未用点数清零", red, 16)
		_text(24, 105, 460, "保留   装备、技能、公会、已有称号及扣费后背包物品", IVORY, 15)
		_text(24, 129, 460, "解锁〈%s〉   ·   永久加成升至 +%d%%" % [o.title, (n+1)*pct], GOLD, 16)
		_text(24, 153, 460, "重发 %d 点   ·   返回角色属性，点击 +1 重新分配" % ((n+1)*pts), mint, 16)
	else:
		_text(24, 81, 194, "解锁〈%s〉" % o.title, GOLD, 17)
		_text(212, 81, 270, "累计转生点  %d → %d  (+%d)" % [n*pts, (n+1)*pts, pts], mint, 16, true)
		_text(24, 105, 290, "永久加成 · 生命、魔力、双攻双防", IVORY, 15)
		_text(310, 105, 172, "+%d%% → +%d%%" % [n*pct, (n+1)*pct], mint, 16, true)
		_text(24, 129, 460, "重置至 Lv.1，清空天赋   ·   当前 → 重置后（未加点）", red, 15)
		var base: Dictionary = o.get("base", {})
		for i in KEYS.size():
			var key: String = KEYS[i]
			var after := str(int(base[key])) if base.has(key) else "—"
			_text(24 + i*117, 153, 115, "%s %s→%s" % [["力", "敏", "体", "智"][i], _combat_value(key), after], IVORY, 15)
	draw_style_box(PanelSkin.face(false), Rect2(21, 162, 466, 94))
	var rows := _requirements(o)
	for i in rows.size():
		var row: Array = rows[i]
		var y := 184 + i * 30
		var diff := int(row[1]) - int(row[2])
		var status := "达标" if i == 0 else "扣后剩 %d" % diff
		var tint := mint if diff >= 0 else red
		_text(35, y, 86, row[0], IVORY, 15)
		draw_rect(Rect2(35, y + 4, 65, 2), LINE)
		draw_rect(Rect2(35, y + 4, 65 * clampf(float(row[1])/maxi(1, row[2]), 0, 1), 2), tint)
		var label := "需" if i == 0 else "扣"
		_text(106, y, 218, "%d  /  %s %d" % [row[1], label, row[2]], IVORY, 15, true)
		_text(327, y, 146, status if diff >= 0 else "还差 %d" % -diff, tint, 15, true)
	_text(24, 276, 462, "请在副本外存活，关闭 PK、结束交易并脱战至少 4 秒", SUB, 14)

func _requirements(o: Dictionary) -> Array:
	return [
		["等级", GameApp.level, int(o.level), "级"],
		["金币", GameApp.inventory.gold, int(o.gold), "金币"],
		["祝福宝石", _gems(int(o.gemId)), int(o.gems), "颗祝福宝石"],
	]

func shortfalls(o: Dictionary) -> PackedStringArray:
	var needs := PackedStringArray()
	for row in _requirements(o):
		if row[1] < row[2]: needs.append("%d %s" % [row[2] - row[1], row[3]])
	return needs

func _text(x: int, baseline: int, width: int, value: String, color := SUB, px := 15, right := false) -> void:
	var font := MuTheme.body_font()
	if not font: font = ThemeDB.fallback_font
	draw_string(font, Vector2(x, baseline), value, HORIZONTAL_ALIGNMENT_RIGHT if right else HORIZONTAL_ALIGNMENT_LEFT, width, px, color)

# JSON numbers can arrive as floats. Missing keys mean an older server, not 0%.
func _combat_value(key: String) -> String:
	var attrs := GameApp.latest_attrs
	if not attrs.has(key): return "—"
	return str(int(attrs[key])) + ("%" if key.ends_with("Pct") else "")

func _draw_trial(a: Dictionary) -> void:
	var n := int(a.tier)
	_text(22, 38, 160, "转职进阶", GOLD, 22)
	_text(172, 36, 262, "%s   Lv.%d   ·   %d 阶" % [ServerRules.class_name_of(GameApp.my_class), GameApp.level, n], IVORY, 17, true)
	_text(23, 70, 465, "永久提升生命、魔力、物攻、魔攻与双防  ·  以最高阶为准", SUB, 15)
	for i in range(a.stages.size()):
		var s: Dictionary = a.stages[i]
		var y := 84 + i * 53
		var active := n == i
		var ink := GOLD if active else (IVORY if i < n else SUB)
		draw_style_box(PanelSkin.face(active), Rect2(22, y, 464, 46))
		_text(35, y + 29, 128, "◆ %d   %s" % [i+1, s.title], ink, 17)
		_text(172, y + 29, 70, "Lv.%d" % s.level, SUB, 15)
		_text(238, y + 29, 70, "+%d%%" % s.percent, GOLD, 18)
		var status: String = "已获得" if i < n else "击杀 %d 只" % s.goal
		if active: status = "击杀   %d / %d" % [a.kills, s.goal]
		_text(306, y + 29, 162, status, ink, 16, true)
		if active:
			draw_rect(Rect2(28, y + 42, 452 * float(a.kills) / s.goal, 3), GOLD)
	_text(24, 268, 460, "达级后自动开始试炼，亲自击杀野外怪物。" if n < a.stages.size() else "已完成全部试炼，专属称号已显示在名牌上。", IVORY, 16)

func _show_merc() -> void:
	merc_page = true
	confirming = false
	_refresh()

func _refresh_merc(s: Dictionary) -> void:
	for b in plus: b.hide()
	entry.hide()
	advance.hide()
	back.show()
	back.text = "返回属性"
	var hired := int(s.contract.tier) > 0
	action.visible = hired
	action.disabled = s.get("away", false)
	if not hired or action.disabled: confirming = false
	action.text = "确认解雇 · 清空进度" if confirming else "解雇佣兵"
	if action.disabled: action.text = "远征归队后可解雇"
	for i in 3:
		var b := merc_buttons[i]
		b.visible = not hired or (i == 0 and (s.due or s.contract.fallen))
		if not b.visible: continue
		var row: Dictionary = s.rows[int(s.contract.tier) - 1 if hired else i]
		var fee := int((row.wage if s.due else row.revive) if hired else row.hire)
		b.text = (("续薪" if s.due else "复活") if hired else "招募") + "  %d" % fee
		b.disabled = GameApp.inventory.gold < fee
		PanelSkin.chip(b, not b.disabled)
	queue_redraw()

func _merc_action(i: int) -> void:
	var s: Dictionary = GameApp.latest_attrs.merc
	var n := int(s.contract.tier)
	if not n:
		GameApp.request_merc("hire", i + 1, int(s.rows[i].hire))
	elif s.due:
		GameApp.request_merc("wage", n, int(s.rows[n - 1].wage))
	elif s.contract.fallen:
		GameApp.request_merc("revive", n, int(s.rows[n - 1].revive))

func _merc_balance(fee: int) -> String:
	var left := int(GameApp.inventory.gold) - fee
	return "余 %d" % left if left >= 0 else "缺 %d" % -left

func _draw_merc(s: Dictionary) -> void:
	var m: Dictionary = s.contract
	_text(22, 37, 178, "佣兵契约" if int(m.tier) else "佣兵招募 · 限一名", GOLD, 20)
	_text(200, 36, 236, "金币   %d" % GameApp.inventory.gold, IVORY, 17, true)
	if not int(m.tier):
		var attacks: Array = s.get("hireAttack", [])
		for i in 3:
			var r: Dictionary = s.rows[i]
			var y := 64 + 64 * i
			draw_style_box(PanelSkin.face(false), Rect2(18, y, 472, 58))
			_text(30, y + 24, 140, ["Ⅰ", "Ⅱ", "Ⅲ"][i] + "  " + str(r.name), GOLD, 18)
			var skill: String = "初始协击 +%d" % attacks[i] if i < attacks.size() else "基础攻击 +%d" % r.attack
			_text(174, y + 24, 158, skill, IVORY, 17, true)
			_text(30, y + 47, 194, "日薪 %d  ·  复活 %d" % [r.wage, r.revive], SUB, 14)
			_text(224, y + 47, 108, _merc_balance(int(r.hire)), Color("ff9384") if merc_buttons[i].disabled else Color("91e3bb"), 15, true)
		_text(24, 274, 460, "被动协击  ·  命中怪物时追加伤害，每 2 秒最多一次。", IVORY, 16)
		_text(250, 307, 238, "招募费含今日薪酬", GOLD, 16, true)
		_text(250, 330, 238, "北京零点到期，需手动续薪", SUB, 15, true)
		return
	var row: Dictionary = s.rows[int(m.tier) - 1]
	draw_style_box(PanelSkin.face(true), Rect2(18, 64, 472, 58))
	_text(32, 99, 172, "%s   Lv.%d" % [row.name, m.level], GOLD, 19)
	var status := "跟随中" if int(s.active) else "未出战"
	if s.get("away", false): status = "远征中"
	elif m.fallen: status = "已阵亡"
	elif s.due: status = "待续薪"
	if s.due or m.fallen:
		var fee := int(row.wage if s.due else row.revive)
		_text(204, 88, 132, status, IVORY, 16, true)
		_text(204, 110, 132, _merc_balance(fee), Color("ff9384") if merc_buttons[0].disabled else SUB, 15, true)
	else:
		_text(292, 99, 176, status, IVORY, 17, true)
	_text(26, 157, 210, "对怪协击   +%d" % s.attack, GOLD, 18)
	if s.has("nextAttack") and int(m.level) < 20:
		_text(230, 157, 250, "再协击 %d 次  →  下级 +%d" % [10 - int(m.xp), s.nextAttack], IVORY, 16, true)
	for i in 2:
		var x := 26 + 240 * i
		var v := int(m.loyalty if i else m.xp)
		var cap := 100 if i else 10
		var full := not i and int(m.level) >= 20
		_text(x, 199, 210, ("忠诚" if i else "历练") + ("   已满级" if full else "   %d / %d" % [v, cap]), IVORY, 16)
		draw_rect(Rect2(x, 209, 210, 5), LINE)
		draw_rect(Rect2(x, 209, 210 if full else 210.0 * v / cap, 5), GOLD)
	_text(26, 244, 460, "命中怪物时自动协击，每 2 秒最多一次。等级与忠诚增伤。", SUB, 15)
	_text(26, 268, 460, "北京零点续薪 %d  ·  忠诚 +10  ·  阵亡复活 %d" % [row.wage, row.revive], SUB, 15)

func _draw() -> void:
	PanelSkin.draw_window(self, Rect2(Vector2.ZERO, size))
	if set_page:
		_draw_sets()
		return
	if growth:
		_draw_growth()
		return
	if merc_page:
		_draw_merc(GameApp.latest_attrs.merc)
		return
	if trial:
		_draw_trial(GameApp.latest_attrs.advance)
		return
	if ritual:
		_draw_ritual()
		return
	MuTheme.draw_title(self, Vector2(20, 37), "角色属性", 110, 22)
	_text(120, 36, 138, "%s   Lv.%d" % [ServerRules.class_name_of(GameApp.my_class), GameApp.level], IVORY, 16)
	draw_rect(Rect2(252, 70, 1, 264), LINE)
	_text(22, 90, 88, "基础属性", GOLD, 17)
	var points := GameApp.free_points
	draw_style_box(PanelSkin.face(points > 0), Rect2(112, 68, 129, 30))
	_text(122, 89, 110, "可分配  %d 点" % points, GOLD if points > 0 else SUB, 15, true)
	var title := str(GameApp.achievements.get("title", ""))
	var values := [GameApp.stat_str, GameApp.stat_agi, GameApp.stat_vit, GameApp.stat_ene]
	for i in values.size():
		var y := 132 + i * 46
		draw_rect(Rect2(20, y + 15, 164, 1), LINE)
		_text(25, y, 60, ["力量", "敏捷", "体力", "智力"][i], SUB, 16)
		_text(84, y, 94, str(values[i]), IVORY, 20, true)
	var vitals := [["生命", GameApp.hp, GameApp.max_hp, Color("e36a59")],
		["魔力", GameApp.mp, GameApp.max_mp, Color("65a6ed")],
		["经验", GameApp.exp, ServerRules.exp_to_next(GameApp.level), GOLD]]
	for i in vitals.size():
		var row: Array = vitals[i]
		var y := 86 + 34 * i
		_text(269, y, 45, row[0], row[3])
		_text(312, y, 175, "%d / %d" % [row[1], row[2]], IVORY, 15, true)
		draw_rect(Rect2(269, y + 6, 218, 4), Color("393128"))
		draw_rect(Rect2(269, y + 6, 218 * clampf(float(row[1]) / maxi(1, row[2]), 0, 1), 4), row[3])
	_text(269, 193, 210, "战斗属性", GOLD, 17)
	_text(352, 193, 135, "称号 · " + (title if title else "未佩戴"), GOLD, 14, true)
	var combat := ["atk", "def", "matk", "mdef", "attackRate", "defenseRate", "critRatePct", "excRatePct"]
	for i in combat.size():
		var x := 269 + 116 * (i % 2)
		var y := 222 + 29 * (i / 2)
		_text(x, y, 36, ["攻击", "防御", "魔攻", "魔防", "命中", "闪避", "暴击", "卓越"][i])
		var value := _combat_value(combat[i])
		_text(x + 36, y, 65, value, SUB if value == "—" else IVORY, 18, true)
	var summary := set_summary()
	if summary.is_empty():
		_text(269, 336, 220, "命中/闪避为对怪数值  ·  — 暂无数据", SUB, 13)
	else:
		_text(269, 336, 220, summary, ItemAttrView.SET_ACTIVE, 15)

func _draw_sets() -> void:
	PanelSkin.draw_window(self, Rect2(Vector2.ZERO, size))
	MuTheme.draw_title(self, Vector2(20, 37), "套装进度", 150, 22)
	_text(184, 36, 280, "穿戴部件 · 缺口来源 · 奖励预览", SUB, 14)
	var rule: Dictionary = ServerRules.SETS.get(selected_set_id, {})
	var counts := ItemAttrView.set_counts()
	var have := int(counts.get(selected_set_id, 0))
	_text(260, 78, 220, "%s   %d / %d" % [str(rule.get("name", "套装")), have, _set_piece_count(selected_set_id)], GOLD, 18, true)
	_text(260, 107, 220, "缺少部件", SUB, 15)
	var missing := _set_missing(selected_set_id)
	_text(260, 130, 220, "、".join(missing) if not missing.is_empty() else "已集齐全部部件", IVORY, 14, true)
	_text(260, 173, 220, "获取来源", SUB, 15)
	_text(260, 196, 220, "勇者大陆装备商店 / 野外怪物掉落", IVORY, 13)
	_text(260, 231, 220, "套装加成预览", SUB, 15)
	var y := 255
	for tier in rule.get("bonuses", []):
		var parts := PackedStringArray()
		for key in ItemAttrView.SET_STATS:
			var value := int(tier.get(key, 0))
			if value > 0: parts.append("%s+%d%s" % [ItemAttrView.SET_STATS[key], value, "%" if key.ends_with("Pct") else ""])
		_text(260, y, 220, "%s %d件  %s" % ["◆" if have >= int(tier.count) else "◇", int(tier.count), "  ".join(parts)], ItemAttrView.SET_ACTIVE if have >= int(tier.count) else SUB, 13)
		y += 22
	_text(20, 57, 220, "完成度追踪", GOLD, 16)

func set_summary() -> String:
	var counts := ItemAttrView.set_counts()
	var parts := PackedStringArray()
	for id in counts:
		var rule: Dictionary = ServerRules.SETS[id]
		var active := false
		for tier in rule.bonuses:
			if counts[id] >= int(tier.count): active = true
		parts.append("%s %s %d件" % ["◆" if active else "◇", str(rule.name).trim_suffix("套装"), counts[id]])
	return "套装   " + "   ".join(parts) if not parts.is_empty() else ""
