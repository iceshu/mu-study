extends Control
class_name RankUI

## Level-board overlay (G10): sends C2S_RankQuery 1080 and renders S2C_RankResult 1081.
const MuTheme = preload("res://scripts/ui/mu_theme.gd")
const PanelStyle = preload("res://scripts/ui/hud_panel_style.gd")
const MEDALS := [Color("ffda74"), Color("d3e2ef"), Color("efa575")]
const TINTS := [Color("3b2c14"), Color("222932"), Color("35221a")]
const HEADINGS := ["名次", "角色", "等级", "经验", "职业", "战力"]
const WIDTHS := [58, 0, 108, 98, 92, 88]

var panel: Control
var rows: VBoxContainer
var status: Label
var footer: MarginContainer
var pending: bool = false
var arena := false
var arena_tab: Button
var tower := false
var snapshot: Dictionary = {}
var headings: MarginContainer
var level_tab: Button
var tower_tab: Button
var hall_tab: Button
var hall := false
var week := 0
var scroll: ScrollContainer

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	z_index = 22
	var ui_theme := Theme.new()
	ui_theme.default_font = MuTheme.body_font()
	ui_theme.default_font_size = MuTheme.FS_BODY
	MuTheme.apply_widget_theme(ui_theme)
	theme = ui_theme
	var shade := ColorRect.new()
	shade.color = MuTheme.PANEL_SHADE
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(shade)
	shade.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed:
			queue_free()
	)
	panel = Control.new()
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(panel)
	panel.draw.connect(_draw_frame)
	var layout := VBoxContainer.new()
	panel.add_child(layout)
	layout.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	layout.offset_left = 18
	layout.offset_right = -18
	layout.offset_top = 9
	layout.offset_bottom = -14
	layout.add_theme_constant_override("separation", 6)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	layout.add_child(header)
	var crest_space := header.add_spacer(false)
	crest_space.size_flags_horizontal = SIZE_SHRINK_BEGIN
	crest_space.custom_minimum_size.x = 34
	level_tab = _button(header, "等级排行", _switch.bind(false))
	tower_tab = _button(header, "万魔塔", _switch.bind(true))
	arena_tab = _button(header, "竞技场", _switch.bind(false, true))
	hall_tab = _button(header, "名人堂", _switch.bind(false, false, true))
	status = _label("加载中…", Color("c4af8a"), MuTheme.FS_SMALL)
	status.size_flags_horizontal = SIZE_EXPAND_FILL
	status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	header.add_child(status)
	var refresh := _button(header, "刷新", _request)
	refresh.custom_minimum_size.x = 76
	PanelStyle.chip(refresh, true)
	MuTheme.apply_close_button(_button(header, "✕", queue_free))
	headings = MarginContainer.new()
	layout.add_child(headings)
	_switch(false)
	scroll = ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	layout.add_child(scroll)
	rows = VBoxContainer.new()
	rows.size_flags_horizontal = SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 3)
	scroll.add_child(rows)
	footer = MarginContainer.new()
	footer.visible = false
	layout.add_child(footer)
	# Fixed bands follow the list's usable width, including when a refresh removes the bar.
	var bar := scroll.get_v_scroll_bar()
	var align_bands := func() -> void:
		var gutter := int(bar.get_combined_minimum_size().x) if bar.visible else 0
		for band in [headings, footer]:
			band.add_theme_constant_override("margin_right", gutter)
	bar.visibility_changed.connect(align_bands)
	align_bands.call()
	GameApp.rank_result.connect(_on_rank_result)
	resized.connect(_fit)
	_fit()
	_request()

func _draw_frame() -> void:
	var rect := Rect2(Vector2.ZERO, panel.size)
	PanelStyle.draw_window(panel, rect)
	MuTheme.draw_gold_corners(panel, rect.grow(-4), 18)
	var crown := PackedVector2Array([Vector2(26, 24), Vector2(34, 30), Vector2(40, 20), Vector2(46, 30), Vector2(54, 24), Vector2(51, 37), Vector2(29, 37)])
	panel.draw_colored_polygon(crown, MuTheme.GOLD)
	panel.draw_line(Vector2(29, 40), Vector2(51, 40), MuTheme.GOLD_DIM, 2)
	for i in [0, 2, 4]:
		panel.draw_circle(crown[i], 2, MuTheme.GOLD_HI)

func _label(text: String, ink := MuTheme.TEXT_MAIN, pixels := MuTheme.FS_BODY) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", ink)
	label.add_theme_font_size_override("font_size", pixels)
	return label

func _button(parent: Node, text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(48, 44)
	button.pressed.connect(callback)
	parent.add_child(button)
	return button

func _fit() -> void:
	panel.size = Vector2(minf(size.x - 24, 744), minf(size.y - 24, 580))
	panel.position = (size - panel.size) / 2
	panel.queue_redraw()
	if hall and not snapshot.is_empty():
		_render(snapshot)

func _request() -> void:
	if pending:
		return
	pending = true
	status.text = "加载中…"
	if not GameApp.send_rank_query():
		pending = false
		status.text = "未连接服务器"

func _switch(show_tower: bool, show_arena := false, show_hall := false) -> void:
	hall = show_hall
	week = 0
	if scroll:
		scroll.scroll_vertical = 0
	PanelStyle.chip(hall_tab, hall)
	arena = show_arena
	tower = show_tower
	PanelStyle.chip(arena_tab, arena)
	PanelStyle.chip(level_tab, not tower and not arena and not hall)
	PanelStyle.chip(tower_tab, tower)
	for child in headings.get_children():
		headings.remove_child(child)
		child.queue_free()
	var names := HEADINGS.duplicate()
	if tower:
		names[3] = "最高层"
	if arena:
		names[3] = "积分"
	if not hall:
		headings.add_child(_card(names))
	if not snapshot.is_empty():
		_render(snapshot)

func _on_rank_result(payload: Dictionary) -> void:
	pending = false
	week = 0
	snapshot = payload
	_render(payload)

func _render(payload: Dictionary) -> void:
	for band in [rows, footer]:
		for child in band.get_children():
			band.remove_child(child)
			child.queue_free()
	footer.hide()
	if hall:
		for child in headings.get_children():
			headings.remove_child(child)
			child.queue_free()
	if not bool(payload.get("ok", false)):
		status.text = str(payload.get("msg", "查询失败"))
		return
	if hall:
		_render_hall(payload.get("hall", []))
		return
	var entries: Array = payload.get("arena" if arena else ("tower" if tower else "entries"), [])
	var updated := int(payload.get("updated", 0))
	if updated > 0:
		var secs := int(updated / 1000)
		status.text = "快照更新：%s · 共 %d 名" % [Time.get_datetime_string_from_unix_time(secs, true), entries.size()]
	else:
		status.text = "共 %d 名" % entries.size()
	if entries.is_empty():
		rows.add_child(_label("暂无上榜角色"))
		return
	for entry in entries:
		if not entry is Dictionary:
			continue
		var rank := int(entry.get("rank", 0))
		var player := str(entry.get("name", ""))
		var class_id := int(entry.get("class", 0))
		var job := ServerRules.class_name_of(class_id)
		var values := [str(rank), player, str(int(entry.get("level", 0))), str(int(entry.get("exp", 0))), job if job else str(class_id)]
		if int(entry.get("rebirth", 0)) > 0:
			values[2] = "转生%d · %s" % [int(entry.rebirth), values[2]]
		if tower:
			values[3] = "%d 层" % int(entry.best)
		if arena:
			values[3] = str(int(entry.get("points", 0)))
		values.append(str(int(entry.power)) if entry.has("power") else "—")
		# The snapshot contains names but no entity IDs or separate personal rank.
		var mine := not player.is_empty() and player == GameApp.my_name
		rows.add_child(_card(values, rank, class_id, mine))
		if mine and not footer.visible:
			footer.add_child(_card(values, rank, class_id, true))
			footer.show()
	if not footer.visible and not GameApp.my_name.is_empty():
		footer.add_child(_label("我的排名   ·   本次榜单未收录", MuTheme.TEXT_SUB, MuTheme.FS_SMALL))
		footer.show()

func _change_week(delta: int) -> void:
	week += delta
	scroll.scroll_vertical = 0
	_render(snapshot)

func _render_hall(history: Array) -> void:
	status.text = "每周一 00:00 · 北京时间"
	if history.is_empty():
		rows.add_child(_label("暂无名人堂记录"))
		return
	week = clampi(week, 0, history.size() - 1)
	var record: Dictionary = history[week]
	var nav := HBoxContainer.new()
	headings.add_child(nav)
	var older := _button(nav, "‹ 往期", _change_week.bind(1))
	PanelStyle.chip(older)
	older.disabled = week == history.size() - 1
	var period := "本周冠军" if week == 0 else "历届冠军"
	if record.get("baseline", false):
		period = "基准快照 · 无奖励"
	var date := _label("%s     /     %s" % [period, record.week], MuTheme.GOLD_HI, 19)
	date.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	date.size_flags_horizontal = SIZE_EXPAND_FILL
	nav.add_child(date)
	var newer := _button(nav, "近期 ›", _change_week.bind(-1))
	PanelStyle.chip(newer)
	newer.disabled = week == 0
	for winner in record.champions:
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", MuTheme._flat_box(Color("211b12"), Color("68502b"), 1, 4, 14, 1))
		rows.add_child(card)
		var line := HBoxContainer.new()
		line.custom_minimum_size.y = clampf((panel.size.y - 162) / 5, 36, 68)
		card.add_child(line)
		var values := [winner.board, winner.name, winner.score, "—" if record.baseline else winner.title]
		for i in values.size():
			var cell := _label(values[i], [MuTheme.GOLD, MuTheme.TEXT_MAIN, MuTheme.TEXT_SUB, MuTheme.GOLD_HI][i], 18 if i == 1 else 16)
			cell.custom_minimum_size.x = [98, 0, 155, 122][i]
			cell.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			cell.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			if i == 1:
				cell.size_flags_horizontal = SIZE_EXPAND_FILL
			if i == 3:
				cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				cell.add_theme_stylebox_override("normal", PanelStyle.face(true))
			line.add_child(cell)
	if record.champions.is_empty():
		rows.add_child(_label("本期暂无上榜记录"))

func _card(values: Array, rank := -1, class_id := 0, mine := false) -> PanelContainer:
	var heading := rank == -1
	var medal := rank >= 1 and rank <= 3
	var accent: Color = MEDALS[rank - 1] if medal else MuTheme.TEXT_SUB
	var fill: Color = TINTS[rank - 1] if medal else Color("211e19")
	var edge := accent.darkened(0.48) if medal else Color("393126")
	if heading:
		fill = Color("100f0d")
	elif mine:
		fill = Color("473315")
		edge = MuTheme.GOLD
	var card := PanelContainer.new()
	var face := MuTheme._flat_box(fill, edge, 1, 4, 6, 1)
	if mine or medal:
		face.border_width_left = 4
	card.add_theme_stylebox_override("panel", face)
	var line := HBoxContainer.new()
	line.custom_minimum_size.y = 26 if heading else 38
	line.add_theme_constant_override("separation", 12)
	card.add_child(line)
	for i in values.size():
		var ink := MuTheme.TEXT_MAIN
		if heading or i == 0 or (medal and i == 1):
			ink = accent
		elif i == 4:
			ink = Color("d7cbb5")
		var cell := _label(values[i], ink, MuTheme.FS_SMALL if heading else MuTheme.FS_BODY)
		cell.custom_minimum_size.x = WIDTHS[i]
		cell.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		cell.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		cell.size_flags_vertical = SIZE_FILL
		line.add_child(cell)
		match i:
			0, 2:
				cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			1:
				cell.size_flags_horizontal = SIZE_EXPAND_FILL
			3, 5:
				cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			4:
				var inset := StyleBoxEmpty.new()
				inset.content_margin_left = 48
				cell.add_theme_stylebox_override("normal", inset)
				if not heading:
					_portrait(cell, class_id)
	if medal:
		var number: Label = line.get_child(0)
		number.add_theme_font_size_override("font_size", 19)
		number.draw.connect(func() -> void:
			var center := number.size / 2
			number.draw_arc(center, 15, 0, TAU, 40, accent, 1.5, true)
			for side in [-1, 1]:
				for j in 3:
					var tip := center + Vector2(side * (27 - j * 2), j * 5 - 6)
					number.draw_line(tip, tip + Vector2(-5 * side, 4), accent, 2, true)
		)
	if mine:
		var name_cell: Label = line.get_child(1)
		var space := StyleBoxEmpty.new()
		space.content_margin_right = 58
		name_cell.add_theme_stylebox_override("normal", space)
		var tag := _label("本人", MuTheme.GOLD_HI, MuTheme.FS_SMALL)
		tag.add_theme_stylebox_override("normal", PanelStyle.face(true))
		name_cell.add_child(tag)
		tag.set_anchors_preset(PRESET_CENTER_RIGHT)
		tag.offset_left = -48
		tag.offset_right = -4
		tag.offset_top = -14
		tag.offset_bottom = 14
		tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return card

func _portrait(cell: Label, class_id: int) -> void:
	var path := ClassVisuals.portrait(class_id)
	if path.is_empty() or not ResourceLoader.exists(path):
		return
	var icon := TextureRect.new()
	icon.texture = load(path)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cell.add_child(icon)
	icon.set_anchors_preset(PRESET_CENTER_LEFT)
	icon.offset_left = 10
	icon.offset_right = 40
	icon.offset_top = -15
	icon.offset_bottom = 15
	icon.draw.connect(func() -> void: icon.draw_rect(Rect2(Vector2.ZERO, icon.size), Color("a68a57"), false))
