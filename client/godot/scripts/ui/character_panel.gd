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
var ritual := false
var quote := {}
var trial := false
var advance: Button
var entry: Button
var back: Button
var action: Button

func _ready() -> void:
	name = "CharacterPanel"
	hud = get_parent()
	z_index = 22
	size = SHEET
	hide()
	var close := _button("Close", "×", Vector2(454, 8))
	close.pressed.connect(_close)
	for i in KEYS.size():
		var b := _button(KEYS[i], "+", Vector2(197, 104 + 46 * i))
		b.pressed.connect(_allocate.bind(KEYS[i]))
		plus.append(b)
	entry = _button("Rebirth", "转生", Vector2(20, 292))
	advance = _button("Advance", "转职进阶", Vector2(132, 292))
	advance.pressed.connect(_show_trial)
	back = _button("Back", "返回属性", Vector2(22, 290))
	action = _button("Proceed", "开始转生", Vector2(277, 290))
	for b in [entry, advance, back, action]:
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
	PanelSkin.chip(b, caption == "+")
	b.add_theme_font_size_override("font_size", 22)
	add_child(b)
	return b

func open() -> void:
	if hud._panel != "" or hud._has_blocking_overlay(): return
	move_to_front()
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
	for b in plus:
		b.visible = not ritual and not trial
		b.disabled = GameApp.free_points <= 0
	entry.visible = not ritual and not trial
	entry.text = "转生%s" % _combat_value("rebirth")
	advance.visible = entry.visible and not a.is_empty()
	for b in [entry, advance]:
		b.custom_minimum_size.x = 102 if advance.visible else 210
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
		if quote != current: quote.clear()
		var capped := next > int(offer.max)
		back.text = "返回属性" if quote.is_empty() else "取消"
		action.text = "已达上限" if capped else ("开始转生" if quote.is_empty() else "确认转生")
		action.disabled = capped or GameApp.level < int(offer.level) or GameApp.inventory.gold < int(offer.gold) or _gems(int(offer.gemId)) < int(offer.gems)
	elif ritual:
		action.disabled = true
	queue_redraw()

func _show_ritual(on: bool) -> void:
	ritual = on
	quote.clear()
	_refresh()

func _show_trial() -> void:
	trial = true
	_refresh()

func _back() -> void:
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

func _draw_ritual() -> void:
	var o: Dictionary = GameApp.latest_attrs.get("rebirthOffer", {})
	if o.is_empty(): return
	var n := int(GameApp.latest_attrs.rebirth)
	var capped := n >= int(o.max)
	var confirm := not quote.is_empty()
	var red := Color("ff937a")
	_text(22, 38, 200, "确认转生" if confirm else "角色转生", GOLD, 22)
	_text(170, 36, 264, "Lv.%d    ·    转生%d / %d" % [GameApp.level, n, int(o.max)], IVORY, 17, true)
	for i in int(o.max):
		draw_rect(Rect2(23 + i * 46.5, 62, 42, 4), GOLD if i < n else LINE)
	if confirm:
		_text(24, 102, 455, "保留    装备、技能、公会、背包及已解锁称号", IVORY, 17)
		_text(24, 139, 455, "重置    回到 Lv.1，经验清零，原加点及余点清除", red, 17)
		_text(24, 176, 455, "重发    累计转生属性点 %d 点，操作不可撤销" % ((n+1)*int(o.points)), GOLD, 17)
	else:
		var tier := n if capped else n + 1
		_text(24, 102, 460, "已达转生上限" if capped else "转生%d    ·    解锁称号〈%s〉" % [tier, o.title], GOLD, 20)
		_text(24, 140, 456, "永久属性点    +%d / 次" % int(o.points), IVORY, 16)
		_text(282, 140, 197, "累计  +%d 点" % (tier*int(o.points)), GOLD, 16, true)
		_text(24, 172, 456, "生命、魔力、双攻双防    +%d%% / 次" % int(o.percent), IVORY, 16)
		_text(332, 172, 147, "累计  +%d%%" % (tier*int(o.percent)), GOLD, 16, true)
	if capped: return
	draw_style_box(PanelSkin.face(false), Rect2(21, 193, 466, 53))
	_text(34, 226, 110, "等级  %d" % int(o.level), IVORY if GameApp.level >= int(o.level) else red, 16)
	_text(150, 226, 177, "金币  %d" % int(o.gold), IVORY if GameApp.inventory.gold >= int(o.gold) else red, 16)
	_text(328, 226, 142, "祝福宝石  × %d" % int(o.gems), IVORY if _gems(int(o.gemId)) >= int(o.gems) else red, 16, true)
	_text(24, 271, 462, "请先满足红色条件" if action.disabled else "副本、战斗及交易期间无法转生", SUB, 14)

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

func _draw() -> void:
	PanelSkin.draw_window(self, Rect2(Vector2.ZERO, size))
	if trial:
		_draw_trial(GameApp.latest_attrs.advance)
		return
	if ritual:
		_draw_ritual()
		return
	_text(20, 37, 110, "角色属性", GOLD, 22)
	_text(140, 36, 208, "%s   Lv.%d" % [ServerRules.class_name_of(GameApp.my_class), GameApp.level], IVORY, 17)
	_text(308, 36, 130, "战力  " + _combat_value("power"), GOLD, 17, true)
	draw_rect(Rect2(252, 70, 1, 264), LINE)
	_text(22, 90, 88, "基础属性", GOLD, 17)
	var points := GameApp.free_points
	draw_style_box(PanelSkin.face(points > 0), Rect2(112, 68, 129, 30))
	_text(122, 89, 110, "剩余点数  %d" % points, GOLD if points > 0 else SUB, 15, true)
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
