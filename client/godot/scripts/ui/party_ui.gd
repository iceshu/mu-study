extends Control
## G4: party invite confirm (1058) + player action menu (组队/交易/取消).
## Autoload-owned overlay; survives map/HUD recreation.
const MuTheme = preload("res://scripts/ui/mu_theme.gd")

const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")

var panel: Control
var layout: VBoxContainer
var shade: ColorRect
var target_id := 0
var target_name := ""

func _ready() -> void:
	name = "PartyUI"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	z_index = 31
	var t := Theme.new()
	MuTheme.apply_widget_theme(t)
	theme = t
	shade = ColorRect.new()
	shade.name = "PartyShade"
	shade.color = MuTheme.PANEL_SHADE
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(shade)
	shade.gui_input.connect(_on_shade_input)
	panel = Control.new()
	panel.name = "PartyPanel"
	panel.mouse_filter = MOUSE_FILTER_STOP
	add_child(panel)
	panel.draw.connect(func() -> void: PanelSkin.draw_window(panel, Rect2(Vector2.ZERO, panel.size)))
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	panel.add_child(margin)
	layout = VBoxContainer.new()
	layout.name = "PartyLayout"
	layout.add_theme_constant_override("separation", 8)
	margin.add_child(layout)
	resized.connect(_fit)
	GameApp.party_invite_changed.connect(_refresh)
	visible = false
	_refresh()

func _exit_tree() -> void:
	if GameApp.party_invite_changed.is_connected(_refresh):
		GameApp.party_invite_changed.disconnect(_refresh)

func _on_shade_input(event: InputEvent) -> void:
	if (event is InputEventMouseButton or event is InputEventScreenTouch) and event.pressed:
		_close_menu()

func _fit() -> void:
	var w := minf(size.x - 24.0, 360.0)
	var h := minf(size.y - 24.0, 172.0 if not GameApp.party_incoming.is_empty() else 276.0)
	panel.size = Vector2(w, h)
	panel.position = (size - panel.size) / 2.0
	panel.queue_redraw()

func show_player_menu(id: int, player_name: String) -> void:
	if not GameApp.party_incoming.is_empty():
		return
	if id <= 0 or id == GameApp.my_entity_id:
		return
	target_id = int(id)
	target_name = player_name
	_refresh()

func _close_menu() -> void:
	target_id = 0
	target_name = ""
	_refresh()

func _label(parent: Node, text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.size_flags_vertical = SIZE_EXPAND_FILL
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.size_flags_horizontal = SIZE_EXPAND_FILL
	parent.add_child(label)
	return label

func _button(parent: Node, text: String, cb: Callable, btn_name: String = "") -> Button:
	var b := Button.new()
	b.text = text
	if not btn_name.is_empty():
		b.name = btn_name
	b.custom_minimum_size = Vector2(48, 44)
	if btn_name != "PartyCloseBtn":
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		PanelSkin.chip(b, btn_name in ["PartyAcceptBtn", "PartyInviteBtn"], btn_name == "PartyDeclineBtn")
	b.pressed.connect(cb)
	parent.add_child(b)
	return b

func _refresh() -> void:
	if layout == null:
		return
	for child in layout.get_children():
		layout.remove_child(child)
		child.queue_free()
	var has_invite: bool = not GameApp.party_incoming.is_empty()
	var has_menu: bool = target_id > 0
	visible = has_invite or has_menu
	if not visible:
		return
	var header := HBoxContainer.new()
	layout.add_child(header)
	var title_text := "组队邀请" if has_invite else "玩家操作"
	var title := _label(header, title_text)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	title.add_theme_font_size_override("font_size", MuTheme.FS_H2)
	MuTheme.style_title(title)
	var close_btn := _button(header, "✕", _close_or_decline, "PartyCloseBtn")
	MuTheme.apply_close_button(close_btn)
	if has_invite:
		var from_name: String = str(GameApp.party_incoming.get("fromName", "玩家"))
		_label(layout, "%s 邀请你组队" % from_name)
		var actions := HBoxContainer.new()
		actions.add_theme_constant_override("separation", 8)
		layout.add_child(actions)
		_button(actions, "接受", func() -> void: GameApp.request_party_reply(true), "PartyAcceptBtn")
		_button(actions, "拒绝", func() -> void: GameApp.request_party_reply(false), "PartyDeclineBtn")
	elif has_menu:
		_label(layout, target_name)
		_button(layout, "组队", func() -> void:
			var tid: int = target_id
			_close_menu()
			GameApp.request_party_invite(tid)
		, "PartyInviteBtn")
		var row := HBoxContainer.new()
		layout.add_child(row)
		_button(row, "切磋", func() -> void:
			var tid := target_id
			_close_menu()
			GameApp.duel_action("info", tid)
		, "DuelEntry")
		_button(row, "观战回放", func() -> void:
			var tid := target_id
			_close_menu()
			GameApp.duel_action("watch", tid)
		, "DuelWatch")
		_button(row, "交易", func() -> void:
			var tid: int = target_id
			_close_menu()
			GameApp.send_trade_request(tid)
		, "PartyTradeBtn")
		_button(layout, "取消", _close_menu, "PartyCancelBtn")
	_fit()

func _close_or_decline() -> void:
	if not GameApp.party_incoming.is_empty():
		GameApp.request_party_reply(false)
	else:
		_close_menu()
