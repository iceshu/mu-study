extends Control
class_name RankUI

## Snapshot boards and Hall use 1081. Monthly net points use the separate arena season response.
const MuTheme = preload("res://scripts/ui/mu_theme.gd")
const PanelStyle = preload("res://scripts/ui/hud_panel_style.gd")
const MEDALS := [Color("ffda74"), Color("d3e2ef"), Color("efa575")]
const TINTS := [Color("3b2c14"), Color("222932"), Color("35221a")]
const HEADINGS := ["名次", "角色", "等级", "经验", "职业", "战力"]
const WIDTHS := [58, 0, 116, 98, 112, 88]
enum Board { LEVEL, TOWER, ARENA, SEASON, HALL }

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
var season_tab: Button
var season := false
var monthly: Dictionary = {}
var season_received := 0
var season_timeout := 0
var rank_received := 0
var rule: Label
var reward: Label
var countdown: Label
var last_second := -1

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
	header.add_theme_constant_override("separation", 8)
	layout.add_child(header)
	var crest_space := header.add_spacer(false)
	crest_space.size_flags_horizontal = SIZE_SHRINK_BEGIN
	crest_space.custom_minimum_size.x = 34
	level_tab = _button(header, "等级榜", _switch.bind(Board.LEVEL))
	tower_tab = _button(header, "万魔塔", _switch.bind(Board.TOWER))
	arena_tab = _button(header, "竞技积分", _switch.bind(Board.ARENA))
	season_tab = _button(header, "竞技赛季", _switch.bind(Board.SEASON))
	hall_tab = _button(header, "名人堂", _switch.bind(Board.HALL))
	status = _label("加载中…", Color("c4af8a"), MuTheme.FS_SMALL)
	status.size_flags_horizontal = SIZE_EXPAND_FILL
	status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	header.add_child(status)
	var refresh := _button(header, "刷新", _request)
	refresh.custom_minimum_size.x = 76
	PanelStyle.chip(refresh, true)
	MuTheme.apply_close_button(_button(header, "✕", queue_free))
	var strip := PanelContainer.new()
	strip.add_theme_stylebox_override("panel", MuTheme._flat_box(Color("17130f"), Color("60482a"), 1, 4, 10, 4))
	layout.add_child(strip)
	var info := HBoxContainer.new()
	strip.add_child(info)
	rule = _label("", MuTheme.TEXT_MAIN, 15)
	reward = _label("", MuTheme.GOLD_HI, 15)
	countdown = _label("", Color("9de2d1"), 15)
	for cell in [rule, reward, countdown]:
		cell.size_flags_horizontal = SIZE_EXPAND_FILL
		cell.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		info.add_child(cell)
	reward.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	countdown.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	headings = MarginContainer.new()
	layout.add_child(headings)
	_switch(Board.LEVEL)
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
	GameApp.arena_season_changed.connect(_on_season)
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
	panel.size = Vector2(minf(size.x - 24, 804), minf(size.y - 24, 580))
	panel.position = (size - panel.size) / 2
	panel.queue_redraw()
	if (hall or season) and scroll:
		_render(monthly if season else snapshot)

func _request() -> void:
	if season:
		if GameApp.offline or not GameApp.client.is_open():
			status.text = "未连接服务器"
			return
		status.text = "加载中…"
		if season_timeout > Time.get_ticks_msec():
			return
		season_timeout = Time.get_ticks_msec() + 8000
		GameApp.arena_action("season")
		return
	if pending:
		return
	pending = true
	status.text = "加载中…"
	if not GameApp.send_rank_query():
		pending = false
		status.text = "未连接服务器"

func _switch(board: Board) -> void:
	season = board == Board.SEASON
	arena = board == Board.ARENA
	tower = board == Board.TOWER
	hall = board == Board.HALL
	PanelStyle.chip(season_tab, season)
	week = 0
	if scroll:
		scroll.scroll_vertical = 0
	PanelStyle.chip(hall_tab, hall)
	PanelStyle.chip(arena_tab, arena)
	PanelStyle.chip(level_tab, board == Board.LEVEL)
	PanelStyle.chip(tower_tab, tower)
	for child in headings.get_children():
		headings.remove_child(child)
		child.queue_free()
	var names := HEADINGS.duplicate()
	if tower:
		names[3] = "最高层"
	if arena:
		names[3] = "积分"
	if not hall and not season:
		headings.add_child(_card(names))
	elif season:
		headings.add_child(_season_card(["名次", "挑战者", "本月净积分", "奖励预览 · 金币"]))
	if scroll:
		_render(monthly if season else snapshot)
		if season:
			_request()
	else:
		_update_info()

func _on_rank_result(payload: Dictionary) -> void:
	pending = false
	snapshot = payload
	rank_received = Time.get_ticks_msec()
	if not season:
		week = 0
		_render(payload)

func _on_season(data: Dictionary) -> void:
	monthly = data
	season_timeout = 0
	season_received = Time.get_ticks_msec()
	if season:
		_render(data)

func _process(_delta: float) -> void:
	var second := int(Time.get_ticks_msec() / 1000)
	if second != last_second:
		last_second = second
		if season_timeout > 0 and Time.get_ticks_msec() >= season_timeout:
			season_timeout = 0
			if season:
				status.text = "查询超时 · 请刷新"
		_update_clock()

func _update_info() -> void:
	rule.text = "转生优先 › 等级 › 经验"
	if tower:
		rule.text = "最高通关层数 · 同层并列"
	elif arena:
		rule.text = "竞技总积分 · 非赛季净分"
	elif hall:
		rule.text = "周一 00:00 结算 · 北京时间"
	var gold := int(snapshot.get("hallGold", 0))
	reward.text = "周冠军 · 7 天称号 + %d 金币" % gold if gold > 0 else "周冠军奖励见名人堂"
	if season:
		rule.text = "主动挑战净分 > 0 上榜"
		reward.text = "每月 1 日零点 · 前三邮件领奖"
	_update_clock()

func _update_clock() -> void:
	var data := monthly if season else snapshot
	var history: Array = snapshot.get("hall", [])
	var until := int(monthly.get("until", 0)) if season else 0
	if not season and not history.is_empty():
		until = int(history[0].get("until", 0))
	if until <= 0:
		countdown.text = "北京时间" if season else "周一零点 · 北京时间"
		return
	var received := season_received if season else rank_received
	var now := int(data.get("serverNow", 0))
	if now > 0:
		now += int((Time.get_ticks_msec() - received) / 1000)
	else:
		now = int(Time.get_unix_time_from_system())
	var left := until - now
	if left <= 0:
		countdown.text = "已到结算时间 · 请刷新"
		return
	var title := "赛季剩余" if season else "距周结算"
	countdown.text = "%s  %d天 %02d:%02d:%02d" % [title, left / 86400, left / 3600 % 24, left / 60 % 60, left % 60]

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
	_update_info()
	if payload.is_empty():
		status.text = "未连接服务器" if GameApp.offline else "加载中…"
		return
	if season:
		_render_season(payload)
		return
	if not bool(payload.get("ok", false)):
		status.text = str(payload.get("msg", "查询失败"))
		return
	if hall:
		_render_hall(payload.get("hall", []))
		return
	var entries: Array = payload.get("arena" if arena else ("tower" if tower else "entries"), [])
	var updated := int(payload.get("updated", 0))
	if updated > 0:
		var secs := int(updated / 1000) + 8 * 3600
		status.text = "共 %d 名 · %s 更新" % [entries.size(), Time.get_time_string_from_unix_time(secs).left(5)]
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

func _render_season(data: Dictionary) -> void:
	if not data.has("month"):
		status.text = "竞技赛季"
		rows.add_child(_label(str(data.get("msg", "暂无赛季数据"))))
		return
	status.text = "%s 月榜" % data.month
	var top: Array = data.get("top", [])
	var prizes: Array = data.get("gold", [])
	for i in 3:
		var entry: Dictionary = top[i] if i < top.size() else {}
		var points := "%+d" % int(entry.points) if entry else "—"
		var prize := "%d" % int(prizes[i]) if i < prizes.size() else "—"
		rows.add_child(_season_card([str(i + 1), entry.get("name", "虚位以待"), points, prize], i + 1))
	var me: Dictionary = data.get("me", {})
	var rank := int(me.get("rank", 0))
	var pos := "第 %d 名" % rank if rank > 0 else "未上榜"
	var preview := "—"
	if rank > 0 and rank <= prizes.size():
		preview = str(int(prizes[rank - 1]))
	elif top.size() >= 3:
		preview = "超第三还需 %d 分" % maxi(1, int(top[2].points) - int(me.get("points", 0)) + 1)
	footer.add_child(_season_card([pos, "本人 · " + GameApp.my_name, "%+d" % int(me.get("points", 0)), preview], 4))
	footer.show()

func _season_card(values: Array, place := 0) -> PanelContainer:
	var card := PanelContainer.new()
	var accent: Color = MuTheme.TEXT_SUB if place == 0 else MuTheme.GOLD_HI
	var fill := Color("100f0d") if place == 0 else Color("473315")
	if place in [1, 2, 3]:
		accent = MEDALS[place - 1]
		fill = TINTS[place - 1]
	var face := MuTheme._flat_box(fill, accent.darkened(0.45), 1, 4, 10, 1)
	face.border_width_left = 4
	card.add_theme_stylebox_override("panel", face)
	var line := HBoxContainer.new()
	card.add_child(line)
	line.custom_minimum_size.y = 26 if not place else (42 if place == 4 else clampf((panel.size.y - 230) / 3, 38, 88))
	for i in values.size():
		var cell := _label(values[i], accent if i in [0, 3] or not place else MuTheme.TEXT_MAIN, 15 if not place else 18)
		cell.custom_minimum_size.x = [100, 0, 145, 208][i]
		cell.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if i == 1:
			cell.size_flags_horizontal = SIZE_EXPAND_FILL
			cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		line.add_child(cell)
	return card

func _change_week(delta: int) -> void:
	week += delta
	scroll.scroll_vertical = 0
	_render(snapshot)

func _render_hall(history: Array) -> void:
	status.text = "战盟奖归盟主"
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
	var period := "最近冠军" if week == 0 else "历届冠军"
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
		line.custom_minimum_size.y = clampf((panel.size.y - 190) / 5, 30, 68)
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
