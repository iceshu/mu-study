# res://scripts/ui/skills_panel.gd
extends Control
class_name SkillsPanel

## Skill learn / upgrade overlay: lists class skills with level, proficiency,
## and gold learn/upgrade actions (C2S 1100 / S2C 1101).
const MuTheme = preload("res://scripts/ui/mu_theme.gd")
const ICON_DIR := "res://assets/ui/skills/"

var panel: Control
var rows: VBoxContainer
var status: Label
var pending: bool = false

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
	panel.draw.connect(func() -> void: MuTheme.draw_panel(panel, Rect2(Vector2.ZERO, panel.size)))
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 18)
	panel.add_child(margin)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 8)
	margin.add_child(layout)
	var header := HBoxContainer.new()
	layout.add_child(header)
	var title := _label("技能")
	title.add_theme_font_size_override("font_size", MuTheme.FS_H2)
	title.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	header.add_child(title)
	var presets := _button(header, "技能栏预设", func() -> void:
		if not has_node("SkillPresetUI"):
			add_child(preload("res://scripts/ui/skillpreset_ui.gd").new()))
	presets.name = "SkillPresetEntry"
	presets.custom_minimum_size.x = 132
	MuTheme.apply_chrome_button(presets, "secondary")
	var runes := _button(header, "技能符文", func() -> void:
		if not has_node("RuneUI"):
			add_child(preload("res://scripts/ui/rune_ui.gd").new()))
	runes.name = "RuneEntry"
	runes.custom_minimum_size.x = 112
	MuTheme.apply_chrome_button(runes, "secondary")
	var close_btn := _button(header, "✕", queue_free)
	MuTheme.apply_close_button(close_btn)
	close_btn.custom_minimum_size = Vector2(48, 44)
	status = _label("金币 %d" % int(GameApp.inventory.gold))
	status.add_theme_color_override("font_color", MuTheme.TEXT_SUB)
	layout.add_child(status)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	layout.add_child(scroll)
	rows = VBoxContainer.new()
	rows.size_flags_horizontal = SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 8)
	scroll.add_child(rows)
	if not GameApp.learn_skill_result.is_connected(_on_learn_result):
		GameApp.learn_skill_result.connect(_on_learn_result)
	if not GameApp.skill_level_up.is_connected(_on_level_bump):
		GameApp.skill_level_up.connect(_on_level_bump)
	if not GameApp.skill_sync.is_connected(_on_skill_sync):
		GameApp.skill_sync.connect(_on_skill_sync)
	if not GameApp.inventory.changed.is_connected(_on_inv_changed):
		GameApp.inventory.changed.connect(_on_inv_changed)
	resized.connect(_fit)
	_fit()
	_rebuild()

func _exit_tree() -> void:
	if GameApp.learn_skill_result.is_connected(_on_learn_result):
		GameApp.learn_skill_result.disconnect(_on_learn_result)
	if GameApp.skill_level_up.is_connected(_on_level_bump):
		GameApp.skill_level_up.disconnect(_on_level_bump)
	if GameApp.skill_sync.is_connected(_on_skill_sync):
		GameApp.skill_sync.disconnect(_on_skill_sync)
	if GameApp.inventory.changed.is_connected(_on_inv_changed):
		GameApp.inventory.changed.disconnect(_on_inv_changed)

func _label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", MuTheme.FS_BODY)
	l.add_theme_color_override("font_color", MuTheme.TEXT_MAIN)
	return l

func _button(parent: Node, text: String, callback: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(44, 44)
	b.pressed.connect(callback)
	parent.add_child(b)
	return b

func _fit() -> void:
	if panel == null:
		return
	panel.size = Vector2(minf(size.x - 24.0, 720.0), minf(size.y - 24.0, 640.0))
	panel.position = (size - panel.size) * 0.5

func _on_inv_changed() -> void:
	_rebuild()

func _on_skill_sync(_skills: Array) -> void:
	_rebuild()

func _on_level_bump(_skill_id: int, _level: int) -> void:
	_rebuild()

func _on_learn_result(payload: Dictionary) -> void:
	pending = false
	var ok := bool(payload.get("ok", false))
	var msg := str(payload.get("msg", ""))
	_rebuild()
	if ok:
		# 成功/失败提示必须在 rebuild 之后再设，否则会被 _rebuild 的 "金币 %d" 覆盖掉。
		status.text = "成功 · 金币 %d" % int(payload.get("gold", GameApp.inventory.gold))
		status.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	else:
		status.text = _msg_cn(msg)
		status.add_theme_color_override("font_color", Color(0.95, 0.35, 0.3))

func _msg_cn(msg: String) -> String:
	match msg:
		"not enough gold":
			return "金币不足"
		"level too low":
			return "等级不足"
		"already learned":
			return "已学会该技能"
		"skill not learned":
			return "未学习该技能"
		"bad skill level":
			return "目标等级无效"
		"skill maxed":
			return "技能已满级"
		"class mismatch":
			return "职业不符"
		"unknown skill":
			return "未知技能"
		"ok":
			return "成功"
		_:
			return msg if not msg.is_empty() else "操作失败"

func _rebuild() -> void:
	for c in rows.get_children():
		rows.remove_child(c)
		c.queue_free()
	status.text = "金币 %d" % int(GameApp.inventory.gold)
	status.add_theme_color_override("font_color", MuTheme.TEXT_SUB)
	var class_id := int(GameApp.my_class)
	for sid in ServerRules.class_skill_ids(class_id):
		rows.add_child(_make_row(int(sid)))

func _make_row(skill_id: int) -> Control:
	var sk: Dictionary = ServerRules.skill(skill_id)
	var level := GameApp.skill_level(skill_id)
	var learned := GameApp.skill_learned(skill_id)
	var exp_cur := GameApp.skill_exp(skill_id)
	var exp_need := 30 * maxi(level, 1) if level < 3 and learned else 0

	var row := PanelContainer.new()
	row.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_theme_stylebox_override("panel", MuTheme.card_style(learned))
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	row.add_child(body)

	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2(48, 48)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var path := ICON_DIR + "skill_%d.webp" % skill_id
	if ResourceLoader.exists(path):
		icon.texture = load(path)
	if not learned:
		icon.modulate = Color(0.45, 0.45, 0.5, 0.85)
	body.add_child(icon)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = SIZE_EXPAND_FILL
	body.add_child(info)
	var name_l := _label("%s · %s" % [ServerRules.skill_name(skill_id), ("Lv%d" % level) if learned else "未学习"])
	name_l.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	info.add_child(name_l)
	var range_tiles := ServerRules.effective_skill_range(skill_id, int(GameApp.my_class))
	var aoe_tag := " · 范围AOE" if bool(sk.get("aoe", false)) else ""
	var range_txt := " · 射程%d格" % range_tiles if range_tiles > 0 else ""
	var desc := _label("类型 %s%s%s · 蓝耗 %d · 冷却 %dms · 倍率 %.1f" % [
		ServerRules.skill_kind_cn(skill_id),
		aoe_tag,
		range_txt,
		ServerRules.skill_mp(skill_id),
		ServerRules.skill_cd_ms(skill_id),
		ServerRules.skill_mult(skill_id),
	])
	desc.add_theme_font_size_override("font_size", MuTheme.FS_SMALL)
	desc.add_theme_color_override("font_color", MuTheme.TEXT_SUB)
	info.add_child(desc)
	if learned and level < 3:
		var bar := ProgressBar.new()
		bar.custom_minimum_size = Vector2(0, 14)
		bar.max_value = float(maxi(exp_need, 1))
		bar.value = float(exp_cur)
		bar.show_percentage = false
		info.add_child(bar)
		var exp_l := _label("熟练 %d / %d" % [exp_cur, exp_need])
		exp_l.add_theme_font_size_override("font_size", MuTheme.FS_TINY)
		exp_l.add_theme_color_override("font_color", MuTheme.TEXT_MUTED)
		info.add_child(exp_l)
	elif not learned:
		var req := _label("需要等级 %d" % ServerRules.skill_req_level(skill_id))
		req.add_theme_font_size_override("font_size", MuTheme.FS_SMALL)
		req.add_theme_color_override("font_color", MuTheme.TEXT_MUTED)
		info.add_child(req)

	var actions := VBoxContainer.new()
	actions.custom_minimum_size.x = 148
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	body.add_child(actions)
	if not learned:
		var cost := ServerRules.skill_learn_gold(skill_id)
		var req_lv := ServerRules.skill_req_level(skill_id)
		var btn := _button(actions, "学习 %d金" % cost, _request.bind(skill_id, 1))
		MuTheme.apply_chrome_button(btn, "primary")
		var why := _learn_block_reason(req_lv, cost)
		if why != "":
			btn.disabled = true
			btn.tooltip_text = why
			var tip := _label(why)
			tip.add_theme_font_size_override("font_size", MuTheme.FS_TINY)
			tip.add_theme_color_override("font_color", Color(0.92, 0.44, 0.38))
			actions.add_child(tip)
	elif level < 3:
		var next_lv := level + 1
		var up_cost := ServerRules.skill_upgrade_gold(skill_id, next_lv)
		var btn2 := _button(actions, "升至%d · %d金" % [next_lv, up_cost], _request.bind(skill_id, next_lv))
		MuTheme.apply_chrome_button(btn2, "primary")
		if up_cost < 0:
			btn2.disabled = true
		elif int(GameApp.inventory.gold) < up_cost:
			btn2.disabled = true
			btn2.tooltip_text = "金币不足"
			var tip2 := _label("金币不足")
			tip2.add_theme_font_size_override("font_size", MuTheme.FS_TINY)
			tip2.add_theme_color_override("font_color", Color(0.92, 0.44, 0.38))
			actions.add_child(tip2)
	else:
		var maxed := _label("已满级")
		maxed.add_theme_font_size_override("font_size", MuTheme.FS_SMALL)
		actions.add_child(maxed)
	return row

func _learn_block_reason(req_lv: int, cost: int) -> String:
	if int(GameApp.level) < req_lv:
		return "等级不足（需%d）" % req_lv
	if int(GameApp.inventory.gold) < cost:
		return "金币不足"
	return ""

func _request(skill_id: int, level: int) -> void:
	if pending:
		return
	pending = true
	status.text = "处理中…"
	if not GameApp.send_learn_skill(skill_id, level):
		pending = false
		status.text = "未连接服务器"
