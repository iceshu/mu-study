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
	layout.add_theme_constant_override("separation", 6)
	margin.add_child(layout)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	layout.add_child(header)
	var title := _label("收件箱")
	title.add_theme_font_size_override("font_size", MuTheme.FS_H2)
	title.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	header.add_child(title)
	badge = _label("")
	badge.autowrap_mode = TextServer.AUTOWRAP_OFF
	badge.add_theme_color_override("font_color", Color("ffad73"))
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
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 10)
	layout.add_child(footer)
	var hint := _label("未领附件不会被清理")
	hint.size_flags_horizontal = SIZE_EXPAND_FILL
	hint.add_theme_color_override("font_color", MuTheme.TEXT_SUB)
	hint.add_theme_font_size_override("font_size", MuTheme.FS_SMALL)
	footer.add_child(hint)
	var clear_btn := _button(footer, "删除已读", _claim.bind(0, "deleteRead"))
	clear_btn.custom_minimum_size.x = 124
	MuTheme.apply_chrome_button(clear_btn, "secondary")
	var all_btn := _button(footer, "一键领取", _claim.bind(0, "claimAll"))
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
	status.text = "加载中…"
	if not GameApp.send_mail_list():
		pending = false
		status.text = "未连接服务器"

func _on_mail_list(payload: Dictionary) -> void:
	pending = false
	for child in rows.get_children():
		rows.remove_child(child)
		child.queue_free()
	if not bool(payload.get("ok", false)):
		status.text = str(payload.get("msg", "查询失败"))
		return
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
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", MuTheme.card_style(not atts.is_empty() and not claimed))
		rows.add_child(card)
		var block := VBoxContainer.new()
		block.custom_minimum_size.y = 64
		card.add_child(block)
		var head := HBoxContainer.new()
		block.add_child(head)
		var title_l := _label(("●  " if unread_row else "") + "%s · %s" % [sender, title])
		title_l.size_flags_horizontal = SIZE_EXPAND_FILL
		title_l.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
		head.add_child(title_l)
		if not atts.is_empty() and not claimed:
			var claim_btn := _button(head, "领取", _claim.bind(mail_id))
			claim_btn.custom_minimum_size.x = 76
			MuTheme.apply_chrome_button(claim_btn, "primary")
		elif claimed and not atts.is_empty():
			var done := _label("已领取")
			done.autowrap_mode = TextServer.AUTOWRAP_OFF
			done.add_theme_color_override("font_color", MuTheme.TEXT_SUB)
			head.add_child(done)
		elif unread_row:
			var read_btn := _button(head, "已阅", _claim.bind(mail_id))
			read_btn.custom_minimum_size.x = 76
			MuTheme.apply_chrome_button(read_btn, "secondary")
		if not body.is_empty():
			var body_l := _label(body)
			body_l.add_theme_font_size_override("font_size", MuTheme.FS_SMALL)
			body_l.add_theme_color_override("font_color", MuTheme.TEXT_SUB)
			block.add_child(body_l)
		if not atts.is_empty():
			var bits: PackedStringArray = PackedStringArray()
			for a in atts:
				if a is Dictionary:
					if int(a.get("gold", 0)) > 0:
						bits.append("金币 ×%d" % int(a.gold))
					else:
						bits.append("物品#%d x%d" % [int(a.get("tplId", 0)), int(a.get("count", 0))])
			var att_l := _label("附件：" + ", ".join(bits))
			att_l.add_theme_font_size_override("font_size", MuTheme.FS_SMALL)
			block.add_child(att_l)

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
