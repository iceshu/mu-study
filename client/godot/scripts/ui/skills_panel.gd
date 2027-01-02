# res://scripts/ui/skills_panel.gd
extends Control
class_name SkillsPanel

## Skill learn / upgrade overlay: lists class skills with level, proficiency,
## and gold learn/upgrade actions (C2S 1100 / S2C 1101).
const MuTheme = preload("res://scripts/ui/mu_theme.gd")
const ICON_DIR := "res://assets/ui/skills/"

const Build = preload("res://scripts/ui/skill_build.gd")
var path_index := 0
var path_buttons: Array[Button] = []
var apply_btn: Button
var reset_btn: Button
var route: Label
var changing := false
var last_attack: Vector2i
var shown_level := -1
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
	var title := _label("%s · 技能树" % ServerRules.class_name_of(GameApp.my_class))
	title.add_theme_font_size_override("font_size", MuTheme.FS_H2)
	title.name = "SkillTitle"
	MuTheme.style_title(title)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	header.add_child(title)
	var talents := _button(header, "职业天赋", func() -> void:
		if GameApp.talent_tree.is_empty():
			GameApp.toast.emit("等待服务器同步天赋")
		elif not has_node("TalentPanel"):
			add_child(preload("res://scripts/ui/talent_panel.gd").new()))
	talents.name = "TalentEntry"
	MuTheme.apply_chrome_button(talents, "primary")
	var presets := _button(header, "技能栏预设", func() -> void:
		if not changing and not has_node("SkillPresetUI"):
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
	var paths := HBoxContainer.new()
	layout.add_child(paths)
	for i in Build.PATHS.size():
		var tab := _button(paths, Build.PATHS[i], _select_path.bind(i))
		tab.size_flags_horizontal = SIZE_EXPAND_FILL
		path_buttons.append(tab)
	apply_btn = _button(paths, "一键应用推荐", _apply_bar.bind(false))
	apply_btn.custom_minimum_size.x = 152
	MuTheme.apply_chrome_button(apply_btn, "primary")
	reset_btn = _button(paths, "恢复默认", _apply_bar.bind(true))
	reset_btn.custom_minimum_size.x = 112
	MuTheme.apply_chrome_button(reset_btn, "secondary")
	route = _label("")
	route.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	layout.add_child(route)
	# Direct hits and highest tier only: server/configs/combo.yaml
	var note := _label("3 秒内命中续连  ·  3 / 5 / 10 击增伤 5% / 10% / 20%  ·  连接不同职业技能，本击另加 10%")
	note.add_theme_font_size_override("font_size", MuTheme.FS_SMALL)
	note.add_theme_color_override("font_color", MuTheme.TEXT_OK)
	layout.add_child(note)
	status = _label("")
	layout.add_child(status)
	GameApp.skill_preset_changed.connect(_on_bar_reply)
	GameApp.attr_sync.connect(_on_attrs)
	GameApp.exp_gain.connect(func(_data: Dictionary):
		if shown_level != GameApp.level:
			_rebuild())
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
	panel.size = Vector2(minf(size.x - 24.0, 900.0), minf(size.y - 24.0, 680.0))
	panel.position = (size - panel.size) * 0.5

func focus_learnable() -> void:
	await get_tree().process_frame
	for row in rows.get_children():
		if row.find_child("LearnBadge", true, false):
			(rows.get_parent() as ScrollContainer).ensure_control_visible(row)
			break

func _select_path(index: int) -> void:
	path_index = index
	_rebuild()
	(rows.get_parent() as ScrollContainer).scroll_vertical = 0

func _apply_bar(reset: bool) -> void:
	if changing or has_node("SkillPresetUI"):
		return
	_submit_bar(Build.order(GameApp.my_class, -1 if reset else path_index))

func _equip_first(id: int) -> void:
	if changing or has_node("SkillPresetUI"):
		return
	var bar := [id]
	for slot in range(1, 4):
		bar.append(ServerRules.slot_skill_id(GameApp.my_class, slot))
	_submit_bar(bar)

func _submit_bar(bar: Array) -> void:
	changing = true
	apply_btn.disabled = true
	reset_btn.disabled = true
	status.text = "正在同步技能栏…"
	GameApp.skill_preset_action("apply", 0, bar)

func _on_bar_reply(data: Dictionary) -> void:
	if not changing:
		return
	changing = false
	apply_btn.disabled = false
	reset_btn.disabled = false
	if data.get("ok", false):
		_rebuild()
		status.text = "已应用  ·  " + status.text
		status.add_theme_color_override("font_color", MuTheme.TEXT_OK)
	else:
		status.text = str(data.get("msg", "切换失败"))
		status.add_theme_color_override("font_color", MuTheme.TEXT_WARN)

func _on_attrs(attrs: Dictionary) -> void:
	var attack := Vector2i(attrs.get("atk", 0), attrs.get("matk", 0))
	if attack != last_attack:
		last_attack = attack
		_rebuild()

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
		"skill cooling":
			return "冷却结束后可切换流派"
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
	shown_level = GameApp.level
	var job := int(GameApp.my_class)
	var current := PackedStringArray()
	var recommended := PackedStringArray()
	for i in path_buttons.size():
		MuTheme.apply_chrome_button(path_buttons[i], "tab_active" if i == path_index else "tab")
	for slot in range(1, 5):
		var active := ServerRules.slot_skill_name(job, slot)
		if not active.is_empty():
			current.append("%d %s" % [slot, active])
	var bar := Build.order(job, path_index)
	for sid in bar:
		if sid == 0:
			continue
		var tag := ""
		if not GameApp.skill_learned(sid):
			tag = "（可学）" if GameApp.can_learn_class_skill(sid) else "（锁）"
		recommended.append(ServerRules.skill_name(sid) + tag)
		rows.add_child(_make_row(sid, recommended.size()))
	for id in ServerRules.class_skill_ids(job):
		if id > 1 and id not in bar:
			rows.add_child(_make_row(id))
	for id in [0, 1]:
		rows.add_child(_make_row(id))
	var footer := _label("脱战后可免费调序，不改等级、符文或预设。DPS 按单目标满攻、无防无暴击、无增伤估算。")
	footer.add_theme_font_size_override("font_size", MuTheme.FS_SMALL)
	footer.add_theme_color_override("font_color", MuTheme.TEXT_MUTED)
	rows.add_child(footer)
	route.text = "应用后栏位    " + "  →  ".join(recommended)
	status.text = "Lv%d    金币 %d     当前栏位    %s" % [shown_level, int(GameApp.inventory.gold), "  /  ".join(current)]
	status.add_theme_color_override("font_color", MuTheme.TEXT_SUB)

func _slot_hint(skill_id: int, proposed: int) -> String:
	if skill_id <= 1:
		return "天生技能"
	for slot in range(1, 5):
		if ServerRules.slot_skill_id(GameApp.my_class, slot) == skill_id:
			return "栏位 %d" % slot if proposed in [0, slot] else "栏位 %d → 推荐 %d" % [slot, proposed]
	return "未上栏 → 推荐 %d" % proposed if proposed else "未上栏"

func _make_row(skill_id: int, proposed := 0) -> Control:
	var sk: Dictionary = ServerRules.skill(skill_id)
	var level := GameApp.skill_level(skill_id)
	var learned := GameApp.skill_learned(skill_id)
	var exp_cur := GameApp.skill_exp(skill_id)
	var exp_need := 30 * maxi(level, 1) if level < 3 and learned else 0

	var row := PanelContainer.new()
	row.size_flags_horizontal = SIZE_EXPAND_FILL
	var available := GameApp.can_learn_class_skill(skill_id)
	var card := MuTheme.card_style(learned)
	if available:
		card.bg_color = Color("123534")
		card.border_color = MuTheme.TEXT_OK
	row.add_theme_stylebox_override("panel", card)
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	row.add_child(body)

	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2(48, 48)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var path := ICON_DIR + "skill_%d.webp" % ServerRules.skill_icon_id(skill_id)
	if ResourceLoader.exists(path):
		icon.texture = load(path)
	if not learned and not available:
		icon.modulate = Color(0.45, 0.45, 0.5, 0.85)
	body.add_child(icon)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = SIZE_EXPAND_FILL
	body.add_child(info)
	var req_lv := ServerRules.skill_req_level(skill_id)
	var cost := ServerRules.skill_learn_gold(skill_id)
	var heading := HBoxContainer.new()
	info.add_child(heading)
	var state := " · Lv%d" % level if learned else " · 未学习 · Lv%d 解锁" % req_lv
	if available:
		state = ""
		var badge := _label(" 可学习 ")
		badge.name = "LearnBadge"
		badge.autowrap_mode = TextServer.AUTOWRAP_OFF
		badge.size_flags_vertical = SIZE_SHRINK_CENTER
		badge.add_theme_color_override("font_color", Color("123534"))
		var box := StyleBoxFlat.new()
		box.bg_color = MuTheme.TEXT_OK
		box.set_corner_radius_all(5)
		badge.add_theme_stylebox_override("normal", box)
		heading.add_child(badge)
	var prefix := "奥义 · " if sk.get("ultimate", false) else ""
	var name_l := _label("%s%s%s    %s" % [prefix, ServerRules.skill_name(skill_id), state, _slot_hint(skill_id, proposed)])
	name_l.size_flags_horizontal = SIZE_EXPAND_FILL
	name_l.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	heading.add_child(name_l)
	var range_tiles := ServerRules.effective_skill_range(skill_id, int(GameApp.my_class))
	var aoe_tag := "群攻" if bool(sk.get("aoe", false)) else ""
	var range_txt := " 射程%d格" % range_tiles if range_tiles > 0 else ""
	name_l.text += "    " + ServerRules.skill_kind_cn(skill_id) + aoe_tag + range_txt
	var desc := _label("%s%s   |   MP %d / 次 · %.1f / 秒   |   冷却 %.1f 秒" % [
		"Lv1 预览  " if not learned else "", Build.preview(skill_id, level, GameApp.latest_attrs),
		ServerRules.skill_mp(skill_id), Build.mana_rate(skill_id), ServerRules.skill_cd_ms(skill_id) / 1000.0])
	desc.add_theme_font_size_override("font_size", MuTheme.FS_SMALL)
	desc.add_theme_color_override("font_color", MuTheme.TEXT_SUB)
	info.add_child(desc)
	if learned and level < 3:
		var next_effect := Build.preview(skill_id, level + 1, GameApp.latest_attrs)
		if ServerRules.skill_kind(skill_id) in ["buff", "dash"]:
			next_effect += "（不变）"
		var preview := _label("升至 Lv%d  →  %s" % [level + 1, next_effect])
		preview.add_theme_font_size_override("font_size", MuTheme.FS_SMALL)
		preview.add_theme_color_override("font_color", MuTheme.TEXT_OK)
		info.add_child(preview)
	if learned and level < 3 and ServerRules.skill_kind(skill_id) != "dash":
		var progress := HBoxContainer.new()
		info.add_child(progress)
		var bar := ProgressBar.new()
		bar.size_flags_horizontal = SIZE_EXPAND_FILL
		bar.size_flags_vertical = SIZE_SHRINK_CENTER
		bar.custom_minimum_size = Vector2(0, 10)
		bar.max_value = float(maxi(exp_need, 1))
		bar.value = float(exp_cur)
		bar.show_percentage = false
		progress.add_child(bar)
		var exp_l := _label("熟练 %d / %d · 满后自动升级" % [exp_cur, exp_need])
		exp_l.autowrap_mode = TextServer.AUTOWRAP_OFF
		exp_l.add_theme_font_size_override("font_size", MuTheme.FS_TINY)
		exp_l.add_theme_color_override("font_color", MuTheme.TEXT_MUTED)
		progress.add_child(exp_l)
	elif not learned:
		var req := _label("角色等级 %d / %d    ·    金币 %d / %d" % [GameApp.level, req_lv, GameApp.inventory.gold, cost])
		req.add_theme_font_size_override("font_size", MuTheme.FS_SMALL)
		req.add_theme_color_override("font_color", MuTheme.TEXT_MUTED)
		info.add_child(req)

	var stats: Dictionary = ServerRules.cast_costs.get(skill_id, {})
	if learned and stats.has("mastery"):
		_add_mastery(info, skill_id, stats)
	var advice := Build.rune(skill_id, path_index)
	var equipped := false
	for slot in range(1, 5):
		if ServerRules.slot_skill_id(GameApp.my_class, slot) == skill_id:
			equipped = true
	if learned and skill_id > 1 and not equipped:
		var equip := _button(body, "置于首位", _equip_first.bind(skill_id))
		equip.custom_minimum_size.x = 112
		equip.size_flags_vertical = SIZE_SHRINK_CENTER
		equip.tooltip_text = "原技能依次后移，第四栏移出"
		MuTheme.apply_chrome_button(equip, "secondary")
	elif not advice.is_empty():
		var hint := _label("推荐符文\n" + advice)
		hint.custom_minimum_size.x = 112
		hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		hint.add_theme_font_size_override("font_size", MuTheme.FS_SMALL)
		hint.add_theme_color_override("font_color", MuTheme.TEXT_OK)
		body.add_child(hint)
	var actions := VBoxContainer.new()
	actions.custom_minimum_size.x = 148
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	body.add_child(actions)
	if not learned:
		var btn := _button(actions, "学习 %d金" % cost, _request.bind(skill_id, 1))
		MuTheme.apply_chrome_button(btn, "primary")
		_show_budget(btn, req_lv, cost)
	elif level < 3:
		var next_lv := level + 1
		var up_cost := ServerRules.skill_upgrade_gold(skill_id, next_lv)
		if up_cost < 0:
			actions.add_child(_label("熟练度升级"))
		else:
			var btn2 := _button(actions, "升至%d · %d金" % [next_lv, up_cost], _request.bind(skill_id, next_lv))
			MuTheme.apply_chrome_button(btn2, "primary")
			_show_budget(btn2, 0, up_cost)
	else:
		var maxed := _label("已满级")
		maxed.add_theme_font_size_override("font_size", MuTheme.FS_SMALL)
		actions.add_child(maxed)
	return row

func _show_budget(btn: Button, req_lv: int, cost: int) -> void:
	var balance := int(GameApp.inventory.gold) - cost
	var gaps := PackedStringArray()
	if GameApp.level < req_lv:
		gaps.append("差%d级" % (req_lv - GameApp.level))
	if balance < 0:
		gaps.append("缺%d金" % -balance)
	btn.disabled = not gaps.is_empty()
	var tip := _label(" · ".join(gaps) if btn.disabled else "支付后余 %d 金" % balance)
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tip.add_theme_font_size_override("font_size", MuTheme.FS_SMALL)
	tip.add_theme_color_override("font_color", MuTheme.TEXT_WARN if btn.disabled else MuTheme.TEXT_OK)
	btn.get_parent().add_child(tip)

func _add_mastery(info: Control, id: int, stats: Dictionary) -> void:
	var rank := int(stats.mastery)
	var next := int(stats.get("nextPractice", 0))
	var progress := "%d/%d 次" % [int(stats.get("practice", 0)), next] if next else "已圆满"
	var effect := "倍率 +"
	var power := "强效 +15%"
	if ServerRules.skill(id).get("aoe", false):
		power = "半径 +1 格"
	elif ServerRules.skill_kind(id) == "dash":
		power = "位移 +1 格"
		effect = "冷却 -"
	elif ServerRules.skill_kind(id) == "buff":
		power = "持续 +15%"
		effect = "持续 +"
	var line := _label("精通 M%d  ·  %s%d%%  ·  %s  |  冷却后可切换" % [rank, effect, rank * 3, progress])
	line.add_theme_font_size_override("font_size", MuTheme.FS_SMALL)
	line.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	info.add_child(line)
	var choices := HBoxContainer.new()
	info.add_child(choices)
	for i in [1, 2]:
		var active: bool = int(stats.get("variant", 0)) == i
		var title := power if i == 1 else "冷却 -20%"
		var button := _button(choices, ("已选 · " if active else "") + title, _request.bind(id, 0, i))
		button.name = "Variant%d_%d" % [id, i]
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		MuTheme.apply_chrome_button(button, "tab_active" if active else "tab")
		button.disabled = active or GameApp.level < ServerRules.skill_req_level(id)

func _request(skill_id: int, level: int, variant := 0) -> void:
	if pending:
		return
	pending = true
	status.text = "处理中…"
	if not GameApp.send_learn_skill(skill_id, level, variant):
		pending = false
		status.text = "未连接服务器"
