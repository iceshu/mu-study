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
		var viable := matched > 0 and matched == sequence.length()
		var rect := Rect2(408, 107 + 74*i, 329, 64)
		panel.draw_rect(rect, Color("19342d") if active else Color("261f19"))
		panel.draw_rect(rect, JADE if viable else rim, false)
		for j in 3:
			var start := Vector2(605 + 44*j, rect.position.y + 33)
			panel.draw_line(start, start + Vector2(26, 0), JADE if j < matched else rim, 2)
	if state.gear.is_empty(): return
	panel.draw_line(Vector2(83, 166), Vector2(303, 166), rim, 2)
	for i in 3:
		var center := Vector2(83 + 110*i, 166)
		var ink: Color = INKS[sequence[i]] if i < sequence.length() else rim
		var diamond := PackedVector2Array()
		for k in 5: diamond.append(center + Vector2.UP.rotated(k * PI/2) * 44)
		panel.draw_colored_polygon(diamond.slice(0, 4), Color("231d18"))
		panel.draw_polyline(diamond, ink, 2, true)
		panel.draw_arc(center, 28, 0, TAU, 64, ink, 1, true)
		for k in 4: panel.draw_circle(diamond[k], 3, ink)

func _label(value: String, x: int, y: int, width: int, px := 16, ink := MUTED, center := false) -> void:
	var l := Label.new()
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
	BoardSkin.chip(b, key.begins_with("Socket") and enabled)
	b.add_theme_font_size_override("font_size", 17)
	b.position = Vector2(x, y)
	b.size = Vector2(width, 44)
	b.disabled = not enabled
	b.pressed.connect(callback)
	panel.add_child(b)

func _switch(index: int) -> void:
	slot = state.gear[wrapi(index, 0, state.gear.size())].slot
	state.msg = ""
	refresh(state)

func refresh(s: Dictionary) -> void:
	state = s
	sequence = ""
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
	_label("装备精华  %d    /    每枚消耗 %d" % [s.balance, s.cost], 180, 13, 410, 17, GOLD)
	_label("配方进度   ·   满三槽激活属性", 410, 65, 325, 18, GOLD)
	var index := 0
	for i in s.gear.size():
		if s.gear[i].slot == slot: index = i
	if not s.gear.is_empty():
		slot = s.gear[index].slot
		sequence = s.gear[index].sequence
	var best := -1
	var target: Dictionary
	for i in s.recipes.size():
		var r: Dictionary = s.recipes[i]
		var y: int = 108 + 74*i
		var matched := _prefix(r.sequence)
		if matched > best:
			best = matched
			target = r
		_label(r.name, 421, y+2, 85, 19, GOLD)
		_label("%d/3" % matched, 514, y+2, 68, 17, JADE if matched else MUTED)
		for j in 3:
			var glyph: String = r.sequence[j]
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
	if best > 0 and best == sequence.length() and best < 3:
		hint = target.sequence[best]
	for i in 3:
		var filled := i < sequence.length()
		_label(sequence[i] if filled else str(i+1), 58+110*i, 148, 50, 23, INKS[sequence[i]] if filled else MUTED, true)
		var rune: String = s.runes[i]
		var title := "刻" + rune if rune != hint else "刻" + rune + " ←"
		_button("Socket%d" % i, title, 24+81*i, 255, 75, GameApp.runeword_action.bind("socket",g,rune,int(s.cost)), sequence.length()<3 and s.balance>=s.cost)
	_button("Remove", "移除末枚", 267, 255, 97, GameApp.runeword_action.bind("remove",g), not sequence.is_empty())
	var status := "按配方顺序刻印 · " + _price(3)
	var ink := GOLD
	if g.active:
		status = "已激活  ·  " + str(g.active)
		ink = JADE
	elif not sequence.is_empty():
		var missing: String = target.sequence.substr(best)
		var undo := sequence.length() - best
		if undo > 0:
			status = "%s · 先移除末 %d 枚，再刻 %s" % [target.name, undo, missing]
			ink = INKS["炎"]
		else:
			status = "%s · 还缺 %s · %s" % [target.name, missing, _price(missing.length())]
			ink = JADE if s.balance >= s.cost * missing.length() else INKS["炎"]
	_label(status, 20, 214, 348, 17, ink, true)
	_label(s.msg if s.msg else "分解装备获得精华 · 移除不返还", 16, 306, 358, 15, MUTED, true)

func _price(count: int) -> String:
	var cost := int(state.cost) * count
	if state.balance < cost:
		return "差 %d 精华" % (cost - state.balance)
	return "需 %d 精华" % cost
