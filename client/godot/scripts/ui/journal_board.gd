extends ScrollContainer

signal depart
const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const MU = preload("res://scripts/ui/mu_theme.gd")
var columns := HBoxContainer.new()

func _ready() -> void:
	size_flags_vertical = SIZE_EXPAND_FILL
	horizontal_scroll_mode = SCROLL_MODE_DISABLED
	columns.size_flags_horizontal = SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 12)
	add_child(columns)
	_label(columns, "联网后可查看勇者大陆委托" if GameApp.offline else "正在读取委托…", MU.TEXT_SUB)
	GameApp.journal_changed.connect(_sync)

func _label(parent: Node, caption: String, tint: Color, small := false) -> Label:
	var label := Label.new()
	label.text = caption
	label.add_theme_color_override("font_color", tint)
	label.add_theme_font_size_override("font_size", 14 if small else 16)
	if parent is VBoxContainer:
		label.add_theme_color_override("font_outline_color", Color("21160d"))
		label.add_theme_constant_override("outline_size", 4)
	parent.add_child(label)
	return label

func _column(heading: String) -> VBoxContainer:
	var col := VBoxContainer.new()
	col.size_flags_horizontal = SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 4)
	columns.add_child(col)
	_label(col, heading, MU.TEXT_GOLD)
	return col

func _sync(data: Dictionary) -> void:
	if not visible or data.rows.size() != 6: return
	for node in columns.get_children():
		columns.remove_child(node)
		node.queue_free()
	var jobs := _column("每日狩猎   ·   免费换单 %d 次" % data.remaining)
	var story := _column("商队三程   ·   每日护送")
	for i in 6:
		if i == 4: _label(story, "荒野秘闻   ·   永久收藏", Color("90dfc3"))
		_card(jobs if i < 3 else story, data, i)
	_label(jobs, "北京零点重置狩猎与护送，领取后开启下一程。", MU.TEXT_SUB, true).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

func _button(parent: Node, caption: String, pressed: Callable, primary := false) -> void:
	var button := Button.new()
	button.text = caption
	button.pressed.connect(pressed)
	button.custom_minimum_size.x = 66
	PanelSkin.chip(button, primary)
	parent.add_child(button)

func _card(col: Control, data: Dictionary, i: int) -> void:
	var row: Dictionary = data.rows[i]
	var card := PanelContainer.new()
	var ready_now: bool = row.action == "claim"
	var edge := Color("e2b85d") if ready_now else Color("745632")
	if i >= 4: edge = Color("468373")
	card.add_theme_stylebox_override("panel", MU._flat_box(Color("241d17") if i < 4 else Color("162827"), edge, 1, 5, 12, 4))
	col.add_child(card)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 1)
	card.add_child(box)
	var head := HBoxContainer.new()
	box.add_child(head)
	_label(head, str(row.title), MU.TEXT_MAIN).size_flags_horizontal = SIZE_EXPAND_FILL
	if row.action == "hidden":
		_label(head, "线索", Color("90dfc3"), true)
		_label(box, str(row.detail), MU.TEXT_SUB, true)
		return
	if row.gold: _label(head, "%d 金" % row.gold, MU.TEXT_GOLD)
	var line := HBoxContainer.new()
	box.add_child(line)
	var text := str(row.detail)
	if i < 3: text += " (%d,%d)" % [row.x, row.y]
	if row.action != "paid": text += "   %d/%d" % [row.count, row.goal]
	var desc := _label(line, text, MU.TEXT_SUB, true)
	desc.size_flags_horizontal = SIZE_EXPAND_FILL
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	match row.action:
		"accept":
			if data.remaining > 0: _button(line, "换单", GameApp.journal_action.bind("roll", data, i, row.target))
			_button(line, "接取", GameApp.journal_action.bind("accept", data, i, row.target), true)
		"claim": _button(line, "领取", GameApp.journal_action.bind("claim", data, i, row.target), true)
		"go": _button(line, "前往", _travel.bind(row))
		"paid": _label(line, "已结算", MU.TEXT_OK)

func _travel(row: Dictionary) -> void:
	var world := get_tree().get_first_node_in_group("movement_authority")
	var goal := {"map":"lorencia", "tile":Vector2i(row.x, row.y)}
	if row.target == 0: goal.npc = 3
	if world != null and world.get("_adventure") != null and world._adventure.navigate_to(goal):
		depart.emit()
	else:
		GameApp.toast.emit("请前往勇者大陆 (%d,%d)" % [row.x,row.y])
