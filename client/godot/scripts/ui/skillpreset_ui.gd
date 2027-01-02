extends Control

const MU = preload("res://scripts/ui/mu_theme.gd")
const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const DESIGN := Vector2(804, 366)
var panel := Control.new()
var slots: Array[Button] = []
var saves: Array[Button] = []
var swaps: Array[Button] = []
var state := {}
var draft: Array = []
var selected := -1
var busy := false
var confirm_action := ""
var confirm_slot := 0

func _ready() -> void:
	name = "SkillPresetUI"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	draw.connect(func(): draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.66)))
	add_child(panel)
	panel.size = DESIGN
	panel.draw.connect(_paint)
	resized.connect(_fit)
	_fit()
	var close := _button(744, 7, 44, "✕", queue_free)
	MU.apply_close_button(close)
	for i in 4:
		slots.append(_button(112 + i * 166, 61, 158, "", _pick.bind(i)))
	for i in 3:
		var y := 124 + i * 64
		saves.append(_button(556, y, 104, "保存", _request.bind("save", i + 1)))
		swaps.append(_button(670, y, 104, "切换", _request.bind("swap", i + 1)))
		MU.apply_chrome_button(swaps[i], "primary")
	GameApp.skill_preset_changed.connect(_reply)
	_request("info", 0)

func _fit() -> void:
	var factor := minf(1.4, minf((size.x - 16) / DESIGN.x, (size.y - 16) / DESIGN.y))
	panel.scale = Vector2.ONE * factor
	panel.position = (size - DESIGN * factor) * 0.5

func _button(x: int, y: int, width: int, caption: String, callback: Callable) -> Button:
	var b := Button.new()
	panel.add_child(b)
	b.position = Vector2(x, y)
	b.size = Vector2(width, 44)
	b.text = caption
	b.add_theme_font_override("font", MU.body_font())
	b.add_theme_font_size_override("font_size", 17)
	MU.apply_chrome_button(b, "secondary")
	b.pressed.connect(callback)
	return b

func _pick(i: int) -> void:
	confirm_action = ""
	if selected < 0:
		selected = i
	else:
		var id := int(draft[i])
		draft[i] = draft[selected]
		draft[selected] = id
		selected = -1
	state.msg = ""
	_refresh()

func _dirty() -> bool:
	return not draft.is_empty() and draft != state.get("bar", [])

func _request(action: String, slot: int) -> void:
	if busy: return
	var overwrite := action == "save" and int(_row(slot - 1).bar[0]) > 0
	if overwrite or (action == "swap" and _dirty()):
		if confirm_action != action or confirm_slot != slot:
			selected = -1
			confirm_action = action
			confirm_slot = slot
			_refresh()
			return
	confirm_action = ""
	busy = true
	_refresh()
	GameApp.skill_preset_action(action, slot, draft)

func _reply(data: Dictionary) -> void:
	busy = false
	confirm_action = ""
	selected = -1
	if not data.get("ok", false) and _dirty():
		state.msg = data.get("msg", "操作失败，请重试")
		state.ok = false
		_refresh()
		return
	state = data
	draft = state.get("bar", []).duplicate()
	if draft.size() != 4 or int(draft[0]) == 0:
		draft.clear()
	_refresh()

func _row(i: int) -> Dictionary:
	var rows: Array = state.get("rows", [])
	return rows[i] if rows.size() == 3 else {}

func _refresh() -> void:
	for i in 4:
		var id := int(draft[i]) if draft.size() == 4 else 0
		slots[i].visible = id > 0
		slots[i].disabled = busy
		slots[i].text = "%d  %s" % [i + 1, ServerRules.skill_name(id)]
		MU.apply_chrome_button(slots[i], "primary" if selected == i else "secondary")
	for i in 3:
		var row := _row(i)
		var active := bool(row.get("active", false))
		var saved := not row.is_empty() and int(row.bar[0]) > 0
		saves[i].disabled = busy or row.is_empty() or draft.is_empty()
		saves[i].text = "覆盖保存" if saved else "保存"
		swaps[i].disabled = saves[i].disabled or not saved or active
		swaps[i].text = "使用中" if active else "切换"
		if confirm_slot == i + 1 and not confirm_action.is_empty():
			if confirm_action == "save":
				saves[i].text = "确认覆盖"
			else:
				swaps[i].text = "确认切换"
	panel.queue_redraw()

func _text(x: int, y: int, text: String, px: int, ink: Color, title := false) -> void:
	panel.draw_string(MU.title_font() if title else MU.body_font(), Vector2(x, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, ink)

func _paint() -> void:
	var rect := Rect2(Vector2.ZERO, DESIGN)
	PanelSkin.draw_window(panel, rect)
	MU.draw_gold_corners(panel, rect.grow(-4), 20)
	_text(25, 40, "技能栏预设", 26, MU.GOLD_HI, true)
	_text(187, 37, "点两个技能交换位置。保存只记录顺序与符文，脱战后切换才生效。", 16, MU.TEXT_SUB)
	_text(30, 90, "未保存" if _dirty() else "当前栏", 18, MU.TEXT_GOLD)
	for i in 3:
		var row := _row(i)
		var y := 146 + i * 64
		var active := bool(row.get("active", false))
		panel.draw_rect(Rect2(18, y - 29, 768, 58), Color("392c1b") if active else Color("211e1a"))
		panel.draw_rect(Rect2(18, y - 29, 3, 58), MU.GOLD if active else MU.GOLD_DIM)
		_text(32, y + 7, "0%d" % (i + 1), 20, MU.GOLD_HI, true)
		if row.is_empty() or int(row.bar[0]) == 0:
			_text(86, y + 6, "尚未保存", 16, MU.TEXT_MUTED)
			continue
		for j in 4:
			var id := int(row.bar[j])
			if id == 0: continue
			var x := 78 + 118 * j
			var path := "res://assets/ui/skills/skill_%d.webp" % ServerRules.skill_icon_id(id)
			if ResourceLoader.exists(path):
				panel.draw_texture_rect(load(path), Rect2(x, y - 18, 36, 36), false)
			_text(x + 41, y, ServerRules.skill_name(id), 16, MU.TEXT_GOLD if active else MU.TEXT_MAIN)
			for k in 4:
				var filled := (int(row.masks[j]) & (1 << k)) != 0
				panel.draw_circle(Vector2(x + 46 + k * 14, y + 12), 4, MU.GOLD_HI if filled else Color("60594f"))
	var msg := str(state.get("msg", ""))
	if confirm_action == "save":
		msg = "再次点击确认覆盖方案 0%d，原方案将被替换。" % confirm_slot
	elif confirm_action == "swap":
		msg = "切换至方案 0%d 将丢弃未保存的顺序，再次点击确认。" % confirm_slot
	elif selected >= 0:
		msg = "请选择另一个技能交换位置，再次点击取消。"
	elif _dirty() and msg.is_empty():
		msg = "顺序尚未生效。请选择方案保存，关闭将丢弃修改。"
	if msg.is_empty(): msg = "符文槽从左至右：强攻、迅捷、凝神、会心。脱战后可切换。"
	_text(30, 342, "正在同步…" if busy else msg, 16, MU.TEXT_SUB if busy or state.get("ok", false) else MU.TEXT_WARN)
