extends Control
## Collapsible HUD chat. World also displays system notices.
const MuTheme = preload("res://scripts/ui/mu_theme.gd")

const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const MAX_VISIBLE := 30
const SEND_BTN_H := 44.0

const ACCENTS := {
	"world": Color("87d4ff"), "party": Color("81ebae"),
	"guild": Color("dbafff"), "system": Color("ffcf69"),
}

signal private_requested
var _expanded := false
var _channel := "world"
var _unread := 0
var _has_mention := false
var _preview := Button.new()
var _preview_channel := ""
var _tabs := {}
var _scope := Label.new()
var _limit := Label.new()
var _drafts := {}
var _quick := Button.new()
var _phrases := GridContainer.new()
var _announcements := Button.new()
# Local metadata follows the capped history, including eviction of unread rows.
var _receipts: Array[Dictionary] = []

var _panel: PanelContainer
var _collapsed_btn: Button
var _badge: Label
var wheel := preload("res://scripts/ui/emote_wheel.gd").new()
var emote_button := Button.new()
var _list: VBoxContainer
var _scroll: ScrollContainer
var _input: LineEdit
var _send: Button
var _body: VBoxContainer
var packets := preload("res://scripts/ui/red_packet.gd").new()
var _gift := Button.new()
var _horn: Button
var _history: HBoxContainer
var _banner := preload("res://scripts/ui/announcement_banner.gd").new()

func _ready() -> void:
	name = "ChatBox"
	# Root ignores empty space; panel/input STOP so hits land above VirtualStick.
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 12
	_build()
	add_child(_banner)
	add_child(packets)
	GameApp.announcement.connect(_banner.enqueue)
	for row in GameApp.chat_messages:
		_receipts.append({"stamp": "", "unread": false})
	_input.text_changed.connect(_update_limit)
	GameApp.chat_changed.connect(_on_chat_changed)
	GameApp.guild_sync.connect(_on_guild_sync)
	_apply_expanded()
	set_channel(_channel)

func _exit_tree() -> void:
	if GameApp.chat_changed.is_connected(_on_chat_changed):
		GameApp.chat_changed.disconnect(_on_chat_changed)
	if GameApp.guild_sync.is_connected(_on_guild_sync):
		GameApp.guild_sync.disconnect(_on_guild_sync)

func _process(_delta: float) -> void:
	_layout()

func _build() -> void:
	var ui_theme := Theme.new()
	MuTheme.apply_widget_theme(ui_theme)
	self.theme = ui_theme

	var box := PanelSkin.strip(6)
	box.bg_color = Color("111419f7")

	_panel = PanelContainer.new()
	_panel.name = "ChatBoxPanel"
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.add_theme_stylebox_override("panel", box)
	add_child(_panel)

	_body = VBoxContainer.new()
	_body.name = "ChatBody"
	_body.add_theme_constant_override("separation", 4)
	_panel.add_child(_body)

	var collapse := Button.new()
	collapse.name = "ChatCollapseBtn"
	collapse.text = "✕"
	collapse.focus_mode = Control.FOCUS_NONE
	collapse.custom_minimum_size = Vector2(48, 44)
	PanelSkin.chip(collapse, false, true)
	collapse.add_theme_font_size_override("font_size", MuTheme.FS_H2)
	collapse.pressed.connect(func() -> void: set_expanded(false))

	var tabs := HBoxContainer.new()
	tabs.name = "ChatTabs"
	tabs.add_theme_constant_override("separation", 4)
	_body.add_child(tabs)
	_history = HBoxContainer.new()
	_history.hide()
	_body.add_child(_history)
	var title := Label.new()
	title.text = "  公告记录  ·  最近 50 条"
	title.add_theme_color_override("font_color", MuTheme.GOLD_HI)
	title.add_theme_font_size_override("font_size", 16)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_history.add_child(title)
	var back := Button.new()
	back.text = "返回聊天"
	PanelSkin.chip(back, true)
	back.pressed.connect(func(): _show_history(false))
	_history.add_child(back)
	tabs.add_child(_make_tab("ChatTabWorld", "世界", "world"))
	tabs.add_child(_make_tab("ChatTabParty", "队伍", "party"))
	tabs.add_child(_make_tab("ChatTabGuild", "战盟", "guild"))
	tabs.add_child(_make_tab("ChatTabSystem", "系统", "system"))
	var whisper := Button.new()
	whisper.name = "ChatTabPrivate"
	whisper.text = "私聊"
	PanelSkin.chip(whisper,true)
	whisper.add_theme_font_size_override("font_size",MuTheme.FS_SMALL)
	whisper.pressed.connect(func():
		set_expanded(false)
		private_requested.emit())
	tabs.add_child(whisper)
	tabs.add_child(collapse)

	var info := HBoxContainer.new()
	info.name = "ChannelInfo"
	_body.add_child(info)
	_scope.size_flags_horizontal = SIZE_EXPAND_FILL
	for label in [_scope, _limit]:
		label.add_theme_font_size_override("font_size", 13)
		info.add_child(label)

	_scroll = ScrollContainer.new()
	_scroll.name = "ChatScroll"
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_body.add_child(_scroll)
	_list = VBoxContainer.new()
	_list.name = "ChatMessageList"
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 1)
	# Wrapping can change the bar range after the list has already resized.
	_scroll.get_v_scroll_bar().changed.connect(_scroll_to_bottom, CONNECT_DEFERRED)
	_scroll.add_child(_list)

	var row := HBoxContainer.new()
	row.name = "ChatInputRow"
	row.mouse_filter = Control.MOUSE_FILTER_STOP
	row.add_theme_constant_override("separation", 6)
	_body.add_child(row)
	_input = LineEdit.new()
	_input.name = "ChatInput"
	_input.placeholder_text = "输入消息…"
	_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_input.custom_minimum_size = Vector2(0, SEND_BTN_H)
	_input.add_theme_font_size_override("font_size", MuTheme.FS_SMALL)
	var inset := MuTheme._flat_box(Color("0b0e13"), Color("564934"), 1, 5, 10, 3)
	_input.add_theme_stylebox_override("normal", inset)
	_input.add_theme_stylebox_override("read_only", inset)
	_input.add_theme_stylebox_override("focus", MuTheme._flat_box(Color("101722"), MuTheme.GOLD))
	_input.add_theme_color_override("font_placeholder_color", MuTheme.TEXT_MUTED)
	_input.max_length = 200
	_input.mouse_filter = Control.MOUSE_FILTER_STOP
	_input.focus_mode = Control.FOCUS_CLICK
	_input.text_submitted.connect(func(_t: String) -> void: _try_send())
	_quick.text = "快捷"
	PanelSkin.chip(_quick)
	_quick.add_theme_font_size_override("font_size", MuTheme.FS_SMALL)
	_quick.pressed.connect(func(): _toggle_phrases(not _phrases.visible))
	row.add_child(_quick)
	_phrases.columns = 2
	_phrases.hide()
	_body.add_child(_phrases)
	_body.move_child(_phrases, row.get_index())
	_announcements.name = "Announcements"
	_announcements.text = "公告"
	PanelSkin.chip(_announcements)
	_announcements.add_theme_font_size_override("font_size", MuTheme.FS_SMALL)
	_announcements.pressed.connect(func(): _show_history(true))
	row.add_child(_announcements)
	_gift.text = "红包"
	PanelSkin.chip(_gift, true)
	_gift.add_theme_font_size_override("font_size", MuTheme.FS_SMALL)
	_gift.pressed.connect(func(): packets.compose(_channel))
	row.add_child(_gift)
	row.add_child(_input)
	_horn = Button.new()
	_horn.name = "Horn"
	_horn.text = "喇叭 ×1"
	_horn.tooltip_text = "立即全服喊话，消耗一个小喇叭"
	PanelSkin.chip(_horn, true)
	_horn.add_theme_font_size_override("font_size", MuTheme.FS_SMALL)
	_horn.pressed.connect(func(): _try_send(true))
	row.add_child(_horn)
	_send = Button.new()
	_send.name = "ChatSendBtn"
	_send.text = "发送"
	_send.focus_mode = Control.FOCUS_NONE
	_send.mouse_filter = Control.MOUSE_FILTER_STOP
	_send.custom_minimum_size = Vector2(52, SEND_BTN_H)
	PanelSkin.chip(_send, true)
	_send.add_theme_font_size_override("font_size", MuTheme.FS_SMALL)
	_send.pressed.connect(_try_send)
	row.add_child(_send)

	_collapsed_btn = Button.new()
	_collapsed_btn.name = "ChatExpandBtn"
	_collapsed_btn.text = "聊天"
	_collapsed_btn.draw.connect(_draw_bubble)
	_collapsed_btn.focus_mode = Control.FOCUS_NONE
	_collapsed_btn.custom_minimum_size = Vector2(88, 44)
	_collapsed_btn.mouse_filter = Control.MOUSE_FILTER_STOP
	_collapsed_btn.add_theme_font_size_override("font_size", MuTheme.FS_SMALL)
	_collapsed_btn.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	for state in ["normal", "hover", "pressed"]:
		var face := _pill_style(state != "normal")
		face.expand_margin_top = -4
		face.expand_margin_bottom = -4
		face.content_margin_left = 22
		_collapsed_btn.add_theme_stylebox_override(state, face)
	_collapsed_btn.pressed.connect(func() -> void: set_expanded(true))
	add_child(_collapsed_btn)
	emote_button.text = "表情"
	emote_button.position = Vector2(92, 0)
	emote_button.size = Vector2(62, 44)
	emote_button.focus_mode = FOCUS_NONE
	PanelSkin.chip(emote_button, true)
	emote_button.pressed.connect(func():
		wheel._select("guild" if _channel == "guild" else "party")
		wheel.visible = not wheel.visible)
	_collapsed_btn.add_child(emote_button)
	wheel.hide()
	add_child(wheel)

	_badge = Label.new()
	_badge.name = "ChatUnreadBadge"
	_badge.visible = false
	_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	MuTheme.apply_tiny_outlined(_badge)
	_badge.add_theme_color_override("font_color", Color(1, 0.96, 0.9))
	var badge_bg := StyleBoxFlat.new()
	badge_bg.bg_color = Color(0.86, 0.16, 0.14, 0.95)
	badge_bg.border_color = MuTheme.GOLD_HI
	badge_bg.set_border_width_all(1)
	badge_bg.set_corner_radius_all(9)
	_badge.add_theme_stylebox_override("normal", badge_bg)
	_collapsed_btn.add_child(_badge)

	_preview.name = "ChatUnreadPreview"
	_preview.focus_mode = FOCUS_NONE
	_preview.clip_text = true
	_preview.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_preview.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_preview.add_theme_font_size_override("font_size", 14)
	_preview.pressed.connect(func():
		if not _preview.visible: return
		set_channel(_preview_channel)
		set_expanded(true))
	add_child(_preview)

func _draw_bubble() -> void:
	var ink := MuTheme.GOLD_HI
	_collapsed_btn.draw_polyline(PackedVector2Array([
		Vector2(13, 15), Vector2(29, 15), Vector2(29, 26), Vector2(21, 26),
		Vector2(16, 30), Vector2(16, 26), Vector2(13, 26), Vector2(13, 15)
	]), ink, 1.5, true)
	for x in [17, 21, 25]:
		_collapsed_btn.draw_circle(Vector2(x, 20.5), 1, ink)

func _pill_style(active: bool) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.24, 0.16, 0.09, 0.95) if active else Color("111419ef")
	s.border_color = MuTheme.GOLD if active else Color("ba904a")
	s.set_border_width_all(1)
	s.set_corner_radius_all(4)
	s.content_margin_left = 6
	s.content_margin_right = 6
	s.content_margin_top = 3
	s.content_margin_bottom = 3
	return s

func _make_tab(node_name: String, label: String, channel: String) -> Button:
	var b := Button.new()
	_tabs[channel] = b
	b.name = node_name
	b.text = label
	b.toggle_mode = true
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(44, 44)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", MuTheme.FS_SMALL)
	var accent: Color = ACCENTS[channel]
	var base := Color("20252d")
	var idle := MuTheme._flat_box(base, Color("373c45"), 1, 4, 4, 2)
	var selected := MuTheme._flat_box(base.lerp(accent, 0.16), accent, 1, 4, 4, 2)
	selected.border_width_bottom = 3
	b.add_theme_stylebox_override("normal", idle)
	b.add_theme_stylebox_override("hover", idle)
	b.add_theme_stylebox_override("pressed", selected)
	b.add_theme_stylebox_override("hover_pressed", selected)
	b.add_theme_color_override("font_color", accent.lerp(Color.WHITE, 0.25))
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", accent)
	b.add_theme_color_override("font_hover_pressed_color", accent)
	var dot := Label.new()
	dot.name = "Alert"
	dot.mouse_filter = MOUSE_FILTER_IGNORE
	dot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dot.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	dot.add_theme_color_override("font_color", Color.WHITE)
	dot.add_theme_font_size_override("font_size", 12)
	dot.add_theme_stylebox_override("normal", MuTheme._flat_box(Color("ae342b"), MuTheme.GOLD_HI, 1, 8, 0, 0))
	b.add_child(dot)
	dot.set_anchors_preset(PRESET_TOP_RIGHT)
	dot.size = Vector2(20, 18)
	dot.position = Vector2(b.size.x - 18, -4)
	b.pressed.connect(func() -> void: set_channel(channel))
	return b

func _update_limit(text: String) -> void:
	var n := GameApp.chat_rune_count(text)
	_limit.text = "%d/%d" % [n, GameApp.CHAT_MAX_RUNES]
	_limit.add_theme_color_override("font_color", MuTheme.TEXT_WARN if n > GameApp.CHAT_MAX_RUNES else MuTheme.TEXT_SUB)

func _toggle_phrases(on: bool) -> void:
	_phrases.visible = on
	var audience := {"world": "全服可见，含系统消息", "party": "仅队友可见", "guild": "仅盟友可见" if _input.editable else "加入战盟后可发言", "system": "只读 · 仅接收通知"}
	var hint: String = audience[_channel]
	if on:
		hint = "点选追加到草稿，不会发送"
	elif _input.editable:
		hint += "  ·  快捷填词"
	_scope.text = "  %s  |  %s" % [_tabs[_channel].text, hint]
	_scope.add_theme_color_override("font_color", ACCENTS[_channel])
	_limit.visible = _input.editable
	_update_limit(_input.text)
	_scroll.visible = not on
	if not on: _refresh_tabs()
	_quick.text = "返回" if on else "快捷"
	_announcements.visible = on or not _input.editable
	_horn.visible = not on and _channel == "world"
	_gift.visible = not on and _input.editable and _channel in ["world", "guild"]
	if not on: return
	for child in _phrases.get_children():
		_phrases.remove_child(child)
		child.queue_free()
	var choices := ["有人一起练级吗？", "谢谢帮忙！", "勇者大陆集合！"]
	if _channel != "world":
		choices = wheel.GUILD_DEFAULTS.duplicate() if _channel == "guild" else wheel.DEFAULTS.duplicate()
		for i in 3:
			if GameApp.quick_phrases[i]: choices[i] = GameApp.quick_phrases[i]
	var extra := {"world": ["求组队刷副本！", "哪里适合练级？", "找个活跃战盟！"],
		"party": ["等我一下！", "先集中打首领！", "我来引怪！"],
		"guild": ["盟友们好！", "需要支援！", "一起做任务吗？"]}
	choices.append_array(extra[_channel])
	for phrase in choices:
		var b := Button.new()
		PanelSkin.chip(b)
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.text = phrase
		b.tooltip_text = phrase
		b.clip_text = true
		b.add_theme_font_size_override("font_size", 14)
		b.pressed.connect(_insert_phrase.bind(phrase))
		_phrases.add_child(b)

func _insert_phrase(phrase: String) -> void:
	if GameApp.chat_rune_count(_input.text + phrase) > GameApp.CHAT_MAX_RUNES:
		GameApp.toast.emit("草稿过长，请先精简")
		return
	_input.text += phrase
	_input.caret_column = _input.text.length()
	_toggle_phrases(false)

func _show_history(on: bool) -> void:
	_history.visible = on
	_toggle_phrases(false)
	_body.get_node("ChannelInfo").visible = not on
	_body.get_node("ChatTabs").visible = not on
	_body.get_node("ChatInputRow").visible = not on
	_rebuild_list()
	_layout()

func set_expanded(on: bool) -> void:
	_expanded = on
	if on:
		_refresh_tabs()
	elif _history.visible:
		_show_history(false)
	else:
		_toggle_phrases(false)
	_apply_expanded()
	_layout()

func handle_outside(event: InputEvent) -> void:
	if wheel.visible and PanelSkin.outside_press(wheel, event) and not emote_button.get_global_rect().has_point(event.position):
		wheel.hide()
	if _expanded and PanelSkin.outside_press(self, event):
		# Keep both HUD panels open regardless of which one was opened first.
		for path in ["../PartyRoster", "../TrackerPartyTab"]:
			var sibling := get_node_or_null(path) as Control
			if sibling and sibling.visible and sibling.get_global_rect().has_point(event.position): return
		set_expanded(false)

func is_expanded() -> bool:
	return _expanded

func set_channel(channel: String) -> void:
	if channel != "world" and channel != "party" and channel != "guild" and channel != "system":
		return
	_drafts[_channel] = _input.text
	_channel = channel
	_input.text = _drafts.get(channel, "")
	_rebuild_list()
	_refresh_send_state()

func _refresh_send_state() -> void:
	var can_send: bool = false
	if _channel == "world" or _channel == "party":
		can_send = true
	elif _channel == "guild":
		can_send = GameApp.guild_id > 0
	if _input:
		_input.editable = can_send
		_input.placeholder_text = "发到" + _tabs[_channel].text if can_send else ("未加入战盟" if _channel == "guild" else "系统频道只读")
		_quick.visible = can_send
		_toggle_phrases(false)
	if _send:
		_send.disabled = not can_send

func _on_guild_sync(_payload: Dictionary) -> void:
	# 入盟/离盟会推 1095：人在战盟 tab 上时即时刷新发送状态，不用重选 tab。
	if _channel == "guild":
		_refresh_send_state()

func current_channel() -> String:
	return _channel

func unread_count() -> int:
	return _unread

func _apply_expanded() -> void:
	if _panel:
		_panel.visible = _expanded
	if _collapsed_btn:
		_collapsed_btn.visible = not _expanded

func _refresh_tabs() -> void:
	var reading := _expanded and not _history.visible and not _phrases.visible
	var counts := {}
	var mentions := {}
	var preview := {}
	_unread = 0
	for i in _receipts.size():
		var receipt := _receipts[i]
		if not receipt.unread: continue
		var msg: Dictionary = GameApp.chat_messages[i]
		var ch := str(msg.channel)
		if reading and _shows(ch):
			receipt.unread = false
			continue
		_unread += 1
		counts[ch] = counts.get(ch, 0) + 1
		# History is oldest first. Prefer the newest mention over ordinary traffic.
		if _mentions_me(msg):
			mentions[ch] = true
			preview = msg
		elif mentions.is_empty():
			preview = msg
	_has_mention = not mentions.is_empty()
	_update_preview(preview)
	for channel in _tabs:
		var btn: Button = _tabs[channel]
		btn.button_pressed = _channel == channel
		var alert := btn.get_node("Alert") as Label
		alert.text = "@" if mentions.has(channel) else str(counts.get(channel, ""))
		alert.visible = not alert.text.is_empty()
	_refresh_badge()

func _update_preview(msg: Dictionary) -> void:
	var channel: String = msg.get("channel", "")
	_preview.visible = not _expanded and _tabs.has(channel)
	if not _preview.visible:
		_preview.text = ""
		return
	var sender := str(msg.get("fromName", ""))
	if not sender.is_empty(): sender += "："
	_preview.text = ("%s  ›  %s%s" % [_tabs[channel].text, sender, msg.text]).replace("\n", " ")
	if channel == _preview_channel: return
	_preview_channel = channel
	var accent: Color = ACCENTS[_preview_channel]
	_preview.add_theme_color_override("font_color", accent)
	for state in ["normal", "hover", "pressed"]:
		var face := _pill_style(state != "normal")
		face.border_color = accent
		face.border_width_left = 4
		_preview.add_theme_stylebox_override(state, face)

func _refresh_badge() -> void:
	if _badge == null:
		return
	var show_badge: bool = (not _expanded) and _unread > 0
	_badge.visible = show_badge
	if show_badge:
		_badge.text = "@" if _has_mention else str(_unread)
		_badge.position = Vector2(_collapsed_btn.size.x - 18, 0)
		_badge.size = Vector2(22, 18)

func _layout() -> void:
	var hud := get_parent()
	var safe := Rect2(Vector2.ZERO, get_viewport_rect().size)
	if hud != null and hud.has_method("_safe_rect"):
		safe = hud._safe_rect()
	if wheel.visible:
		wheel.global_position = safe.get_center() - wheel.size * 0.5
	var short_screen := safe.size.y < 520.0
	var bottom_gap := 120.0 if short_screen else 150.0
	if _expanded:
		# On phones use the gap between tracker and skills, above the dock.
		size = Vector2(316, 201) if short_screen else Vector2(384, 270)
		if _phrases.visible: size.y = 276
		position = safe.position + Vector2(260, 351 - size.y) if short_screen else Vector2(safe.position.x + 272, safe.end.y - size.y - bottom_gap)
		if _history.visible:
			size = Vector2(346, 211) if short_screen else Vector2(490, 320)
			position = safe.get_center() - size * 0.5 + Vector2(0, 28)
		if _panel:
			_panel.position = Vector2.ZERO
			_panel.size = size
		move_to_front()
	else:
		size = _collapsed_btn.custom_minimum_size
		position = safe.position + Vector2(390, 130) if short_screen else Vector2(safe.position.x + 272, safe.end.y - bottom_gap - size.y)
		if _collapsed_btn:
			_collapsed_btn.position = Vector2.ZERO
			_collapsed_btn.size = size
		# Leave the player at screen centre visible below the compact HUD buttons.
		_preview.position = Vector2(-128, safe.get_center().y - position.y + 52) if short_screen else Vector2(0, -48)
		_preview.size = Vector2(264 if short_screen else 316, 44)
		move_to_front()
	if not _banner.current.is_empty():
		_banner.place(safe)
		if hud.has_method("announcement_lane_free"):
			_banner.visible = hud.announcement_lane_free(_banner.get_global_rect())
	_refresh_badge()

func _on_chat_changed() -> void:
	# Size may stay at CHAT_MAX_MESSAGES after overflow; each signal is one new row.
	if GameApp.chat_messages.is_empty():
		_receipts.clear()
		_drafts.clear()
		_input.clear()
		_update_limit("")
		_banner.reset()
	else:
		var latest: Dictionary = GameApp.chat_messages.back()
		var own: bool = GameApp.my_entity_id > 0 and latest.get("fromId", 0) == GameApp.my_entity_id
		_receipts.append({"stamp": Time.get_time_string_from_system().left(5), "unread": not own})
		if _receipts.size() > GameApp.chat_messages.size():
			_receipts.pop_front()
	_refresh_tabs()
	_rebuild_list()

func _shows(ch: String) -> bool:
	return _channel == ch or (_channel == "world" and ch == "system")

func _rebuild_list() -> void:
	if _list == null:
		return
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	if _history.visible:
		for entry in GameApp.announcement_history:
			_list.add_child(_message_line(entry, entry.stamp))
		if GameApp.announcement_history.is_empty():
			var empty := Label.new()
			empty.text = "暂无公告"
			empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			_list.add_child(empty)
		call_deferred("_scroll_to_bottom")
		return
	var msgs: Array = GameApp.chat_messages
	var matched: Array = []
	for i in range(msgs.size()):
		var row = msgs[i]
		if not (row is Dictionary):
			continue
		var m: Dictionary = row
		var ch: String = str(m.get("channel", "world"))
		if not _shows(ch):
			continue
		matched.append(i)
	# Newest last in the scroll list; keep only the tail.
	if matched.size() > MAX_VISIBLE:
		matched = matched.slice(matched.size() - MAX_VISIBLE, matched.size())
	for index in matched:
		var entry: Dictionary = msgs[index]
		if entry.has("packetId"):
			var card := Button.new()
			card.text = "◆  " + str(entry.text).replace(" 发出拼手气红包", " 的红包") + "  ›"
			card.clip_text = true
			card.custom_minimum_size.y = 42
			card.add_theme_font_size_override("font_size", 14)
			card.add_theme_color_override("font_color", MuTheme.GOLD_HI)
			card.add_theme_stylebox_override("normal", MuTheme._flat_box(Color("771f19"), MuTheme.GOLD, 1, 5, 4, 1))
			card.pressed.connect(packets.inspect_packet.bind(entry.packetId))
			_list.add_child(card)
		else:
			_list.add_child(_message_line(entry, _receipts[index].stamp))
	call_deferred("_scroll_to_bottom")

func _mentions_me(msg: Dictionary) -> bool:
	if GameApp.my_name.is_empty() or msg.channel == "system" or msg.get("fromName", "") == GameApp.my_name:
		return false
	var text := str(msg.text)
	var tag := "@" + GameApp.my_name
	var at := text.find(tag)
	while at >= 0:
		var end := at + tag.length()
		if end == text.length() or text[end] in " \t，。！？、：；,.!?:;": return true
		at = text.find(tag, end)
	return false

func _message_line(msg: Dictionary, stamp: String) -> RichTextLabel:
	var line := RichTextLabel.new()
	line.fit_content = true
	line.scroll_active = false
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_font_override("normal_font", MuTheme.body_font())
	line.add_theme_font_size_override("normal_font_size", MuTheme.FS_SMALL)
	line.add_theme_constant_override("line_separation", 0)
	var channel := str(msg.get("channel", "world"))
	var kind := str(msg.get("kind", "system"))
	var banner := kind in ["horn", "gm", "announcement", "event", "drop"]
	var style := MuTheme._flat_box(Color.TRANSPARENT, ACCENTS.system, 0, 2, 6, 0)
	if banner:
		style.bg_color = Color("3b2d19")
		style.border_width_left = 2
	var mentioned := _mentions_me(msg)
	if mentioned:
		style.bg_color = Color("492831")
		style.border_color = Color("ff9876")
		style.border_width_left = 3
	line.add_theme_stylebox_override("normal", style)
	if not stamp.is_empty():
		line.push_font_size(MuTheme.FS_TINY)
		line.push_color(Color("abb1bc"))
		line.add_text(stamp + "  ")
		line.pop()
		line.pop()
	# Only use literal text, never parse markup from a sender or a notice.
	line.push_color(MuTheme.GOLD_HI if banner else ACCENTS[channel])
	if channel == "system":
		line.add_text({"event": "公告", "drop": "掉落", "gm": "GM 公告", "announcement": "公告"}.get(kind, "系统") + "  ")
	else:
		line.add_text(("喇叭  " if kind == "horn" else "") + str(msg.get("fromName", "?")) + "：")
	line.pop()
	line.push_color(_system_color(kind) if channel == "system" else MuTheme.TEXT_MAIN)
	if mentioned: line.push_color(Color("ffcab1"))
	line.add_text(str(msg.get("text", "")))
	if mentioned: line.pop()
	line.pop()
	return line

func _scroll_to_bottom() -> void:
	if _scroll == null:
		return
	var bar := _scroll.get_v_scroll_bar()
	if bar:
		_scroll.scroll_vertical = int(bar.max_value)

func _system_color(kind: String) -> Color:
	match kind:
		"event":
			return MuTheme.TEXT_GOLD
		"drop":
			return MuTheme.EXCELLENT
		_:
			return MuTheme.TEXT_SUB

func _try_send(horn := false) -> void:
	if _channel != "world" and _channel != "party" and _channel != "guild":
		return
	if _input == null:
		return
	var text: String = _input.text
	var prev_ms: int = GameApp._chat_last_sent_ms
	if horn and text.strip_edges().is_empty():
		GameApp.toast.emit("请先输入喇叭内容")
		return
	GameApp.request_chat("horn" if horn else _channel, text)
	# Local accept advances throttle even when offline returns false; clear then.
	if GameApp._chat_last_sent_ms != prev_ms:
		_input.text = ""
		_update_limit("")
