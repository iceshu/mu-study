extends Control
class_name GuildUI

## Guild panel (G11): create / members / invite / leave / transfer / guild chat.
## Chat uses the same 1013/1014 protocol with channel="guild".
const MuTheme = preload("res://scripts/ui/mu_theme.gd")

const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const Row = preload("res://scripts/ui/social_row.gd")

var panel: Control
var status: Label
var tabs: HBoxContainer
var body: Control
var create_box: VBoxContainer
var members_box: VBoxContainer
var chat_box: VBoxContainer
var compact_chat: Button
var donate_box: HBoxContainer
var daily := preload("res://scripts/ui/guild_daily.gd").new()
var activity := Label.new()
var donating := false
var wallet := -1
var supplies := preload("res://scripts/ui/guild_supply.gd").new()
var ops := preload("res://scripts/ui/guild_ops.gd").new()
var ops_button: Button
var auction := preload("res://scripts/ui/guild_auction.gd").new()
var season := preload("res://scripts/ui/guild_season.gd").new()
var feast := preload("res://scripts/ui/guild_feast.gd").new()
var expedition := preload("res://scripts/ui/guild_map.gd").new()
var raid := preload("res://scripts/ui/guild_raid.gd").new()
var pin := preload("res://scripts/ui/guild_pin.gd").new()
var snapshot: Dictionary = {}
var offers: VBoxContainer
var ranking: VBoxContainer
var name_edit: LineEdit
var invite_edit: LineEdit
var recruit_button: Button
var chat_log: VBoxContainer
var chat_input: LineEdit
var member_rows: VBoxContainer
var pending: bool = false
var guild_id: int = 0
var guild_name: String = ""
var leader_id: int = 0
var members: Array = []
var _tab: String = "members"

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	z_index = 22
	var ui_theme := Theme.new()
	MuTheme.apply_widget_theme(ui_theme)
	ui_theme.set_stylebox("normal", "LineEdit", PanelSkin.face(false))
	ui_theme.set_stylebox("focus", "LineEdit", PanelSkin.face(true))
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
	panel.draw.connect(func() -> void: PanelSkin.draw_window(panel, Rect2(Vector2.ZERO, panel.size)))
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 18)
	panel.add_child(margin)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 6)
	margin.add_child(layout)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	layout.add_child(header)
	var title := _label("战盟")
	title.add_theme_font_size_override("font_size", MuTheme.FS_H2)
	MuTheme.style_title(title)
	header.add_child(title)
	status = _label("加载中…")
	status.autowrap_mode = TextServer.AUTOWRAP_OFF
	status.clip_text = true
	status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	status.size_flags_horizontal = SIZE_EXPAND_FILL
	status.add_theme_color_override("font_color", MuTheme.TEXT_SUB)
	header.add_child(status)
	ops_button = _button(header, "盟务", _show_tab.bind("ops"))
	ops_button.hide()
	compact_chat = _button(header, "聊天", _show_tab.bind("chat"))
	compact_chat.hide()
	_button(header, "攻城战", func():
		queue_free()
		GameApp.open_war.emit()
	)
	var ref_btn := _button(header, "刷新", _request)
	ref_btn.custom_minimum_size.x = 76
	var close_btn := _button(header, "✕", queue_free)
	MuTheme.apply_close_button(close_btn)
	tabs = HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 3)
	var strip := ScrollContainer.new()
	strip.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	strip.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	strip.custom_minimum_size.y = 44
	layout.add_child(strip)
	tabs.size_flags_horizontal = SIZE_EXPAND_FILL
	strip.add_child(tabs)
	for pair in [["日常", "daily"], ["成员", "members"], ["公告", "pin"], ["聊天", "chat"], ["建盟", "create"], ["捐献", "donate"], ["商店", "shop"], ["科技", "skills"], ["联盟", "pact"], ["仓库", "warehouse"], ["远征", "raid"], ["战图", "map"], ["拍卖", "auction"], ["宴会", "feast"], ["赛季", "season"]]:
		var tb := _button(tabs, pair[0], func() -> void: _show_tab(pair[1]))
		tb.custom_minimum_size.x = 44
		tb.add_theme_font_size_override("font_size", 15)
		tb.name = pair[1]
		tb.size_flags_horizontal = SIZE_EXPAND_FILL
	body = Control.new()
	body.size_flags_vertical = SIZE_EXPAND_FILL
	layout.add_child(body)
	body.add_child(daily)
	daily.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	daily.navigate.connect(_daily_action)
	daily.donate.connect(_donate)
	_build_create()
	_build_members()
	_build_chat()
	donate_box = HBoxContainer.new()
	donate_box.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	donate_box.add_theme_constant_override("separation", 16)
	body.add_child(donate_box)
	offers = _scroll_column(1.65)
	offers.add_theme_constant_override("separation", 2)
	ranking = _scroll_column(1.0)
	body.add_child(pin)
	pin.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	pin.request.connect(_pin_request)
	pin.unread_changed.connect(func(unread: bool):
		tabs.get_node("pin").text = "公告·" if unread else "公告"
	)
	body.add_child(ops)
	ops.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	ops.request.connect(func(payload: Dictionary):
		if not GameApp.send_guild_op(payload):
			status.text = "未连接服务器"
	)
	body.add_child(auction)
	auction.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	auction.request.connect(func(lot: int, price: int):
		if not GameApp.send_guild_bid(guild_id, lot, price):
			status.text = "未连接服务器"
	)
	body.add_child(season)
	season.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	body.add_child(feast)
	feast.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	feast.request.connect(func(day: String, action: String):
		if not GameApp.send_guild_feast(guild_id, day, action):
			status.text = "未连接服务器"
	)
	body.add_child(expedition)
	expedition.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	expedition.request.connect(func(day: String, node: int, attempt: int):
		if not GameApp.send_guild_capture(guild_id, day, node, attempt):
			status.text = "未连接服务器"
	)
	body.add_child(raid)
	raid.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	raid.request.connect(func(day: String, hit: int):
		if not GameApp.send_guild_raid(guild_id, day, hit):
			status.text = "未连接服务器"
	)
	body.add_child(supplies)
	supplies.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	supplies.request.connect(func(action: String, id: int):
		if not GameApp.send_guild_shop(guild_id, action, id):
			status.text = "未连接服务器"
	)
	_render_donate({})
	GameApp.inventory.changed.connect(_wallet_changed)
	GameApp.guild_sync.connect(_on_guild_sync)
	GameApp.guild_result.connect(_on_guild_result)
	GameApp.chat_msg.connect(_on_chat_msg)
	resized.connect(_fit)
	_fit()
	tabs.get_node("season").hide()
	tabs.get_node("feast").hide()
	_show_tab("members")
	_request()

func _label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label

func _button(parent: Node, text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(48, 44)
	PanelSkin.chip(button, text in ["邀请", "创建", "发送"], text in ["退出", "解散"])
	button.pressed.connect(callback)
	parent.add_child(button)
	return button

func _fit() -> void:
	# Leave the short landscape HUD's right-hand skill fan unobstructed.
	var available := size.x
	if size.y < 520 and size.x >= 800:
		available -= 252
	panel.size = Vector2(minf(available - 24, 720), minf(size.y - 24, 560))
	tabs.add_theme_constant_override("separation", 0 if panel.size.x < 620 else 3)
	var compact := panel.size.x < 620
	for tab in tabs.get_children():
		tab.custom_minimum_size.x = 40 if compact and tabs.get_node("pact").visible else 44
	compact_chat.visible = guild_id > 0 and compact and (tabs.get_node("season").visible or tabs.get_node("pact").visible)
	tabs.get_node("chat").visible = guild_id > 0 and not compact_chat.visible
	PanelSkin.chip(compact_chat, _tab == "chat")
	panel.position = (Vector2(available, size.y) - panel.size) / 2
	panel.queue_redraw()

func _build_create() -> void:
	create_box = VBoxContainer.new()
	create_box.visible = false
	create_box.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	body.add_child(create_box)
	create_box.add_child(_label("创建战盟（需达到配置等级并支付建盟金币）"))
	name_edit = LineEdit.new()
	name_edit.placeholder_text = "战盟名称（2–12 字）"
	name_edit.custom_minimum_size.y = 40
	create_box.add_child(name_edit)
	_button(create_box, "创建", _create)

func _build_members() -> void:
	members_box = VBoxContainer.new()
	members_box.visible = false
	members_box.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	body.add_child(members_box)
	var actions := HBoxContainer.new()
	members_box.add_child(actions)
	invite_edit = LineEdit.new()
	invite_edit.placeholder_text = "附近玩家实体 ID"
	invite_edit.size_flags_horizontal = SIZE_EXPAND_FILL
	actions.add_child(invite_edit)
	recruit_button = _button(actions, "招募", _toggle_recruit)
	recruit_button.hide()
	_button(actions, "邀请", _invite).custom_minimum_size.x = 72
	_button(actions, "退出", _leave).custom_minimum_size.x = 72
	_button(actions, "解散", _disband).custom_minimum_size.x = 72
	activity.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	activity.add_theme_font_size_override("font_size", 15)
	members_box.add_child(activity)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	members_box.add_child(scroll)
	member_rows = VBoxContainer.new()
	member_rows.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.add_child(member_rows)

func _build_chat() -> void:
	chat_box = VBoxContainer.new()
	chat_box.visible = false
	chat_box.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	body.add_child(chat_box)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	chat_box.add_child(scroll)
	chat_log = VBoxContainer.new()
	chat_log.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.add_child(chat_log)
	var row := HBoxContainer.new()
	chat_box.add_child(row)
	chat_input = LineEdit.new()
	chat_input.placeholder_text = "战盟频道消息"
	chat_input.size_flags_horizontal = SIZE_EXPAND_FILL
	chat_input.text_submitted.connect(func(_t: String) -> void: _send_chat())
	row.add_child(chat_input)
	_button(row, "发送", _send_chat).custom_minimum_size.x = 72

func _scroll_column(weight: float) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.size_flags_stretch_ratio = weight
	donate_box.add_child(scroll)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.add_child(column)
	return column

func _gold_text(gold: int) -> String:
	var digits := str(gold)
	for i in range(digits.length() - 3, 0, -3):
		digits = digits.insert(i, ",")
	return digits

func _daily_action(tab: String) -> void:
	if tab == "chat":
		GameApp._social_handler.guild_clock.welcome = false
		if chat_input.text.is_empty():
			chat_input.text = "大家好，我刚加入战盟，请多关照！"
		daily.render(snapshot, false, donating)
	_show_tab(tab)

func _wallet_changed() -> void:
	if wallet != GameApp.inventory.gold and guild_id > 0:
		daily.render(snapshot, GameApp._social_handler.guild_clock.welcome, donating)
		_render_donate(snapshot)

func _donate(gold: int) -> void:
	if donating or guild_id <= 0 or gold <= 0 or not gold in snapshot.get("donateOptions", []):
		return
	if gold > GameApp.inventory.gold:
		status.text = "金币不足"
		return
	donating = GameApp.send_guild_donate(gold)
	if donating:
		status.text = "正在捐献…"
		daily.render(snapshot, GameApp._social_handler.guild_clock.welcome, true)
		_render_donate(snapshot)
	else:
		status.text = "未连接服务器"

func _render_donate(data: Dictionary) -> void:
	wallet = GameApp.inventory.gold
	for col in [offers, ranking]:
		for child in col.get_children():
			col.remove_child(child)
			child.queue_free()
	if guild_id <= 0:
		offers.add_child(_label("请先加入战盟"))
		return
	var options: Array = data.get("donateOptions", [])
	if options.is_empty():
		offers.add_child(_label("暂未开放捐献"))
		return
	var level := int(data.get("level", 1))
	var current := int(data.get("exp", 0))
	var goal := int(data.get("expNext", 0))
	var progress := "%d / %d" % [current, goal] if goal > 0 else "满级"
	var heading := _label("战盟 Lv.%d     本级经验 %s" % [level, progress])
	heading.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	offers.add_child(heading)
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size.y = 8
	bar.max_value = maxi(goal, 1)
	bar.value = current if goal > 0 else 1
	var fill := StyleBoxFlat.new()
	fill.bg_color = MuTheme.TEXT_GOLD
	bar.add_theme_stylebox_override("fill", fill)
	offers.add_child(bar)
	var benefits := _label("上限 %d 人 · 经验 +%d%% · 捐献同步加贡献" % [data.get("memberCap", 0), data.get("expBonusPct", 0)])
	benefits.add_theme_font_size_override("font_size", MuTheme.FS_SMALL)
	offers.add_child(benefits)
	var ordered := members.duplicate()
	ordered.sort_custom(func(a, b): return int(a.get("contribution", 0)) > int(b.get("contribution", 0)))
	var left := 0
	var contribution := 0
	var title := _label("贡献排行 · 前十")
	title.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	ranking.add_child(title)
	for i in ordered.size():
		var entry: Dictionary = ordered[i]
		var mine := GameApp.my_account_id > 0 and int(entry.get("accountId", 0)) == GameApp.my_account_id
		if mine:
			left = int(entry.get("donateLeft", 0))
			contribution = int(entry.get("contribution", 0))
		if i >= 10:
			continue
		var line := HBoxContainer.new()
		line.custom_minimum_size.y = 32
		Row.band(line, mine)
		ranking.add_child(line)
		var ink := MuTheme.TEXT_GOLD if mine else MuTheme.TEXT_MAIN
		Row.cell(line, "%02d" % (i + 1), MuTheme.TEXT_SUB, 26)
		Row.cell(line, str(entry.get("name", "")), ink)
		Row.cell(line, str(entry.get("contribution", 0)), ink, 62).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var remaining := _label("今日剩余 %d / %d 次   ·   持有 %s 金币" % [left, data.get("donateDailyMax", 0), _gold_text(wallet)])
	remaining.add_theme_font_size_override("font_size", MuTheme.FS_SMALL)
	remaining.add_theme_color_override("font_color", MuTheme.TEXT_SUB)
	offers.add_child(remaining)
	var cost := int(data.get("donateExpPerGold", 0))
	for gold in options:
		var text := "捐献 %s 金币" % _gold_text(int(gold))
		var balance := wallet - int(gold)
		var preview := "余 %s 金币" % _gold_text(balance) if balance >= 0 else "还差 %s 金币" % _gold_text(-balance)
		if cost > 0:
			var gain := int(gold) / cost
			text += "  (+%d 经验/贡献)" % gain
			preview += "  ·  贡献至 %d" % (contribution + gain)
			if goal > 0:
				var after := current + gain
				if after >= goal:
					preview += "  ·  可升级至 Lv.%d" % (level + 1)
				else:
					preview += "  ·  距升级还差 %d" % (goal - after)
		if left <= 0 or donating:
			preview = "捐献中…" if donating else "今日次数已用完"
		var button := _button(offers, text + "\n" + preview, _donate.bind(int(gold)))
		button.add_theme_font_size_override("font_size", MuTheme.FS_SMALL)
		button.add_theme_constant_override("line_spacing", 0)
		button.disabled = left <= 0 or donating or balance < 0 or gold <= 0
		if balance < 0 and left > 0 and not donating:
			button.add_theme_color_override("font_disabled_color", MuTheme.TEXT_WARN)

func _show_tab(name_: String) -> void:
	_tab = name_
	daily.visible = name_ == "daily"
	if name_ != "ops":
		tabs.get_parent().call_deferred("ensure_control_visible", tabs.get_node(name_))
	PanelSkin.chip(ops_button, name_ == "ops")
	ops.render(name_, snapshot)
	pin.visible = name_ == "pin"
	for tab in tabs.get_children():
		PanelSkin.chip(tab, tab.name == name_)
	create_box.visible = name_ == "create"
	members_box.visible = name_ == "members"
	chat_box.visible = name_ == "chat"
	donate_box.visible = name_ == "donate"
	supplies.render(_tab, snapshot)
	raid.render(_tab, snapshot)
	expedition.render(_tab, snapshot)
	feast.render(_tab, snapshot)
	season.render(_tab, snapshot)
	auction.render(_tab, snapshot)
	_fit()

func _pin_request(action: String, id: int, text: String, target: int) -> void:
	if not GameApp.send_guild_pin(guild_id, action, id, text, target):
		status.text = "未连接服务器"

func _toggle_recruit() -> void:
	_request("close" if snapshot.get("recruiting", false) else "open", guild_id)

func _request(action := "", id := 0) -> void:
	if pending:
		return
	pending = true
	status.text = "加载中…"
	if not GameApp.send_guild_query(action, id):
		pending = false
		status.text = "未连接服务器"

func _create() -> void:
	var n := name_edit.text.strip_edges()
	if n.is_empty():
		status.text = "请输入战盟名称"
		return
	if not GameApp.send_guild_create(n):
		status.text = "未连接服务器"

func _invite() -> void:
	var tid := int(invite_edit.text.strip_edges())
	if tid <= 0:
		status.text = "请输入附近玩家实体 ID"
		return
	if not GameApp.send_guild_invite(tid):
		status.text = "未连接服务器"

func _leave() -> void:
	if not GameApp.send_guild_leave():
		status.text = "未连接服务器"

func _disband() -> void:
	if not GameApp.send_guild_disband():
		status.text = "未连接服务器"

func _transfer(account_id: int) -> void:
	if not GameApp.send_guild_transfer(account_id):
		status.text = "未连接服务器"

func _send_chat() -> void:
	var text := chat_input.text
	if text.strip_edges().is_empty():
		return
	if GameApp.send_chat("guild", text):
		chat_input.text = ""
	else:
		status.text = "未连接服务器"

func _on_guild_sync(payload: Dictionary) -> void:
	pending = false
	var previous := guild_id
	guild_id = int(payload.get("guildId", 0))
	guild_name = str(payload.get("name", ""))
	leader_id = int(payload.get("leaderId", 0))
	members = payload.get("members", [])
	# Membership pushes don't carry the map-local recruitment state.
	if guild_id > 0 and guild_id == snapshot.get("guildId", 0) and not payload.has("recruiting"):
		payload["recruiting"] = snapshot.get("recruiting", false)
	snapshot = payload
	ops_button.visible = guild_id > 0 and payload.get("ops") is Dictionary
	ops.received = Time.get_ticks_msec()
	ops.render(_tab, snapshot)
	for tab in tabs.get_children():
		tab.visible = guild_id > 0 or tab.name in ["members", "create"]
	tabs.get_node("create").visible = guild_id <= 0
	tabs.get_node("pact").visible = guild_id > 0 and payload.get("supply", {}).has("partners")
	tabs.get_node("feast").visible = guild_id > 0
	tabs.get_node("season").visible = guild_id > 0 and payload.get("season") is Dictionary
	_fit()
	if previous != guild_id:
		donating = false
	daily.render(payload, guild_id > 0 and GameApp._social_handler.guild_clock.welcome, donating)
	if guild_id > 0 and previous != guild_id:
		_show_tab("daily")
	_render_members()
	pin.render(payload)
	supplies.render(_tab, snapshot)
	raid.render(_tab, snapshot)
	expedition.render(_tab, snapshot)
	feast.render(_tab, snapshot)
	season.render(_tab, snapshot)
	auction.update_snapshot(_tab, snapshot)
	_render_donate(payload)
	# Render the empty snapshot before hiding the old tab: discard stale actions on leave.
	if _tab == "ops":
		if not ops_button.visible:
			_show_tab("members")
	elif not tabs.get_node(_tab).visible and not (_tab == "chat" and compact_chat.visible):
		_show_tab("members")
	if guild_id <= 0:
		status.text = "未加入战盟"
	else:
		status.text = "%s · Lv.%d · %d 人" % [guild_name, payload.get("level", 1), members.size()]

func _render_members() -> void:
	for child in member_rows.get_children():
		member_rows.remove_child(child)
		child.queue_free()
	activity.visible = guild_id > 0
	invite_edit.get_parent().visible = guild_id > 0
	recruit_button.visible = guild_id > 0 and leader_id == GameApp.my_account_id
	recruit_button.text = "停止招募" if snapshot.get("recruiting", false) else "招募5分"
	tabs.get_node("members").text = "招募" if guild_id <= 0 else "成员"
	if guild_id <= 0:
		var ads: Array = snapshot.get("recruits", [])
		member_rows.add_child(_label("暂无公开招募，可刷新或切换到「建盟」创建战盟" if ads.is_empty() else "盟主在线招募中 · 点击加入，无需等待审批"))
		for ad in ads:
			var line := HBoxContainer.new()
			member_rows.add_child(line)
			Row.band(line, false)
			Row.cell(line, "Lv.%d  %s" % [ad.level, ad.name], MuTheme.TEXT_GOLD)
			Row.cell(line, "盟主  " + str(ad.leader), MuTheme.TEXT_MAIN)
			Row.cell(line, "%d / %d" % [ad.count, ad.capacity], MuTheme.TEXT_SUB, 74)
			_button(line, "加入战盟", _request.bind("join", int(ad.id))).disabled = ad.count >= ad.capacity
		return
	var ordered := members.duplicate()
	var scores := {}
	var breakdown := {}
	var active := 0
	var online_count := 0
	var total := 0
	for member in ordered:
		var counts := daily.progress_of(snapshot, member)
		total = counts.size()
		scores[member.accountId] = daily.completed(counts)
		breakdown[member.accountId] = daily.activity_detail(counts)
		active += int(scores[member.accountId] > 0)
		online_count += int(member.get("online", false))
	activity.text = "在线 %d/%d  ·  在线优先" % [online_count, members.size()]
	if total:
		activity.text += "  ·  今日参与 %d 人  ·  次数：捐献 / 远征 / 战图 / 宴会" % active
	ordered.sort_custom(func(a, b):
		if a.get("online", false) != b.get("online", false):
			return a.get("online", false)
		return scores[a.accountId] > scores[b.accountId])
	for raw in ordered:
		if not (raw is Dictionary):
			continue
		var entry: Dictionary = raw
		var account_id := int(entry.get("accountId", 0))
		var name := str(entry.get("name", ""))
		var level := int(entry.get("level", 0))
		var role := str(entry.get("role", ""))
		var online := bool(entry.get("online", false))
		var line := HBoxContainer.new()
		line.custom_minimum_size.y = 44
		var leader := role == "leader"
		Row.band(line, leader)
		member_rows.add_child(line)
		var rank := HBoxContainer.new()
		rank.custom_minimum_size.x = 76
		line.add_child(rank)
		rank.add_spacer(false).size_flags_horizontal = SIZE_SHRINK_BEGIN
		if leader:
			Row.crown(rank)
		Row.cell(rank, "盟主" if leader else ("副盟主" if role == "officer" else "成员"), MuTheme.TEXT_GOLD if leader else MuTheme.TEXT_SUB)
		var ink := MuTheme.TEXT_MAIN if online else MuTheme.TEXT_MUTED
		Row.cell(line, name, ink)
		Row.cell(line, "Lv%d" % level, ink, 54)
		Row.cell(line, ServerRules.class_name_of(int(entry.get("class", 0))), ink, 60)
		Row.cell(line, "在线" if online else "离线", MuTheme.TEXT_OK if online else ink, 40)
		var score := int(scores[account_id])
		var detail := "今日 %d/%d 项\n%s" % [score, total, breakdown[account_id]] if total else "—"
		var cell := Row.cell(line, detail, MuTheme.TEXT_OK if total and score == total else ink, 132)
		cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if leader and leader_id == GameApp.my_account_id:
			var spacer := Control.new()
			spacer.custom_minimum_size.x = 124 if snapshot.has("pin") else 72
			line.add_child(spacer)
		if not leader and leader_id == GameApp.my_account_id:
			if snapshot.has("pin"):
				var officer := role == "officer"
				_button(line, "卸任" if officer else "任命", _pin_request.bind("demote" if officer else "promote", 0, "", account_id))
			_button(line, "转让", _transfer.bind(account_id)).custom_minimum_size.x = 72

func _on_guild_result(payload: Dictionary) -> void:
	pending = false
	if donating:
		donating = false
		daily.render(snapshot, GameApp._social_handler.guild_clock.welcome)
		_render_donate(snapshot)
	if bool(payload.get("ok", false)):
		if _tab in ["raid", "auction", "map", "feast", "ops"]:
			status.text = str(payload.get("msg", ""))
		elif _tab != "donate" and payload.get("msg", "") != "ok" and not supplies.visible:
			_request()
	else:
		status.text = str(payload.get("msg", "操作失败"))

func _on_chat_msg(payload: Dictionary) -> void:
	if str(payload.get("channel", "")) != "guild":
		return
	var line := _label("[%s] %s" % [str(payload.get("fromName", "")), str(payload.get("text", ""))])
	chat_log.add_child(line)
