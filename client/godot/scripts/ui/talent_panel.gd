extends ColorRect

const MuTheme = preload("res://scripts/ui/mu_theme.gd")
var body := VBoxContainer.new()
var confirming := false
var pending := false

func _ready() -> void:
	name = "TalentPanel"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	color = Color("090912ed")
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var frame := PanelContainer.new()
	center.add_child(frame)
	frame.add_theme_stylebox_override("panel", MuTheme._flat_box(Color("151829"), Color("b18950"), 2, 10, 16, 12))
	frame.add_child(body)
	body.add_theme_constant_override("separation", 8)
	GameApp.skill_sync.connect(_sync)
	GameApp.learn_skill_result.connect(_result)
	GameApp.inventory.changed.connect(_draw_tree)
	_draw_tree()

func _sync(_skills: Array) -> void:
	confirming = false
	pending = false
	_draw_tree()

func _result(reply: Dictionary) -> void:
	if int(reply.get("skillId", 0)) == -1 and not reply.get("ok", false):
		pending = false
		confirming = false
		_draw_tree()

func _row() -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	body.add_child(h)
	return h

func _text(h: Control, caption: String, tint: Color, px := 16) -> Label:
	var label := Label.new()
	label.text = caption
	label.add_theme_color_override("font_color", tint)
	label.add_theme_font_size_override("font_size", px)
	h.add_child(label)
	return label

func _button(h: Control, caption: String, action: Callable, active := false) -> Button:
	var b := Button.new()
	b.text = caption
	b.custom_minimum_size = Vector2(50,44)
	b.add_theme_font_size_override("font_size", 16)
	MuTheme.apply_chrome_button(b, "primary" if active else "secondary")
	b.pressed.connect(action)
	h.add_child(b)
	return b

func _draw_tree() -> void:
	for child in body.get_children():
		body.remove_child(child)
		child.queue_free()
	var t := GameApp.talent_tree
	if t.is_empty():
		queue_free()
		return
	var h := _row()
	_text(h, "%s  ·  职业天赋" % ServerRules.class_name_of(int(t["class"])), MuTheme.TEXT_GOLD, 22).size_flags_horizontal = SIZE_EXPAND_FILL
	_text(h, "可用 %d   /   已投入 %d     " % [t.available,t.spent], MuTheme.TEXT_OK, 18)
	_button(h, "返回", queue_free)
	_text(body, "每 5 级获得 1 点，上限 12 点   ·   前置达到 2 级解锁下一阶   ·   加成为每级数值", MuTheme.TEXT_SUB)
	for branch in 2:
		h = _row()
		for tier in 3:
			var i := branch*3+tier
			var n: Dictionary = t.nodes[i]
			if tier:
				_text(h, "›", MuTheme.TEXT_MUTED if n.locked else MuTheme.TEXT_GOLD, 24)
			var can_add: bool = not n.locked and n.rank < n.max and t.available > 0
			var state := "未解锁" if n.locked else "%d / %d" % [n.rank,n.max]
			var b := _button(h, "%s   %s\n%s  %s" % [n.name,state,n.effect,"＋" if can_add else ""], _send.bind(i+1), can_add)
			b.name = "Talent%d" % (i+1)
			b.custom_minimum_size = Vector2(208,64)
			b.size_flags_horizontal = SIZE_EXPAND_FILL
			b.disabled = not can_add or pending or confirming
			b.add_theme_stylebox_override("disabled", MuTheme._flat_box(Color("22253a") if n.locked else Color("343451"), Color("494d66") if n.locked else Color("ad8a57")))
			b.add_theme_color_override("font_disabled_color", MuTheme.TEXT_MUTED if n.locked else MuTheme.TEXT_MAIN)
	_text(body, "大师被动   /   累计投入自动激活", MuTheme.TEXT_GOLD, 17)
	h = _row()
	for m in t.masteries:
		var card := PanelContainer.new()
		card.size_flags_horizontal = SIZE_EXPAND_FILL
		var fill := Color("202338") if m.locked else Color("163833")
		var border := Color("494d66") if m.locked else Color("4a9c82")
		card.add_theme_stylebox_override("panel", MuTheme._flat_box(fill, border))
		h.add_child(card)
		var caption := "%d 点   %s   %s" % [m.max,m.name,m.effect]
		_text(card, caption, MuTheme.TEXT_MUTED if m.locked else MuTheme.TEXT_OK).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	h = _row()
	if confirming:
		_text(h, "清空天赋与被动，返还 %d 点？" % t.spent, MuTheme.TEXT_WARN).size_flags_horizontal = SIZE_EXPAND_FILL
		_button(h, "取消", _toggle)
		_button(h, "确认支付 %d 金币" % t.cost, _send.bind(-1), true).name = "ConfirmReset"
	else:
		_text(h, "金币  %d" % GameApp.inventory.gold, MuTheme.TEXT_SUB).size_flags_horizontal = SIZE_EXPAND_FILL
		var reset := _button(h, "洗点  ·  %d 金币" % t.cost, _toggle)
		reset.name = "ResetTalents"
		reset.disabled = pending or t.spent == 0 or GameApp.inventory.gold < t.cost

func _toggle() -> void:
	confirming = not confirming
	_draw_tree()

func _send(node: int) -> void:
	if pending or (node == -1 and not confirming):
		return
	var t := GameApp.talent_tree
	var request := {"class":t["class"],"revision":t.revision,"node":node,"cost":t.cost if node == -1 else 0}
	if GameApp.offline or not GameApp.client.is_open() or GameApp.client.send_cmd(Proto.C2S_LEARN_SKILL, {"talent":request}) < 0:
		GameApp.toast.emit("未连接服务器")
		return
	pending = true
	confirming = false
	_draw_tree()
