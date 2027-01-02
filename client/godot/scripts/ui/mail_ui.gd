extends Control
class_name MailUI

## System-mail inbox (G12): C2S_MailList 1082 / S2C_MailList 1083,
## claim via C2S_MailClaim 1084 / S2C_MailClaim 1085.
const MuTheme = preload("res://scripts/ui/mu_theme.gd")

var panel: Control
var rows: VBoxContainer
var status: Label
var pending: bool = false
var feedback := ""
var badge: Label
var preview: Label
var all_btn: Button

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
	margin.add_theme_constant_override("margin_top", 5)
	margin.add_theme_constant_override("margin_bottom", 18)
	panel.add_child(margin)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 6)
	margin.add_child(layout)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	layout.add_child(header)
	var title := _label("收件箱")
	title.add_theme_font_size_override("font_size", MuTheme.FS_H2)
	MuTheme.style_title(title)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	header.add_child(title)
	badge = _label("")
	badge.autowrap_mode = TextServer.AUTOWRAP_OFF
	badge.add_theme_color_override("font_color", Color("ffad73"))
	badge.add_theme_constant_override("outline_size", 4)
	badge.add_theme_color_override("font_outline_color", MuTheme.INK)
	header.add_child(badge)
	var ref_btn := _button(header, "刷新", _request)
	ref_btn.custom_minimum_size.x = 76
	MuTheme.apply_chrome_button(ref_btn, "secondary")
	var close_btn := _button(header, "✕", queue_free)
	MuTheme.apply_close_button(close_btn)
	status = _label("加载中…")
	status.add_theme_color_override("font_color", MuTheme.TEXT_SUB)
	layout.add_child(status)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	layout.add_child(scroll)
	rows = VBoxContainer.new()
	rows.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.add_child(rows)
	rows.add_theme_constant_override("separation", 6)
	preview = _label("")
	preview.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	preview.add_theme_color_override("font_color", MuTheme.TEXT_OK)
	layout.add_child(preview)
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 10)
	layout.add_child(footer)
	var hint := _label("无附件或已领邮件过期后自动清理\n未领附件不过期，放不下时整封保留")
	hint.size_flags_horizontal = SIZE_EXPAND_FILL
	hint.add_theme_color_override("font_color", MuTheme.TEXT_SUB)
	hint.add_theme_font_size_override("font_size", MuTheme.FS_SMALL)
	footer.add_child(hint)
	var clear_btn := _button(footer, "删除已读", _claim.bind(0, "deleteRead"))
	clear_btn.custom_minimum_size.x = 124
	MuTheme.apply_chrome_button(clear_btn, "secondary")
	all_btn = _button(footer, "一键领取", _claim.bind(0, "claimAll"))
	all_btn.custom_minimum_size.x = 144
	MuTheme.apply_chrome_button(all_btn, "primary")
	GameApp.mail_list.connect(_on_mail_list)
	GameApp.mail_notify.connect(func(_note: Dictionary) -> void: _request())
	GameApp.mail_claim.connect(_on_mail_claim)
	resized.connect(_fit)
	_fit()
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
	button.pressed.connect(callback)
	parent.add_child(button)
	return button

func _fit() -> void:
	panel.size = Vector2(minf(size.x - 24, 720), minf(size.y - 24, 560))
	panel.position = (size - panel.size) / 2
	panel.queue_redraw()

func _request() -> void:
	if pending:
		return
	pending = true
	all_btn.disabled = true
	preview.hide()
	status.text = "加载中…"
	if not GameApp.send_mail_list():
		pending = false
		status.text = "未连接服务器"

func _show_preview(plan: Dictionary) -> void:
	# Old servers omit the projection; never infer whole-inbox totals from one page.
	preview.visible = not plan.is_empty()
	all_btn.disabled = not plan.is_empty() and int(plan.get("ready", 0)) == 0
	if plan.is_empty():
		return
	var ready := int(plan.get("ready", 0))
	var skipped := int(plan.get("skipped", 0))
	preview.text = "一键领取预览   ·   全箱可领 %d 封   ·   金币 %d   ·   物品 %d 件" % [ready, int(plan.get("gold", 0)), int(plan.get("items", 0))]
	if skipped > 0:
		preview.text += "   ·   保留 %d 封" % skipped
	elif ready == 0:
		preview.text = "暂无待领附件"
	preview.add_theme_color_override("font_color", MuTheme.TEXT_OK if ready > 0 else MuTheme.TEXT_MUTED)

func _expiry(seconds: int) -> String:
	if seconds <= 0:
		return "已过期 · 刷新后清理"
	if seconds < 3600:
		return "不足 1 小时过期"
	if seconds < 86400:
		return "%d 小时后过期" % floori(seconds / 3600.0)
	return "%d 天后过期" % floori(seconds / 86400.0)

func _state(head: HBoxContainer, text: String, color: Color) -> void:
	var label := _label(text)
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.add_theme_font_size_override("font_size", MuTheme.FS_SMALL)
	label.add_theme_color_override("font_color", color)
	head.add_child(label)

func _attachment_text(atts: Array) -> String:
	var bits := PackedStringArray()
	for a in atts:
		if not a is Dictionary:
			continue
		if int(a.get("gold", 0)) > 0:
			bits.append("金币 ×%d" % int(a.gold))
		if int(a.get("tplId", 0)) > 0:
			var item: Dictionary = a.duplicate()
			item.lvl = a.get("level", 0)
			var text := ItemAttrView.bag_line(item)
			if a.get("luck", false):
				text += " · 幸运"
			bits.append(text)
	return "     /     ".join(bits)

func _on_mail_list(payload: Dictionary) -> void:
	pending = false
	all_btn.disabled = true
	preview.hide()
	badge.text = ""
	for child in rows.get_children():
		rows.remove_child(child)
		child.queue_free()
	if not bool(payload.get("ok", false)):
		status.text = str(payload.get("msg", "查询失败"))
		return
	_show_preview(payload.get("preview", {}))
	var mails: Array = payload.get("mails", [])
	var unread := 0
	for row in mails:
		if row is Dictionary and not row.get("isRead", false):
			unread += 1
	badge.text = "未读 %d" % int(payload.get("unread", unread))
	status.text = ("显示 %d 封" if mails.size() >= 50 else "共 %d 封") % mails.size()
	if not feedback.is_empty():
		status.text += "    ·    " + feedback
		feedback = ""
	if mails.is_empty():
		rows.add_child(MuTheme.make_empty_state("mail", "暂无邮件"))
		return
	for raw in mails:
		if not (raw is Dictionary):
			continue
		var entry: Dictionary = raw
		var mail_id := int(entry.get("id", 0))
		var sender := str(entry.get("sender", "系统"))
		var title := str(entry.get("title", ""))
		var body := str(entry.get("body", ""))
		var claimed := bool(entry.get("isClaimed", false))
		var unread_row := not bool(entry.get("isRead", false))
		var atts: Array = entry.get("attachments", [])
		var waiting := not atts.is_empty() and not claimed
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", MuTheme.card_style(waiting))
		rows.add_child(card)
		var block := VBoxContainer.new()
		card.add_child(block)
		var head := HBoxContainer.new()
		block.add_child(head)
		_state(head, "未读" if unread_row else "已读", MuTheme.TEXT_WARN if unread_row else MuTheme.TEXT_MUTED)
		var title_l := _label("%s · %s" % [sender, title])
		title_l.size_flags_horizontal = SIZE_EXPAND_FILL
		title_l.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
		head.add_theme_constant_override("separation", 12)
		head.add_child(title_l)
		if waiting:
			_state(head, "附件待领 · 不过期", MuTheme.TEXT_OK)
		else:
			_state(head, "无附件" if atts.is_empty() else "已领取", MuTheme.TEXT_MUTED)
			if entry.has("expiresIn"):
				var seconds := int(entry.expiresIn)
				_state(head, _expiry(seconds), MuTheme.TEXT_WARN if seconds < 259200 else MuTheme.TEXT_MUTED)
		if waiting:
			var claim_btn := _button(head, "领取", _claim.bind(mail_id))
			claim_btn.custom_minimum_size.x = 76
			MuTheme.apply_chrome_button(claim_btn, "primary")
		elif atts.is_empty() and unread_row and int(entry.get("expiresIn", 1)) > 0:
			var read_btn := _button(head, "已阅", _claim.bind(mail_id))
			read_btn.custom_minimum_size.x = 76
			MuTheme.apply_chrome_button(read_btn, "secondary")
		if not body.is_empty():
			var body_l := _label(body)
			body_l.add_theme_font_size_override("font_size", MuTheme.FS_SMALL)
			body_l.add_theme_color_override("font_color", MuTheme.TEXT_SUB)
			block.add_child(body_l)
		if not atts.is_empty():
			var att_l := _label("附件   " + _attachment_text(atts))
			att_l.add_theme_color_override("font_color", MuTheme.TEXT_MUTED if claimed else MuTheme.TEXT_OK)
			att_l.add_theme_font_size_override("font_size", MuTheme.FS_SMALL)
			block.add_child(att_l)
			if not str(entry.get("skipReason", "")).is_empty():
				var reason := _label("一键领取将保留此信：" + str(entry.skipReason))
				reason.add_theme_color_override("font_color", MuTheme.TEXT_WARN)
				block.add_child(reason)

func _claim(mail_id: int, action: String = "") -> void:
	if pending:
		return
	pending = GameApp.send_mail_claim(mail_id, action)
	if not pending:
		status.text = "未连接服务器"

func _on_mail_claim(payload: Dictionary) -> void:
	pending = false
	if bool(payload.get("ok", false)):
		if int(payload.get("mailId", 0)) == 0:
			feedback = str(payload.get("msg", ""))
		_request()
	else:
		status.text = str(payload.get("msg", "领取失败"))
