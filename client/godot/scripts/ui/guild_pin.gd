extends VBoxContainer

signal request(action: String, id: int, text: String, target: int)
signal unread_changed(unread: bool)

const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const MU = preload("res://scripts/ui/mu_theme.gd")
var title := Label.new()
var clock := Label.new()
var notice := RichTextLabel.new()
var receipts := Label.new()
var read := Button.new()
var editor := HBoxContainer.new()
var draft := LineEdit.new()
var publish := Button.new()
var guild_id := 0
var pin_id := 0
var deadline := 0

func _ready() -> void:
	add_theme_constant_override("separation", 8)
	var heading := HBoxContainer.new()
	add_child(heading)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	title.clip_text = true
	title.add_theme_color_override("font_color", MU.TEXT_GOLD)
	title.add_theme_font_size_override("font_size", 20)
	heading.add_child(title)
	clock.add_theme_color_override("font_color", MU.TEXT_SUB)
	heading.add_child(clock)
	var card := PanelSkin.face(false)
	card.bg_color = Color("17130f")
	card.content_margin_left = 14
	card.content_margin_top = 10
	notice.add_theme_stylebox_override("normal", card)
	notice.add_theme_font_size_override("normal_font_size", 18)
	notice.add_theme_color_override("default_color", MU.TEXT_MAIN)
	notice.size_flags_vertical = SIZE_EXPAND_FILL
	add_child(notice)
	var footer := HBoxContainer.new()
	add_child(footer)
	receipts.clip_text = true
	receipts.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	receipts.size_flags_horizontal = SIZE_EXPAND_FILL
	receipts.add_theme_color_override("font_color", MU.TEXT_SUB)
	footer.add_child(receipts)
	PanelSkin.chip(read, true)
	read.pressed.connect(func(): request.emit("read", pin_id, "", 0))
	footer.add_child(read)
	add_child(editor)
	draft.size_flags_horizontal = SIZE_EXPAND_FILL
	editor.add_child(draft)
	publish.text = "发布置顶"
	PanelSkin.chip(publish, true)
	publish.pressed.connect(func():
		if not draft.text.strip_edges().is_empty():
			request.emit("publish", 0, draft.text.strip_edges(), 0)
	)
	editor.add_child(publish)
	render({})

func render(data: Dictionary) -> void:
	var pin: Dictionary = data.get("pin", {})
	var members: Array = data.get("members", [])
	var readers: Array = []
	for id in pin.get("readers", []):
		readers.append(int(id))
	var names := PackedStringArray()
	var role := ""
	for m in members:
		if int(m.accountId) == GameApp.my_account_id:
			role = m.get("role", "member")
		if int(m.accountId) in readers:
			names.append(str(m.get("name", "")))
	var gid := int(data.get("guildId", 0))
	if gid != guild_id or (pin_id != int(pin.get("id", 0)) and draft.text.strip_edges() == pin.get("text", "")):
		draft.clear()
	guild_id = gid
	editor.visible = not pin.is_empty() and role in ["leader", "officer"]
	if editor.visible:
		draft.max_length = int(pin.limit)
		draft.placeholder_text = "新公告将替换当前置顶 · 限 %d 字 · %d 小时" % [pin.limit, pin.hours]
	pin_id = int(pin.get("id", 0))
	if not pin_id:
		_empty("请先加入战盟" if not gid else ("公告未开放" if pin.is_empty() else "暂无置顶公告"))
		return
	title.text = "置顶公告   /   %s" % pin.get("author", "")
	notice.text = pin.text
	receipts.text = "已读 %d / %d    %s" % [names.size(), members.size(), "、".join(names)]
	receipts.tooltip_text = receipts.text
	read.visible = true
	read.disabled = GameApp.my_account_id in readers
	read.text = "已确认" if read.disabled else "确认已读"
	unread_changed.emit(not read.disabled)
	deadline = Time.get_ticks_msec() + int(pin.remaining) * 1000
	set_process(true)
	_process(0)

func _empty(message: String) -> void:
	set_process(false)
	pin_id = 0
	title.text = "战盟公告"
	clock.text = ""
	notice.text = message
	read.visible = false
	receipts.text = "盟主与副盟主可发布公告"
	receipts.tooltip_text = ""
	unread_changed.emit(false)

func _process(_delta: float) -> void:
	var minutes := ceili((deadline - Time.get_ticks_msec()) / 60000.0)
	if minutes <= 0:
		_empty("公告已过期")
	else:
		clock.text = "剩余 %d 小时 %02d 分" % [floori(minutes / 60.0), minutes % 60]
