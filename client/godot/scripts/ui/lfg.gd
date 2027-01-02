extends Control

const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const MU = preload("res://scripts/ui/mu_theme.gd")
const Badge = preload("res://scripts/ui/party_badge.gd")
const ROLES := {"":"不限", "tank":"坦克", "healer":"治疗", "dps":"输出"}
var need := ""
var role_button: Button
var filter: Button
var filter_mode := 0
var dungeon: Button
var panel := Control.new()
var tabs := HBoxContainer.new()
var rows := VBoxContainer.new()
var status: Label
var level := SpinBox.new()
var activity := ""
var state: Dictionary = {}
var post: Button
var queue: Button
var cancel: Button
var refresh_in := 0.0
var _subtitle: Label

func _label(parent: Control, text: String, width: int, color := MU.TEXT_MAIN) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", color)
	l.custom_minimum_size.x = width
	l.clip_text = true
	if width == 0: l.size_flags_horizontal = SIZE_EXPAND_FILL
	parent.add_child(l)
	return l

func _button(parent: Control, text: String, cb: Callable, active := false) -> Button:
	var b := Button.new()
	b.text = text
	PanelSkin.chip(b, active)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b

func _ready() -> void:
	name = "PartyFinder"
	hide()
	z_index = 29
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	theme = Theme.new()
	MU.apply_widget_theme(theme)
	var shade := ColorRect.new()
	shade.color = Color("08090db0")
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(shade)
	add_child(panel)
	panel.name = "Board"
	panel.draw.connect(func(): PanelSkin.draw_window(panel, Rect2(Vector2.ZERO, panel.size)))
	var col := VBoxContainer.new()
	panel.add_child(col)
	col.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	col.offset_left = 16
	col.offset_right = -16
	col.offset_top = 8
	col.offset_bottom = -12
	col.add_theme_constant_override("separation", 7)
	var head := HBoxContainer.new()
	col.add_child(head)
	var title := _label(head, "组队招募大厅", 164, MU.TEXT_GOLD)
	title.add_theme_font_size_override("font_size", 22)
	_subtitle = _label(col, "自动匹配  ·  同地图、同活动、队长等级差不超过 10 级，匹配成功直接入队", 0, MU.TEXT_SUB)
	_subtitle.name = "FinderHint"
	_label(head, "当前地图   /   Lv.%d" % GameApp.level, 0, MU.TEXT_MUTED).name = "MapLevel"
	filter = _button(head, "全部等级", _cycle_filter)
	filter.custom_minimum_size.x = 126
	dungeon = _button(head, "副本集结", _open_dungeon, true)
	_button(head, "刷新", _request.bind("view")).name = "Refresh"
	_button(head, "✕", hide).name = "Close"
	col.add_child(tabs)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)
	rows.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.add_child(rows)
	status = _label(col, "", 0, MU.TEXT_SUB)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 10)
	col.add_child(foot)
	_label(foot, "招募等级 ≥", 96, MU.TEXT_SUB)
	level.min_value = 1
	level.custom_minimum_size = Vector2(108, 44)
	foot.add_child(level)
	role_button = _button(foot, "招募：不限", _cycle_need)
	role_button.custom_minimum_size.x = 124
	post = _button(foot, "发布招募", _request.bind("post"), true)
	queue = _button(foot, "自动匹配", _request.bind("queue"))
	cancel = _button(foot, "撤销", _request.bind("cancel"))
	for b in [post, queue, cancel]: b.size_flags_horizontal = SIZE_EXPAND_FILL
	resized.connect(_fit)
	GameApp.dungeon_changed.connect(func(data: Dictionary):
		if data.get("phase") in ["check", "run"]: hide())
	GameApp.party_invite_changed.connect(func():
		if not GameApp.party_incoming.is_empty(): hide())

func _fit() -> void:
	panel.size = Vector2(minf(size.x - 32, 764), minf(size.y - 24, 476))
	panel.position = ((size - panel.size) / 2).floor()
	panel.queue_redraw()

func reopen() -> void:
	show()
	_fit()
	panel.find_child("MapLevel", true, false).text = "当前地图   /   Lv.%d" % GameApp.level
	level.max_value = maxi(1, GameApp.level)
	apply_state({"msg":"正在获取招募信息…"})
	_request("view")

func _cycle_need() -> void:
	var keys := ROLES.keys()
	need = keys[(keys.find(need) + 1) % keys.size()]
	role_button.text = "招募：" + ROLES[need]
	PanelSkin.chip(role_button, need != "")

func _request(action: String, id := 0) -> void:
	refresh_in = 10
	level.apply()
	if not GameApp.request_lfg({"action":action, "need":need if action == "post" and dungeon.visible else "", "direct":action in ["join", "queue"], "activity":activity, "minLevel":int(level.value), "id":id}):
		status.text = "未连接服务器"

func _process(delta: float) -> void:
	if visible and not GameApp.offline:
		refresh_in -= delta
		if refresh_in <= 0: _request("view")

func _open_dungeon() -> void:
	hide()
	GameApp.dungeon_ui.reopen(activity == "团队副本")

func _cycle_filter() -> void:
	filter_mode = (filter_mode + 1) % 3
	filter.text = ["全部等级", "等级达标", "队长 ±10 级"][filter_mode]
	PanelSkin.chip(filter, filter_mode != 0)
	apply_state(state)

func _select(a: String) -> void:
	activity = a
	apply_state(state)

func apply_state(data: Dictionary) -> void:
	state = data
	for box in [tabs, rows]:
		for child in box.get_children():
			box.remove_child(child)
			child.queue_free()
	var options: Array = data.activities if data.get("activities") is Array else []
	if not options.is_empty() and not options.has(activity): activity = options[0]
	dungeon.visible = activity in ["组队副本", "团队副本"]
	role_button.visible = dungeon.visible
	var role := str(data.get("role", ""))
	_subtitle.text = ("我的职责 · %s    /    " % ROLES[role] if dungeon.visible and role in ROLES and role != "" else "") + "自动匹配同图同活动，队长等级差 ≤ 10 级，符合招募条件直接入队"
	for a in options:
		var tab := _button(tabs, a, _select.bind(a), a == activity)
		tab.size_flags_horizontal = SIZE_EXPAND_FILL
	var waiting := str(data.get("queue", ""))
	var mine := ""
	var listings: Array = data.rows if data.get("rows") is Array else []
	for r in listings:
		if r.mine: mine = r.activity
		if r.activity != activity: continue
		if not r.mine and filter_mode != 0:
			if GameApp.level < r.minLevel or (filter_mode == 2 and absi(int(r.level) - GameApp.level) > 10): continue
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", PanelSkin.face(false))
		rows.add_child(card)
		var line := HBoxContainer.new()
		card.add_child(line)
		var icon := Control.new()
		icon.custom_minimum_size.x = 32
		var job := int(r.get("class", 0))
		icon.tooltip_text = ServerRules.class_name_of(job)
		icon.draw.connect(func(): Badge.draw(icon, icon.size / 2, job))
		line.add_child(icon)
		_label(line, "Lv.%d" % r.level, 74, MU.TEXT_SUB)
		var leader_name := _label(line, r.name, 0)
		leader_name.tooltip_text = "队长 · %s" % r.name
		var capacity := int(r.get("capacity", data.capacity))
		var allowed: bool = GameApp.level >= r.minLevel and r.count < capacity and r.seconds > 0
		_label(line, "要求 Lv.%d" % r.minLevel, 128, MU.TEXT_MUTED if allowed else MU.TEXT_WARN)
		_label(line, "%d / %d 人" % [r.count, capacity], 104, MU.TEXT_SUB)
		var state_text := "空位可加入" if allowed else ("等级不足" if GameApp.level < r.minLevel else "已满或已过期")
		var wanted := str(r.get("need", ""))
		if wanted != "" and wanted in ROLES:
			allowed = allowed and role == wanted
			state_text = "招 " + ROLES[wanted]
		_label(line, state_text, 94, MU.TEXT_OK if allowed else MU.TEXT_WARN)
		_label(line, "%d 秒" % r.seconds, 90, MU.TEXT_MUTED)
		var join := _button(line, "我的招募" if r.mine else "一键入队", _request.bind("join", int(r.id)), allowed and not r.mine)
		join.disabled = r.mine or not allowed or not GameApp.party_members.is_empty()
	if rows.get_child_count() == 0:
		var empty := _label(rows, "暂无符合等级的队伍，试试全部等级" if filter_mode else "暂无招募，发布队伍或自动匹配同伴", 0, MU.TEXT_MUTED)
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty.custom_minimum_size.y = 84
	post.disabled = options.is_empty()
	queue.disabled = post.disabled or not GameApp.party_members.is_empty()
	cancel.disabled = mine.is_empty() and waiting.is_empty()
	status.text = "一键入队可直接加入符合等级要求的队伍"
	if dungeon.visible:
		status.text = ("普通出发 2–5 人" if activity == "组队副本" else "团队出发 4–10 人") + "  ·  入队后在副本集结确认出发"
	if not mine.is_empty(): status.text = "正在招募  ·  " + mine
	if not waiting.is_empty(): status.text = "匹配中  ·  %s   剩余 %d 秒" % [waiting, data.seconds]
	if not str(data.get("msg", "")).is_empty(): status.text = data.msg
