extends Control

const MU = preload("res://scripts/ui/mu_theme.gd")
const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const DESIGN := Vector2(792, 368)
var panel := Control.new()
var editors: Array[LineEdit] = []
var buttons: Array[Button] = []
var state := {}
var busy := true

func _ready() -> void:
	name = "PresetUI"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	draw.connect(func(): draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.56)))
	add_child(panel)
	panel.size = DESIGN
	panel.draw.connect(_paint)
	resized.connect(_fit)
	_fit()
	var close := _button(Vector2(734, 6), 44, "✕")
	MU.apply_close_button(close)
	close.pressed.connect(queue_free)
	for i in 3:
		var y := 86 + 73 * i
		var edit := LineEdit.new()
		panel.add_child(edit)
		edit.position = Vector2(68, y)
		edit.size = Vector2(168, 44)
		edit.placeholder_text = "方案 %d" % (i + 1)
		edit.add_theme_font_override("font", MU.body_font())
		edit.add_theme_font_size_override("font_size", 17)
		edit.add_theme_color_override("font_color", MU.GOLD_HI)
		edit.add_theme_stylebox_override("normal", PanelSkin.face(false))
		edit.add_theme_stylebox_override("focus", PanelSkin.face(true))
		edit.text_submitted.connect(func(_s): _request("rename", i))
		editors.append(edit)
		for j in 3:
			var b := _button(Vector2([242, 516, 642][j], y), [78, 118, 118][j], ["改名", "保存当前", "一键切换"][j])
			PanelSkin.chip(b, j == 2)
			b.pressed.connect(_request.bind(["rename", "save", "swap"][j], i))
			buttons.append(b)
	GameApp.preset_changed.connect(_reply)
	_refresh()
	GameApp.preset_action("info")

func _fit() -> void:
	var factor := minf(1.5, minf((size.x - 16) / DESIGN.x, (size.y - 16) / DESIGN.y))
	panel.scale = Vector2.ONE * factor
	panel.position = (size - DESIGN * factor) * 0.5

func _button(pos: Vector2, width: int, caption: String) -> Button:
	var b := Button.new()
	panel.add_child(b)
	b.add_theme_font_override("font", MU.body_font())
	b.add_theme_font_size_override("font_size", 17)
	b.text = caption
	b.position = pos
	b.size = Vector2(width, 44)
	return b

func _request(action: String, i: int) -> void:
	if busy: return
	busy = true
	var new_name := editors[i].text.strip_edges() if action == "rename" else ""
	editors[i].release_focus()
	_refresh()
	GameApp.preset_action(action, i + 1, new_name)

func _reply(data: Dictionary) -> void:
	busy = false
	state = data
	_refresh()

func _row(i: int) -> Dictionary:
	var rows: Array = state.get("rows", [])
	return rows[i] if rows.size() == 3 else {}

func _refresh() -> void:
	for i in 3:
		var row := _row(i)
		var disabled := busy or row.is_empty() or int(state.get("limit", 0)) < 1
		editors[i].editable = not disabled
		if not busy:
			editors[i].max_length = int(state.get("limit", 8))
			editors[i].text = row.get("name", "")
		buttons[i * 3].disabled = disabled
		buttons[i * 3 + 1].disabled = disabled
		var swap := buttons[i * 3 + 2]
		swap.disabled = disabled or row.get("active", false) or row.get("count", 0) == 0
		swap.text = "穿戴中" if row.get("active", false) else "一键切换"
	panel.queue_redraw()

func _text(x: int, y: int, text: String, px: int, ink: Color, title := false) -> void:
	panel.draw_string(MU.title_font() if title else MU.body_font(), Vector2(x, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, ink)

func _paint() -> void:
	var rect := Rect2(Vector2.ZERO, DESIGN)
	PanelSkin.draw_window(panel, rect)
	MU.draw_gold_corners(panel, rect.grow(-4), 20)
	_text(25, 40, "装备预设", 26, MU.GOLD_HI, true)
	_text(168, 37, "保存当前穿戴会覆盖该方案，切换时按整套装备检查。", 16, MU.TEXT_SUB)
	for i in 3:
		var row := _row(i)
		var y := 108 + 73 * i
		var active: bool = row.get("active", false)
		panel.draw_rect(Rect2(18, y - 33, 756, 66), Color("382b19") if active else Color("211e1a"))
		panel.draw_rect(Rect2(18, y - 33, 3, 66), MU.GOLD if active else MU.GOLD_DIM)
		_text(31, y + 7, "0%d" % (i + 1), 20, MU.GOLD_HI, true)
		if row.get("count", 0) > 0:
			_text(347, y + 6, "%d 件  ·  评分 %d" % [row.count, row.score], 17, MU.TEXT_GOLD if active else MU.TEXT_MAIN)
		else:
			_text(347, y + 6, "尚未保存", 16, MU.TEXT_MUTED)
	panel.draw_line(Vector2(18, 303), Vector2(774, 303), MU.GOLD_DIM)
	var msg := str(state.get("msg", ""))
	_text(30, 339, "正在同步…" if busy else (msg if msg else "仅使用身上和背包中的装备。强化或改造后请重新保存预设。"), 17, MU.TEXT_SUB if busy or state.get("ok", false) else MU.TEXT_WARN)
