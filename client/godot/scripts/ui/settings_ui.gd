# res://scripts/ui/settings_ui.gd
extends Control
class_name SettingsUI

const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
## Menu settings. Every control reads/writes
## user://settings.cfg through GameApp (or CameraFollow for camera/height_preset).
## Overlay rules follow U1: full-screen shade eats clicks and closes; real ✕ closes.
const MuTheme = preload("res://scripts/ui/mu_theme.gd")
const TABS := ["操作", "画面", "声音", "挂机"]
const QUALITY_LABELS := {"low": "低", "medium": "中", "high": "高"}

var panel: Control
var shade: ColorRect
var scroll: ScrollContainer
var close_button: Button
var reset_button: Button
var tab_buttons: Array[Button] = []
var pages: Array[VBoxContainer] = []
var current_tab := 0
var camera: CameraFollow
## Test hooks: key → control (CheckButton / Button row / HSlider).
var controls: Dictionary = {}

func _init(p_camera: CameraFollow = null) -> void:
	camera = p_camera

func _ready() -> void:
	name = "SettingsUI"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	z_index = 22
	var ui_theme := Theme.new()
	ui_theme.default_font = MuTheme.body_font()
	ui_theme.default_font_size = MuTheme.FS_BODY
	MuTheme.apply_widget_theme(ui_theme)
	theme = ui_theme
	shade = ColorRect.new()
	shade.name = "Shade"
	shade.color = MuTheme.PANEL_SHADE
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(shade)
	shade.gui_input.connect(func(event: InputEvent) -> void:
		if (event is InputEventMouseButton and event.pressed) or (event is InputEventScreenTouch and event.pressed):
			close()
	)
	panel = Control.new()
	panel.name = "Panel"
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(panel)
	panel.draw.connect(func() -> void: PanelSkin.draw_window(panel, Rect2(Vector2.ZERO, panel.size)))
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 8 if side == "top" else 14)
	panel.add_child(margin)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 8)
	margin.add_child(layout)
	var header := HBoxContainer.new()
	layout.add_child(header)
	var title := Label.new()
	title.text = "设置"
	title.add_theme_font_size_override("font_size", MuTheme.FS_H2)
	MuTheme.style_title(title)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	header.add_child(title)
	var save_note := Label.new()
	save_note.text = "更改自动保存"
	save_note.add_theme_font_size_override("font_size", MuTheme.FS_SMALL)
	save_note.add_theme_color_override("font_color", MuTheme.TEXT_MUTED)
	header.add_child(save_note)
	header.add_theme_constant_override("separation", 14)
	close_button = Button.new()
	close_button.name = "CloseButton"
	close_button.text = "✕"
	PanelSkin.chip(close_button, false, true)
	close_button.pressed.connect(close)
	header.add_child(close_button)
	reset_button = Button.new()
	reset_button.name = "ResetButton"
	reset_button.text = "恢复默认"
	reset_button.focus_mode = Control.FOCUS_NONE
	PanelSkin.chip(reset_button, false, true)
	reset_button.pressed.connect(_confirm_reset)
	header.add_child(reset_button)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	layout.add_child(tabs)
	for i in range(TABS.size()):
		var tb := Button.new()
		tb.name = "Tab_%d" % i
		tb.text = TABS[i]
		tb.focus_mode = Control.FOCUS_NONE
		tb.custom_minimum_size = Vector2(88, 44)
		tb.size_flags_horizontal = SIZE_EXPAND_FILL
		tb.pressed.connect(show_tab.bind(i))
		tabs.add_child(tb)
		tab_buttons.append(tb)
	scroll = ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	layout.add_child(scroll)
	var stack := VBoxContainer.new()
	stack.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.add_child(stack)
	for i in range(TABS.size()):
		var page := VBoxContainer.new()
		page.name = "Page_%d" % i
		page.size_flags_horizontal = SIZE_EXPAND_FILL
		page.add_theme_constant_override("separation", 5)
		stack.add_child(page)
		pages.append(page)
	_build_control_page(pages[0])
	_build_graphics_page(pages[1])
	_build_audio_page(pages[2])
	_build_auto_page(pages[3])
	_apply_font()
	show_tab(0)
	resized.connect(_fit)
	GameApp.skill_pad_layout_changed.connect(_fit)
	stack.minimum_size_changed.connect(_fit)
	_fit()

func close() -> void:
	if is_queued_for_deletion():
		return
	queue_free()

func _confirm_reset() -> void:
	var dialog := ConfirmationDialog.new()
	dialog.title = "恢复设置默认值"
	dialog.dialog_text = "将恢复画面、声音、操作和挂机设置的默认值。此操作会立即生效，角色和服务器数据不受影响。"
	dialog.ok_button_text = "恢复默认"
	dialog.cancel_button_text = "取消"
	dialog.confirmed.connect(func() -> void:
		GameApp.reset_settings_to_defaults()
		GameApp.toast.emit("设置已恢复默认值")
		close())
	add_child(dialog)
	dialog.popup_centered(Vector2i(460, 190))

func show_tab(index: int) -> void:
	current_tab = clampi(index, 0, TABS.size() - 1)
	if current_tab == 3:
		_refresh_spot()
	for i in range(pages.size()):
		pages[i].visible = (i == current_tab)
		_style_option(tab_buttons[i], i == current_tab)
	scroll.scroll_vertical = 0

func _fit() -> void:
	# Keep tabs stationary; let the lower edge follow the current page.
	var available := minf(size.y - 16, 530)
	var chrome := 8 + 44 + 8 + 44 + 8 + 14 # margins, header, tabs and gaps
	var height := pages[current_tab].get_combined_minimum_size().y + chrome
	var right := size.x - 12.0
	var hud := get_parent()
	if hud and hud.has_method("_skill_cluster_rect"):
		var skills: Rect2 = hud._skill_cluster_rect(size)
		right = minf(right, maxf(skills.position.x - 10, 424))
	var width := minf(564, right - 12)
	panel.size = Vector2(width, minf(height, available))
	panel.position = Vector2(minf((size.x - width) / 2, right - width), (size.y - available) / 2).floor()
	panel.queue_redraw()

# ---------------------------------------------------------------- pages
func _build_control_page(page: VBoxContainer) -> void:
	_section(page, "战斗与拾取")
	_toggle(page, "boss_reminders", "Boss 刷新提醒（显示可订阅的刷新提示）", GameApp.boss_reminders, GameApp.set_boss_reminders)
	_toggle(page, "recycle_include_blue", "一键回收包含蓝装（+7 以上）", GameApp.recycle_include_blue, GameApp.set_recycle_include_blue)
	_toggle(page, "auto_pickup", "自动拾取（战斗后自动收取掉落）", GameApp.auto_pickup_enabled, _set_pickup)
	_choice(page, "attack_priority", "攻击优先", ["怪物优先", "玩家优先"], 1 if GameApp.attack_players_first else 0,
		func(i: int) -> void: GameApp.set_attack_priority(i == 1))
	_choice(page, "target_rule", "选敌规则", ["最近优先", "血量最低"], 1 if GameApp.target_lowest_hp_first else 0,
		func(i: int) -> void: GameApp.set_target_lowest_hp_first(i == 1))
	_toggle(page, "haptics", "受击震动（手机触感反馈）", GameApp.haptics_enabled, _set_haptics)
	_section(page, "镜头与技能盘")
	var labels: Array = []
	for preset in CameraFollow.HEIGHT_PRESETS:
		labels.append(str(preset["label"]))
	var cam_index := camera.height_preset_index if is_instance_valid(camera) else _saved_camera_preset()
	var cam_row := _choice(page, "camera_height", "镜头高度", labels, cam_index, _set_camera_preset)
	if is_instance_valid(camera):
		camera.height_preset_changed.connect(func(i: int) -> void:
			if is_instance_valid(cam_row):
				_select_choice(cam_row, i))
	var scales: Array = GameApp.SKILL_PAD_SCALE_CHOICES
	_choice(page, "skill_pad_scale", "技能盘缩放",
		scales.map(func(v: float) -> String: return "%d%%" % int(round(float(v) * 100.0))),
		maxi(0, scales.find(GameApp.skill_pad_scale)),
		func(i: int) -> void: GameApp.set_skill_pad_scale(float(scales[i])))
	var offsets: Array = GameApp.SKILL_PAD_OFFSET_CHOICES
	_choice(page, "skill_pad_offset", "技能盘偏移", ["左", "中", "右"],
		maxi(0, offsets.find(GameApp.skill_pad_offset)),
		func(i: int) -> void: GameApp.set_skill_pad_offset(int(offsets[i])))
	var button_scales: Array = GameApp.TOUCH_BUTTON_SCALE_CHOICES
	_choice(page, "touch_button_scale", "触控按钮大小",
		button_scales.map(func(v: float) -> String: return "%d%%" % int(round(float(v) * 100.0))),
		maxi(0, button_scales.find(GameApp.touch_button_scale)),
		func(i: int) -> void: GameApp.set_touch_button_scale(float(button_scales[i])))

func _build_graphics_page(page: VBoxContainer) -> void:
	_choice(page, "font_percent", "阅读字号（设置/对话/名称文字）", ["标准", "大", "特大"], GameApp.FONT_CHOICES.find(GameApp.font_percent),
		func(i: int):
			GameApp.set_font_percent(GameApp.FONT_CHOICES[i])
			_apply_font())
	_toggle(page, "rarity_markers", "色弱辅助（显示品质文字标记）", GameApp.rarity_markers, GameApp.set_rarity_markers)
	_toggle(page, "battery_saver", "省电（低画质 / 30 FPS）", GameApp.battery_saver, _set_saver)
	var fps_choices: Array = GameApp.MAX_FPS_CHOICES
	_choice(page, "max_fps", "帧率上限", fps_choices.map(func(v: int) -> String: return str(v)),
		maxi(0, fps_choices.find(GameApp.max_fps)),
		func(i: int) -> void: GameApp.set_max_fps(int(fps_choices[i])))
	var levels: Array = GameApp.QUALITY_LEVELS
	_choice(page, "quality", "画质", levels.map(func(q: String) -> String: return str(QUALITY_LABELS[q])),
		maxi(0, levels.find(GameApp.graphics_quality)),
		func(i: int) -> void: GameApp.set_graphics_quality(str(levels[i])))
	_toggle(page, "show_fps", "FPS / PING", GameApp.show_fps, _set_show_fps)
	_hint(page, "字号适用于设置、对话、头顶名称和掉落。\n品质标记：普 · 普通　强 · 强化　卓 · 卓越。")
	_hint(page, "低：关闭阴影与特效。中：阴影与辉光。高：增加环境光遮蔽。关闭省电后恢复原画质与帧率。")
	_sync_performance()

func _apply_font() -> void:
	var px := GameApp.reading_size(MuTheme.FS_BODY)
	theme.default_font_size = px
	for kind in ["Label", "CheckButton", "Button"]:
		theme.set_font_size("font_size", kind, px)

func _set_saver(enabled: bool) -> void:
	GameApp.set_battery_saver(enabled)
	_sync_performance()

func _sync_performance() -> void:
	for key in ["max_fps", "quality"]:
		controls[key].get_parent().visible = not GameApp.battery_saver

func _build_audio_page(page: VBoxContainer) -> void:
	_section(page, "音量")
	_slider(page, "music", "背景音乐（场景与战斗音乐）", GameApp.music_volume, GameApp.set_music_volume)
	_slider(page, "sfx", "音效（技能、掉落与提示音）", GameApp.sfx_volume, GameApp.set_sfx_volume)
	_hint(page, "将音量调至 0% 即可单独静音。")

const POTIONS := [[30, 20], [50, 40], [75, 60]]
var spot := {}
var route := Button.new()
var summary := Label.new()

func _refresh_spot() -> void:
	var world := get_tree().get_first_node_in_group("movement_authority")
	var power := int(GameApp.latest_attrs.get("power", 0))
	spot = world._adventure.recommended_spot(GameApp.level, power) if world and world.get("_adventure") else {}
	route.disabled = spot.is_empty()
	route.text = "本图暂无推荐点" if spot.is_empty() else "%s  %s %s   ·   前往挂机" % ["谨慎挑战" if spot.risk else "本图推荐", spot.monster, spot.tile]
	var radius_hint := "%d 格内索敌" % GameApp.auto_radius
	summary.text = "Lv.%d · 战力 %s · %s · %s\n半径越大越易出安全区。再点挂机或推摇杆停挂。" % [GameApp.level, str(power) if power else "未知", radius_hint, "点挂机开启" if spot.is_empty() else "到达后自动挂机"]
	_sync_potions()
	_sync_loot()

func _go_hunt() -> void:
	var world := get_tree().get_first_node_in_group("movement_authority")
	if world and world._adventure.navigate_to(spot):
		close()
	else:
		GameApp.toast.emit("当前无法前往挂机点")

func _sync_potions() -> void:
	var pair := [int(controls.auto_hp_pct.value), int(controls.auto_mp_pct.value)]
	var preset := POTIONS.find(pair)
	_select_choice(controls.potions, preset)
	var hp := ceili(GameApp.max_hp * GameApp.auto_hp_pct)
	var mp := ceili(GameApp.max_mp * GameApp.auto_mp_pct)
	var red := 0
	var blue := 0
	for item in GameApp.inventory.bag.values():
		match int(item.get("tplId", 0)):
			101: red += int(item.get("count", 0))
			102: blue += int(item.get("count", 0))
	var name_text: String = "自定义" if preset < 0 else controls.potions.get_child(preset).text
	potion_note.text = "%s  ·  HP < %s（红药剩 %d）  |  MP < %s（蓝药剩 %d）" % [name_text, str(hp) if hp > 0 else "—", red, str(mp) if mp > 0 else "—", blue]
	var warning := "低血且无红药会停挂。" if red else "红药已空，低血将停挂！"
	if not blue:
		warning += "蓝药已空。"
	potion_hint.text = "每秒最多用一瓶，红药优先。" + warning
	potion_hint.add_theme_color_override("font_color", Color("f09d89") if not red or not blue else MuTheme.TEXT_MUTED)

var potion_note := Label.new()
var potion_hint := Label.new()
var loot_note := Label.new()
var auto_groups: Array[VBoxContainer] = []

func _set_pickup(enabled: bool) -> void:
	GameApp.set_auto_pickup(enabled)
	for key in ["auto_pickup", "pickup_master"]:
		controls[key].set_pressed_no_signal(enabled)
		controls[key].text = "开" if enabled else "关"
	_sync_loot()

func _sync_loot() -> void:
	for button in controls.afk_loot.get_children():
		button.disabled = not GameApp.auto_pickup_enabled
	if not GameApp.auto_pickup_enabled:
		loot_note.text = "总开关已关，挂机与手动战斗均不自动拾取。"
	else:
		loot_note.text = ["按定向页的角色规则自动拾取。", "只跳过普通白装，仍拾取药水、宝石和翅膀。", "仅挂机时停止自动拾取，手动战斗仍自动拾取。"][GameApp.afk_loot]

func _show_auto_group(index: int) -> void:
	for i in auto_groups.size():
		auto_groups[i].visible = i == index
	scroll.scroll_vertical = 0

func _build_auto_page(page: VBoxContainer) -> void:
	_choice(page, "auto_group", "挂机规则", ["战斗", "用药", "拾取", "定向"], 0, _show_auto_group)
	for i in 4:
		var group := VBoxContainer.new()
		group.add_theme_constant_override("separation", 2)
		page.add_child(group)
		auto_groups.append(group)
	_show_auto_group(0)
	auto_groups[3].add_child(preload("res://scripts/ui/loot_focus.gd").new())
	var battle := auto_groups[0]
	var potions := auto_groups[1]
	var loot := auto_groups[2]
	summary.size_flags_horizontal = SIZE_EXPAND_FILL
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	summary.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	summary.add_theme_font_size_override("font_size", MuTheme.FS_SMALL)
	PanelSkin.chip(route, true)
	route.pressed.connect(_go_hunt)
	battle.add_child(route)
	var radii: Array = GameApp.AUTO_RADIUS_CHOICES
	_value_slider(battle, "auto_radius", "索敌半径", GameApp.auto_radius, GameApp.set_auto_radius, radii.front(), radii.back(), 1, "格")
	controls.auto_radius.value_changed.connect(func(_v): _refresh_spot())
	_toggle(battle, "auto_use_skills", "技能轮转（关则普攻）", GameApp.auto_use_skills, GameApp.set_auto_use_skills)
	_choice(potions, "potions", "用药方案", ["节省", "均衡", "保命"], -1, func(i: int):
		controls.auto_hp_pct.value = POTIONS[i][0]
		controls.auto_mp_pct.value = POTIONS[i][1])
	_pct_slider(potions, "auto_hp_pct", "红药 · HP 低于", GameApp.auto_hp_pct, GameApp.set_auto_hp_pct)
	_pct_slider(potions, "auto_mp_pct", "蓝药 · MP 低于", GameApp.auto_mp_pct, GameApp.set_auto_mp_pct)
	for slider in [controls.auto_hp_pct, controls.auto_mp_pct]:
		slider.value_changed.connect(func(_v): _sync_potions())
	potion_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	potion_note.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	potions.add_child(potion_note)
	potion_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	potions.add_child(potion_hint)
	for label in [potion_note, potion_hint]:
		label.add_theme_font_size_override("font_size", MuTheme.FS_SMALL)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	GameApp.inventory.changed.connect(_sync_potions)
	GameApp.attr_sync.connect(func(_attrs): _sync_potions())
	_sync_potions()
	_toggle(loot, "pickup_master", "自动拾取总开关", GameApp.auto_pickup_enabled, _set_pickup)
	_choice(loot, "afk_loot", "挂机过滤", ["全部", "跳过白装", "不拾取"], GameApp.afk_loot, func(i: int):
		GameApp.set_afk_loot(i)
		_sync_loot())
	loot_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	loot_note.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	loot.add_child(loot_note)
	_hint(loot, "白装：未强化、无幸运、非卓越的普通装备，翅膀除外。挂机收益报告会按分钟显示经验、金币和击杀效率。")
	_sync_loot()
	var footer := HBoxContainer.new()
	battle.add_child(footer)
	footer.add_child(summary)
	var history := Button.new()
	history.text = "收益记录"
	PanelSkin.chip(history, true)
	history.pressed.connect(GameApp.request_afk.bind("history"))
	footer.add_child(history)

# ---------------------------------------------------------------- actions
func _set_camera_preset(index: int) -> void:
	if is_instance_valid(camera):
		camera.apply_height_preset(index)
	else:
		GameApp.save_setting("camera", "height_preset", index)

func _saved_camera_preset() -> int:
	var config := ConfigFile.new()
	if config.load(GameApp.SETTINGS_PATH) != OK:
		return 1
	return clampi(int(config.get_value("camera", "height_preset", 1)), 0, CameraFollow.HEIGHT_PRESETS.size() - 1)

func _set_haptics(enabled: bool) -> void:
	GameApp.set_haptics_enabled(enabled)
	var world := get_tree().get_first_node_in_group("movement_authority") if is_inside_tree() else null
	if world != null and is_instance_valid(world.get("_game_feel")):
		world._game_feel.haptics_enabled = enabled

func _set_show_fps(enabled: bool) -> void:
	GameApp.set_show_fps(enabled)
	var hud := get_parent()
	if hud != null and hud.has_method("_sync_panel_chrome_visibility"):
		hud._sync_panel_chrome_visibility()

# ---------------------------------------------------------------- widgets
func _section(page: VBoxContainer, text: String) -> void:
	var heading := HBoxContainer.new()
	heading.add_theme_constant_override("separation", 10)
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", MuTheme.FS_SMALL)
	label.add_theme_color_override("font_color", MuTheme.TEXT_SUB)
	heading.add_child(label)
	var rule := ColorRect.new()
	rule.color = Color("72552e")
	rule.custom_minimum_size.y = 1
	rule.size_flags_horizontal = SIZE_EXPAND_FILL
	rule.size_flags_vertical = SIZE_SHRINK_CENTER
	heading.add_child(rule)
	page.add_child(heading)

func _hint(page: VBoxContainer, text: String) -> void:
	var hint := Label.new()
	hint.text = text
	hint.add_theme_color_override("font_color", MuTheme.TEXT_MUTED)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(hint)

func _row(page: VBoxContainer, text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = 44 if page == pages[3] or page in auto_groups else 50
	row.add_theme_constant_override("separation", 8)
	page.add_child(row)
	var label := Label.new()
	label.text = text
	label.custom_minimum_size.x = 146
	label.size_flags_horizontal = SIZE_SHRINK_BEGIN
	label.add_theme_color_override("font_color", MuTheme.TEXT_MAIN)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(label)
	return row

func _toggle(page: VBoxContainer, key: String, text: String, value: bool, setter: Callable) -> CheckButton:
	var row := _row(page, text)
	var cb := CheckButton.new()
	cb.name = "Toggle_" + key
	cb.focus_mode = Control.FOCUS_NONE
	cb.button_pressed = value
	cb.text = "开" if value else "关"
	cb.custom_minimum_size = Vector2(96, 44)
	cb.size_flags_horizontal = SIZE_EXPAND | SIZE_SHRINK_END
	cb.alignment = HORIZONTAL_ALIGNMENT_CENTER
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		var on: bool = state.contains("pressed")
		cb.add_theme_stylebox_override(state, PanelSkin.face(on))
		var color := MuTheme.TEXT_GOLD if on else MuTheme.TEXT_MUTED
		cb.add_theme_color_override("font_color" if state == "normal" else "font_%s_color" % state, color)
	cb.toggled.connect(func(on: bool) -> void:
		cb.text = "开" if on else "关"
		setter.call(on))
	row.add_child(cb)
	controls[key] = cb
	return cb

## Segmented choice: one 44px button per option; the active one is highlighted.
func _choice(page: VBoxContainer, key: String, text: String, options: Array, selected: int, setter: Callable) -> HBoxContainer:
	var row := _row(page, text)
	var group := HBoxContainer.new()
	group.name = "Choice_" + key
	group.size_flags_horizontal = SIZE_EXPAND_FILL
	group.add_theme_constant_override("separation", 6)
	row.add_child(group)
	for i in range(options.size()):
		var b := Button.new()
		b.text = str(options[i])
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(64, 44)
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.pressed.connect(func() -> void:
			_select_choice(group, i)
			setter.call(i))
		group.add_child(b)
	_select_choice(group, selected)
	controls[key] = group
	return group

func _select_choice(group: HBoxContainer, index: int) -> void:
	group.set_meta("selected", index)
	var buttons := group.get_children()
	for i in range(buttons.size()):
		_style_option(buttons[i], i == index)

func _style_option(button: Button, selected: bool) -> void:
	PanelSkin.chip(button, selected)
	if selected:
		var brass := MuTheme._flat_box(Color("dbad59"), MuTheme.GOLD_HI, 1, 5, 6, 3)
		for state in ["normal", "hover", "pressed"]:
			button.add_theme_stylebox_override(state, brass)
		button.add_theme_color_override("font_color", Color("21170c"))
		button.add_theme_color_override("font_hover_color", Color("21170c"))
		button.add_theme_color_override("font_pressed_color", Color("21170c"))

func _slider(page: VBoxContainer, key: String, text: String, value: float, setter: Callable) -> HSlider:
	return _pct_slider(page, key, text, value, setter, 0, 100)

## Threshold percent (10–90) for auto potion triggers.
func _pct_slider(page: VBoxContainer, key: String, text: String, value: float, setter: Callable, low := 10, high := 90) -> HSlider:
	return _value_slider(page, key, text, roundi(value * 100), func(v: int) -> void: setter.call(v / 100.0), low, high, 5, "%")

func _value_slider(page: VBoxContainer, key: String, text: String, value: int, setter: Callable, low: int, high: int, step: int, unit: String) -> HSlider:
	var row := _row(page, text)
	var slider := HSlider.new()
	slider.name = "Slider_" + key
	slider.min_value = low
	slider.max_value = high
	var track := MuTheme._flat_box(Color("100e0c"), Color("72552e"), 1, 5, 0, 5)
	var fill := MuTheme._flat_box(Color("dca34a"), Color("ffe299"), 1, 5, 0, 5)
	slider.self_modulate = Color("ffe3a2")
	slider.add_theme_stylebox_override("slider", track)
	slider.add_theme_stylebox_override("grabber_area", fill)
	slider.add_theme_stylebox_override("grabber_area_highlight", fill)
	slider.step = step
	slider.value = value
	slider.custom_minimum_size = Vector2(160, 44)
	slider.size_flags_horizontal = SIZE_EXPAND_FILL
	slider.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(slider)
	var pct := Label.new()
	pct.add_theme_stylebox_override("normal", MuTheme._flat_box(Color("100e0c"), Color("72552e"), 1, 4, 4, 4))
	pct.size_flags_vertical = SIZE_SHRINK_CENTER
	pct.custom_minimum_size.x = 62
	pct.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	pct.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pct.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	pct.text = str(int(slider.value)) + unit
	row.add_child(pct)
	slider.value_changed.connect(func(v: float) -> void:
		pct.text = str(int(v)) + unit
		setter.call(int(v)))
	controls[key] = slider
	return slider

## Test helper: press option `index` of a choice row.
func press_choice(key: String, index: int) -> void:
	var group := controls.get(key) as HBoxContainer
	if group != null and index >= 0 and index < group.get_child_count():
		(group.get_child(index) as Button).pressed.emit()
