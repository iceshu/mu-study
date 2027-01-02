extends Control
class_name QuestUI

const MuTheme = preload("res://scripts/ui/mu_theme.gd")
const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const QuestProgress = preload("res://scripts/ui/quest_progress.gd")
const QuestRewards = preload("res://scripts/ui/quest_rewards.gd")
var _name_label: Label
var _location: Label
var _reward: QuestRewards
var _reward_title: Label
var _chain: Label
var _balance: Label
var _detail_scroll: ScrollContainer
var journal := preload("res://scripts/ui/journal_board.gd").new()
var panel: Control
var rows: VBoxContainer
var detail: Label
var action: Button
var nav_btn: Button
var message: Label
var selected: int = 0
var state: QuestState
var _rows_origin: Vector2i
var _rows_map: String
var _rows_level: int = -1
var _rows_catalog_version: String = ""

func _ready() -> void:
	state = GameApp.quest_state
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
		if (event is InputEventMouseButton or event is InputEventScreenTouch) and event.pressed: queue_free()
	)
	panel = Control.new()
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(panel)
	panel.draw.connect(func() -> void: PanelSkin.draw_window(panel, Rect2(Vector2.ZERO, panel.size)))
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 18)
	panel.add_child(margin)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 8)
	margin.add_child(layout)
	var header := HBoxContainer.new()
	layout.add_child(header)
	var title := _label("任务日志")
	title.add_theme_font_size_override("font_size", MuTheme.FS_H2)
	title.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	header.add_child(title)
	MuTheme.style_title(title)
	var switch := _button(header, "委托与秘闻", _toggle_board)
	PanelSkin.chip(switch, true)
	var close_btn := _button(header, "✕", queue_free)
	PanelSkin.chip(close_btn, false, true)
	var content := HBoxContainer.new()
	content.add_theme_constant_override("separation", 12)
	content.size_flags_vertical = SIZE_EXPAND_FILL
	layout.add_child(content)
	layout.add_child(journal)
	journal.hide()
	journal.depart.connect(queue_free)
	journal.visibility_changed.connect(func():
		content.visible = not journal.visible
		switch.text = "返回日志" if journal.visible else "委托与秘闻"
	)
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.add_child(scroll)
	rows = VBoxContainer.new()
	rows.size_flags_horizontal = SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 5)
	scroll.add_child(rows)
	var right_card := PanelContainer.new()
	right_card.size_flags_horizontal = SIZE_EXPAND_FILL
	right_card.size_flags_stretch_ratio = 1.35
	right_card.add_theme_stylebox_override("panel", MuTheme._flat_box(Color("241e17"), Color("705634"), 1, 5, 14, 10))
	content.add_child(right_card)
	var column := VBoxContainer.new()
	right_card.add_child(column)
	_detail_scroll = ScrollContainer.new()
	_detail_scroll.size_flags_vertical = SIZE_EXPAND_FILL
	_detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(_detail_scroll)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 6)
	_detail_scroll.add_child(right)
	_name_label = _label("")
	_name_label.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	_name_label.add_theme_font_size_override("font_size", MuTheme.FS_H2)
	_name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(_name_label)
	detail = _label("")
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(detail)
	_location = _label("")
	_location.add_theme_font_size_override("font_size", MuTheme.FS_SMALL)
	_location.add_theme_color_override("font_color", MuTheme.TEXT_SUB)
	_location.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(_location)
	_chain = _label("")
	_chain.add_theme_font_size_override("font_size", MuTheme.FS_SMALL)
	_chain.add_theme_color_override("font_color", MuTheme.GOLD_HI)
	_chain.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(_chain)
	_reward_title = _label("交付奖励预览")
	_reward_title.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	right.add_child(_reward_title)
	_reward = QuestRewards.new()
	right.add_child(_reward)
	_balance = _label("")
	_balance.add_theme_font_size_override("font_size", MuTheme.FS_SMALL)
	_balance.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(_balance)
	GameApp.inventory.changed.connect(_update_balance)
	var actions := HBoxContainer.new()
	column.add_child(actions)
	action = _button(actions, "接受", _act)
	action.size_flags_horizontal = SIZE_EXPAND_FILL
	PanelSkin.chip(action, true)
	nav_btn = _button(actions, "前往讨伐", _navigate_accepted)
	nav_btn.size_flags_horizontal = SIZE_EXPAND_FILL
	PanelSkin.chip(nav_btn, true)
	nav_btn.hide()
	message = _label("")
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message.add_theme_color_override("font_color", MuTheme.TEXT_SUB)
	message.add_theme_font_size_override("font_size", MuTheme.FS_SMALL)
	right.add_child(message)
	state.changed.connect(_refresh)
	GameApp.quest_result.connect(_result)
	GameApp.toast.connect(_toast)
	resized.connect(_fit)
	_fit()
	_refresh()

func _toggle_board() -> void:
	journal.visible = not journal.visible
	if journal.visible:
		GameApp.journal_action("info")

func _label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	return label

func _button(parent: Node, text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(48, 44)
	button.pressed.connect(callback)
	parent.add_child(button)
	return button

func _fit() -> void:
	panel.size = Vector2(minf(size.x - 24, 824), minf(size.y - 24, 506))
	panel.position = (size - panel.size) / 2
	panel.queue_redraw()

func open_quest(id: int = 0) -> void:
	selected = state.tracked_id() if id == 0 else id
	_detail_scroll.scroll_vertical = 0
	# Prefetch already built the rows, and state.changed keeps them current.
	# Level/catalog changes can alter offers without a quest-state signal.
	if _rows_origin != GameApp.my_pos or _rows_map != GameApp.map_id or _rows_level != GameApp.level or _rows_catalog_version != ServerRules.version:
		_refresh()
	else:
		_update_detail()

func _available_catalog_quest_ids() -> Array[int]:
	var out: Array[int] = []
	for raw_key in ServerRules.QUESTS.keys():
		var id := int(raw_key)
		if state.available(id, GameApp.level): out.append(id)
	out.sort()
	return out

func _refresh() -> void:
	if not is_inside_tree() or is_queued_for_deletion() or rows == null:
		return
	_rows_origin = GameApp.my_pos
	_rows_map = GameApp.map_id
	_rows_level = GameApp.level
	_rows_catalog_version = ServerRules.version
	for child in rows.get_children():
		rows.remove_child(child)
		child.queue_free()
	var offer_ids: Array = state.npc_quest_ids if not state.npc_quest_ids.is_empty() else _available_catalog_quest_ids()
	var accepted := []
	var ranks := {}
	for id in state.quests:
		if not state.is_finished(id):
			accepted.append(id)
			ranks[id] = state.distance_rank(id)
	accepted.sort_custom(func(a, b): return a < b if ranks[a] == ranks[b] else ranks[a] < ranks[b])
	for category in ["已接受", "可接任务", "已完成"]:
		var heading := _label(category)
		heading.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
		rows.add_child(heading)
		var ids: Array = offer_ids if category == "可接任务" else state.quests.keys()
		if category == "已接受": ids = accepted
		var count := 0
		for raw_id in ids:
			var id := int(raw_id)
			if category == "可接任务" and state.quests.has(id): continue
			if category == "已完成" and not state.is_finished(id): continue
			count += 1
			var button := _button(rows, "", func() -> void: open_quest(id))
			var progress := QuestProgress.new(button, state, id)
			if category != "已完成":
				var preview := _label(state.rewards_text(id).replace("\n", " · "))
				preview.clip_text = true
				preview.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
				preview.add_theme_font_size_override("font_size", MuTheme.FS_SMALL)
				preview.add_theme_color_override("font_color", MuTheme.TEXT_SUB)
				progress.add_child(preview)
				button.custom_minimum_size.y = 62
			button.set_meta("quest_id", id)
		heading.text = "%s  ·  %d" % [category, count]
		if category == "已接受" and count > 1: heading.text += "    同图最近优先"
		if count == 0:
				var empty_hint := "暂无任务" if category == "可接任务" else ("暂无进行中" if category == "已接受" else "暂无已完成")
				var empty := _label(empty_hint)
				empty.add_theme_color_override("font_color", MuTheme.TEXT_MUTED)
				rows.add_child(empty)
	_update_detail()

func _npc_loc(npc_id: int) -> Dictionary:
	return ServerRules.NPC_LOCATIONS.get(npc_id, {})

func _map_cn_name(mid: String) -> String:
	return QuestState.map_label(mid)

func _update_balance() -> void:
	var rewards: Dictionary = state.definition(selected).get("rewards", {})
	var parts := PackedStringArray()
	var inv = GameApp.inventory
	var gold := int(rewards.get("gold", 0))
	if gold > 0:
		parts.append("金币 %d → %d" % [inv.gold, inv.gold + gold])
	var full := false
	if not rewards.get("items", []).is_empty():
		var free := maxi(0, inv.capacity - inv.bag.size())
		full = free == 0
		parts.append("背包已满，留意堆叠空间" if full else "背包空位 %d" % free)
	_balance.text = "    ·    ".join(parts)
	_balance.visible = not state.is_finished(selected) and not parts.is_empty()
	_balance.add_theme_color_override("font_color", Color("ffac82") if full else MuTheme.TEXT_SUB)

func _chain_hint(id: int) -> String:
	var links := PackedStringArray()
	var pass_name := state.travel_reward(id)
	if not pass_name.is_empty():
		links.append(("已解锁：" if state.is_finished(id) else "交付解锁：") + pass_name)
	for next in ServerRules.QUESTS.values():
		if int(next.get("requires", 0)) != id: continue
		var next_id := int(next.id)
		var hint := "交付后续接" if not state.is_finished(id) else "下一环"
		var status := state.status_text(next_id) if state.quests.has(next_id) else "等级 %d" % int(next.minLevel)
		links.append("%s：%s · %s" % [hint, next.name, status])
	if links.is_empty() and int(state.definition(id).get("requires", 0)) > 0:
		return "任务链已完成" if state.is_finished(id) else "任务链最后一环"
	return "\n".join(links)

func _update_detail() -> void:
	for row in rows.get_children():
		if row is Button:
			var id := int(row.get_meta("quest_id"))
			if selected == 0: selected = id
			# Prefetched rows already have their chrome. Rebuild only when its
			# selection or turn-in state changes, not on every panel open.
			var complete := state.complete_reason(id).is_empty()
			var appearance := int(id == selected) + 2 * int(complete)
			if row.get_meta("appearance", -1) == appearance:
				continue
			row.set_meta("appearance", appearance)
			PanelSkin.chip(row, id == selected)
			if complete:
				var face := PanelSkin.face(id == selected)
				face.border_color = MuTheme.GOLD
				face.border_width_left = 4
				row.add_theme_stylebox_override("normal", face)
	var data := state.definition(selected)
	_update_balance()
	_chain.text = "" if data.is_empty() else _chain_hint(selected)
	_chain.visible = not _chain.text.is_empty()
	if data.is_empty():
		_name_label.text = "任务详情"
		_location.text = ""
		_reward_title.hide()
		_reward.hide()
		message.text = ""
		detail.text = "选择任务查看详情"
		action.hide()
		if nav_btn:
			nav_btn.hide()
		return
	var npc_id := int(data.get("npcId", 0))
	var npc_loc := _npc_loc(npc_id)
	var loc_line := ""
	if not npc_loc.is_empty():
		loc_line = "    接取：%s (%d, %d)" % [_map_cn_name(str(npc_loc.get("map", "lorencia"))), int(npc_loc.get("x", 0)), int(npc_loc.get("y", 0))]
	_name_label.text = "%s · %s" % [data.name, state.status_text(selected)]
	detail.text = state.objectives_text(selected)
	_location.text = "等级要求：%d%s" % [int(data.minLevel), loc_line]
	_reward_title.text = "已领取奖励" if state.is_finished(selected) else "交付奖励预览"
	if data.get("autoComplete", false) and not state.is_finished(selected):
		_reward_title.text = "奖励预览 · 达成后自动结算"
	_reward.display(data.get("rewards", {}))
	_reward_title.visible = _reward.visible
	if state.is_finished(selected):
		action.hide()
		nav_btn.hide()
		message.text = ""
		return
	action.show()
	var accepted := state.quests.has(selected)
	if accepted:
		action.text = "完成"
		var reason := state.complete_reason(selected)
		action.disabled = not reason.is_empty()
		message.text = reason
		if state.remote_ready(selected):
			action.text = "原地交付"
			nav_btn.hide()
			return
		if nav_btn:
			var dest := state.destination(selected)
			nav_btn.disabled = dest.is_empty()
			nav_btn.text = "自动寻路 · 交付" if reason.is_empty() else "自动寻路 · 目标"
			if not state.is_finished(selected):
				if dest.is_empty():
					_location.text += "\n暂无寻路坐标"
				else:
					var distance := "%d 格" % roundi(Vector2(GameApp.my_pos - dest.tile).length()) if dest.map == GameApp.map_id else "需换图"
					_location.text += "\n%s：%s (%d, %d) · %s" % ["交付" if reason.is_empty() else "目标", _map_cn_name(dest.map), dest.tile.x, dest.tile.y, distance]
			PanelSkin.chip(nav_btn, not reason.is_empty())
			nav_btn.visible = not state.is_finished(selected)
	elif state.npc_quest_ids.has(selected):
		action.text = "接受"
		var reason := "等级不足" if GameApp.level < int(data.minLevel) else ""
		action.disabled = not reason.is_empty()
		message.text = reason
		if nav_btn:
			nav_btn.hide()
	else:
		var can_nav := not npc_loc.is_empty()
		action.text = "前往接取" if can_nav else "请找任务 NPC"
		action.disabled = not can_nav
		message.text = "点击“前往接取”自动寻路到任务 NPC 处对话接取" if can_nav else "请先与任务 NPC 对话"
		if nav_btn:
			nav_btn.hide()

func _navigate_accepted() -> void:
	var world := get_tree().get_first_node_in_group("movement_authority")
	if world == null or world.get("_adventure") == null:
		message.text = "当前无法自动寻路"
		return
	if world._adventure.navigate_quest(selected):
		queue_free()
		return
	message.text = "当前地图没有可用寻路目标"

func _act() -> void:
	if state.quests.has(selected):
		GameApp.send_quest_complete(selected)
	elif state.npc_quest_ids.has(selected):
		GameApp.send_quest_accept(selected)
	else:
		var data := state.definition(selected)
		var npc_id := int(data.get("npcId", 0))
		var loc := _npc_loc(npc_id)
		var world := get_tree().get_first_node_in_group("movement_authority")
		if world != null and world.get("_adventure") != null and not loc.is_empty():
			var dest := {"map": str(loc.get("map", "")), "tile": Vector2i(int(loc.get("x", 0)), int(loc.get("y", 0))), "npc": npc_id}
			if world._adventure.navigate_to(dest):
				queue_free()
				return
		message.text = "请前往 NPC 处对话接取"

func _result(payload: Dictionary) -> void:
	if not is_instance_valid(message) or is_queued_for_deletion():
		return
	if int(payload.get("questId", 0)) == selected:
		message.text = str(payload.get("msg", ""))

func _toast(text: String) -> void:
	if not is_instance_valid(message) or is_queued_for_deletion():
		return
	message.text = text
