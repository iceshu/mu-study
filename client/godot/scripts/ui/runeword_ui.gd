extends Control

const BoardSkin = preload("res://scripts/ui/hud_panel_style.gd")
const DESIGN := Vector2(760, 354)
const GOLD := Color("ffda8e")
const MUTED := Color("c5b398")
const JADE := Color("89ebc7")
const INKS := {"炎":Color("ff9368"), "岩":GOLD, "风":Color("80dbea")}
var panel := Control.new()
var state := {}
var slot := ""
var sequence := ""
var pinned := ""
var goal := ""

func _ready() -> void:
	name = "RunewordUI"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	panel.size = DESIGN
	panel.draw.connect(_draw_board)
	add_child(panel)
	resized.connect(_fit)
	_fit()
	GameApp.runeword_changed.connect(refresh)
	refresh({"msg":"正在读取装备…"})
	GameApp.runeword_action()

func _fit() -> void:
	var factor := minf(1.55, minf((size.x - 20) / DESIGN.x, (size.y - 20) / DESIGN.y))
	panel.scale = Vector2.ONE * factor
	panel.position = (size - DESIGN * factor) / 2

# Only a shared prefix survives removing runes from the last slot.
func _prefix(target: String) -> int:
	var n := 0
	while n < sequence.length() and sequence[n] == target[n]:
		n += 1
	return n

func _draw_board() -> void:
	BoardSkin.draw_window(panel, Rect2(Vector2.ZERO, DESIGN))
	if not state.has("gear"): return
	var rim := Color("816135")
	panel.draw_line(Vector2(389, 74), Vector2(389, 330), rim)
	for i in state.recipes.size():
		var recipe: Dictionary = state.recipes[i]
		var matched := _prefix(recipe.sequence)
		var active := matched == 3
		var selected: bool = recipe.sequence == goal
		var rect := _card(i)
		panel.draw_rect(rect, Color("19342d") if active else (Color("392c1c") if selected else Color("261f19")))
		panel.draw_rect(rect, GOLD if selected else (JADE if active else rim), false, 2 if selected else 1)
		for j in 3:
			var start := Vector2(605 + 44*j, rect.position.y + 33)
			panel.draw_line(start, start + Vector2(26, 0), JADE if j < matched else rim, 2)
	if state.gear.is_empty(): return
	panel.draw_line(Vector2(83, 166), Vector2(303, 166), rim, 2)
	for i in 3:
		var center := Vector2(83 + 110*i, 166)
		var ink: Color = INKS[sequence[i]] if i < sequence.length() else rim
		if not goal.is_empty() and i < sequence.length() and i >= _prefix(goal): ink = Color("ff655d")
		if i < 2:
			var mid := center + Vector2(56, 0)
			panel.draw_polyline(PackedVector2Array([mid-Vector2(6,5), mid, mid-Vector2(6,-5)]), GOLD, 2, true)
		var diamond := PackedVector2Array()
		for k in 5: diamond.append(center + Vector2.UP.rotated(k * PI/2) * 44)
		panel.draw_colored_polygon(diamond.slice(0, 4), Color("231d18"))
		panel.draw_polyline(diamond, ink, 2, true)
		panel.draw_arc(center, 28, 0, TAU, 64, ink, 1, true)
		for k in 4: panel.draw_circle(diamond[k], 3, ink)

func _label(value: String, x: int, y: int, width: int, px := 16, ink := MUTED, center := false) -> void:
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.text = value
	l.position = Vector2(x, y)
	l.size = Vector2(width, 34)
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if center: l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", ink)
	panel.add_child(l)

func _button(key: String, title: String, x: int, y: int, width: int, callback: Callable, enabled := true) -> void:
	var b := Button.new()
	b.name = key
	b.text = title
	BoardSkin.chip(b, title.ends_with("★") and enabled, key == "Remove" and enabled)
	b.add_theme_font_size_override("font_size", 17)
	b.position = Vector2(x, y)
	b.size = Vector2(width, 44)
	b.disabled = not enabled
	b.pressed.connect(callback)
	panel.add_child(b)

func _card(index: int) -> Rect2:
	return Rect2(408, 107 + 74*index, 329, 64)

func _preview(code: String) -> void:
	pinned = "" if pinned == code else code
	refresh(state)

func _switch(index: int) -> void:
	pinned = ""
	slot = state.gear[wrapi(index, 0, state.gear.size())].slot
	state.msg = ""
	refresh(state)

func refresh(s: Dictionary) -> void:
	state = s
	sequence = ""
	goal = ""
	for c in panel.get_children():
		panel.remove_child(c)
		c.queue_free()
	panel.queue_redraw()
	_label("符文之语", 25, 12, 150, 25, GOLD)
	_button("Refresh", "刷新", 604, 8, 80, GameApp.runeword_action)
	_button("Close", "×", 696, 8, 44, queue_free)
	if not s.has("gear"):
		_label(s.msg, 80, 160, 600, 20, MUTED, true)
		return
	_label("精华 %d  ·  每枚 %d" % [s.balance, s.cost], 165, 13, 228, 17, GOLD)
	_label("点选目标   ·   从左到右刻满三槽生效", 410, 65, 325, 17, GOLD)
	_label("预览配方不会消耗精华", 410, 86, 325, 14, MUTED)
	var index := 0
	for i in s.gear.size():
		if s.gear[i].slot == slot: index = i
	if not s.gear.is_empty():
		if slot != s.gear[index].slot: pinned = ""
		slot = s.gear[index].slot
		sequence = s.gear[index].sequence
	var best := -1
	var target: Dictionary
	for i in s.recipes.size():
		var r: Dictionary = s.recipes[i]
		var matched := _prefix(r.sequence)
		if matched > best or r.sequence == pinned:
			best = matched
			target = r
		if r.sequence == pinned: break
	if not s.gear.is_empty() and (not pinned.is_empty() or not sequence.is_empty()):
		goal = target.sequence
	for i in s.recipes.size():
		var r: Dictionary = s.recipes[i]
		var rect := _card(i)
		var y := int(rect.position.y) + 1
		var matched := _prefix(r.sequence)
		var card := Button.new()
		card.name = "Recipe%d" % i
		card.flat = true
		card.focus_mode = Control.FOCUS_NONE
		card.position = rect.position
		card.size = rect.size
		card.disabled = s.gear.is_empty()
		card.pressed.connect(_preview.bind(r.sequence))
		panel.add_child(card)
		_label(r.name, 421, y+2, 85, 19, GOLD)
		_label("%d/3" % matched, 514, y+2, 68, 17, JADE if matched else MUTED)
		_label("已匹配", 514, y+25, 68, 13, JADE if matched else MUTED, true)
		for j in 3:
			var glyph: String = r.sequence[j]
			if j < 2: _label("→", 629+j*44, y+1, 22, 15, MUTED, true)
			_label(glyph, 596+j*44, y+1, 44, 20, INKS[glyph], true)
		var stats := PackedStringArray()
		if r.attack: stats.append("物攻/魔攻 +%d" % r.attack)
		if r.defense: stats.append("物防 +%d" % r.defense)
		var active := matched == 3
		_label(("生效   " if active else "预览   ") + "   ".join(stats), 421, y+30, 306, 15, JADE if active else MUTED)
	if s.gear.is_empty():
		_label("请先穿戴装备（翅膀除外）", 18, 160, 355, 18, MUTED, true)
		return
	var g: Dictionary = s.gear[index]
	_button("Prev", "‹", 25, 68, 46, _switch.bind(index-1), s.gear.size()>1)
	_button("Next", "›", 317, 68, 46, _switch.bind(index+1), s.gear.size()>1)
	_label("%s +%d   ·   %d/%d" % [g.name,g.level,index+1,s.gear.size()], 74, 73, 240, 18, GOLD, true)
	var hint := ""
	if not goal.is_empty() and best == sequence.length() and best < 3:
		hint = goal[best]
	for i in 3:
		var filled := i < sequence.length()
		_label(sequence[i] if filled else str(i+1), 58+110*i, 148, 50, 23, INKS[sequence[i]] if filled else MUTED, true)
		var rune: String = s.runes[i]
		var title := "刻" + rune if rune != hint else "刻" + rune + "★"
		_button("Socket%d" % i, title, 24+81*i, 255, 75, GameApp.runeword_action.bind("socket",g,rune,int(s.cost)), sequence.length()<3 and s.balance>=s.cost)
	_button("Remove", "移除末枚", 267, 255, 97, GameApp.runeword_action.bind("remove",g), not sequence.is_empty())
	var status := "点选右侧配方，预览刻印顺序"
	var ink := GOLD
	var undo := sequence.length() - best
	if best < 3:
		var affordable: bool = s.balance >= s.cost * (3 - best)
		_label(_price(3 - best), 395, 13, 200, 17, JADE if affordable else INKS["炎"])
	if best == 3:
		status = "已激活  ·  " + str(g.active)
		ink = JADE
	elif not goal.is_empty():
		var missing := PackedStringArray()
		for j in range(best, 3): missing.append(goal[j])
		if undo > 0:
			status = "%s · 先移除末 %d 枚，再刻 %s" % [target.name, undo, "→".join(missing)]
			ink = INKS["炎"]
		else:
			status = "%s · 还缺 %s · 下一枚 %s" % [target.name, "→".join(missing), hint]
			ink = JADE
	_label(status, 20, 214, 348, 17, ink, true)
	var note := "分解装备获得精华 · 移除不返还"
	if g.active: note = "移除将失去「%s」加成 · 不返还精华" % g.active
	_label(s.msg if s.msg else note, 16, 306, 358, 15, MUTED, true)
	_label("亮色符文 = 当前顺序 · 金色★ = 下一枚", 16, 326, 358, 13, MUTED, true)

func _price(count: int) -> String:
	var cost := int(state.cost) * count
	if state.balance < cost:
		return "完成还差 %d 精华" % (cost - state.balance)
	return "完成需 %d 精华" % cost
