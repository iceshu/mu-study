extends Control

const MuTheme = preload("res://scripts/ui/mu_theme.gd")

@onready var user_edit: LineEdit = %UserEdit
@onready var pass_edit: LineEdit = %PassEdit
@onready var tip_label: Label = %TipLabel
@onready var status_label: Label = %StatusLabel
@onready var class_option: OptionButton = %ClassOption
@onready var url_edit: LineEdit = %UrlEdit

const History = preload("res://scripts/ui/login_history.gd")
const CONNECT_MS := 10000
var history := History.new()
var recent := MenuButton.new()
var reconnect := Button.new()
var _connecting := false
var _remember_account := true

var preload_label: Label
var preload_bar: ProgressBar
var resource_bar: ProgressBar
var resource_label: Label
var retry_button: Button
var _entry_buttons: Array[Button] = []
var _dev_open := false
var _dev_nodes: Array[Control] = []
var _dev_toggle: Button
var _music_director: Node
var _portraits := HBoxContainer.new()
const CLASS_ART := {
	"knight": preload("res://assets/ui/classes/class_knight.jpg"),
	"mage": preload("res://assets/ui/classes/class_wizard.jpg"),
	"elf": preload("res://assets/ui/classes/class_elf.jpg"),
	"gladiator": preload("res://assets/ui/classes/class_gladiator.jpg"),
}

func _ready() -> void:
	_apply_mu_chrome()
	_build_preload_ui()
	_fold_developer_tools()
	_arrange_form()
	get_viewport().size_changed.connect(_fit_form)
	_start_login_music()
	GameApp.static_data.changed.connect(_refresh_preload)
	_refresh_preload()
	GameApp.static_data.start()
	GameApp.static_data.resources_changed.connect(_refresh_resources)
	GameApp.static_data.start_world_preload()
	_refresh_resources()
	url_edit.text = GameConfig.get_default_ws_url() if history.servers.is_empty() else history.servers[0]
	user_edit.text = history.account
	_refresh_recent()
	GameApp.login_ok.connect(_remember_login)
	_portraits.name = "ClassPortraits"
	_portraits.add_theme_constant_override("separation", 14)
	add_child(_portraits)
	class_option.clear()
	for class_id in ServerRules.class_ids():
		if int(ServerRules.CLASSES[class_id].get("advanceFrom", 0)) != 0:
			continue
		var reach := "远程" if ServerRules.effective_skill_range(0, class_id) > 1 else "近战"
		class_option.add_item("%s   ·   %s" % [ServerRules.class_name_of(class_id), reach], class_id)
		var key := ServerRules.class_key(class_id)
		if CLASS_ART.has(key):
			_add_portrait(class_option.item_count - 1, CLASS_ART[key], reach)
	class_option.item_selected.connect(_highlight_class)
	class_option.select(0)
	_highlight_class(0)
	_fit_form()
	GameApp.toast.connect(_on_toast)
	GameApp.status.connect(_on_status)
	GameApp.enter_ok.connect(_on_enter_ok)
	GameApp.roster_changed.connect(_show_roster)
	if GameApp.session_state == GameApp.SessionState.SELECTING:
		_show_roster()
	else:
		user_edit.grab_focus()
		call_deferred("_maybe_show_tip_dialog")

func _show_roster() -> void:
	var picker = get_node_or_null("CharacterSelect")
	if not picker:
		picker = preload("res://scripts/ui/character_select.gd").new()
		picker.name = "CharacterSelect"
		add_child(picker)
		picker.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	picker.show_rows(GameApp.roster, CLASS_ART)

# The dropdown remains authoritative, including custom starters without art.
func _add_portrait(index: int, art: Texture2D, reach: String) -> void:
	var card := Button.new()
	card.name = "Class%d" % index
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.tooltip_text = class_option.get_item_text(index)
	card.pressed.connect(func():
		class_option.select(index)
		_highlight_class(index)
	)
	_portraits.add_child(card)
	var image := TextureRect.new()
	image.name = "Portrait"
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	image.texture = art
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	card.add_child(image)
	image.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 6)
	image.offset_bottom = -76
	var label := Label.new()
	label.name = "Role"
	label.text = ServerRules.class_name_of(class_option.get_item_id(index)) + "\n" + reach
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	card.add_child(label)
	label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	label.offset_top = -76
	label.offset_bottom = -4

func _highlight_class(index: int) -> void:
	for card in _portraits.get_children():
		var chosen: bool = card.name == "Class%d" % index
		var frame := StyleBoxFlat.new()
		frame.bg_color = MuTheme.PANEL_TOP if chosen else MuTheme.PANEL_BG
		frame.border_color = MuTheme.GOLD_HI if chosen else Color("98754c")
		frame.set_border_width_all(4 if chosen else 2)
		frame.shadow_color = Color("edaa4966") if chosen else Color("00000088")
		frame.shadow_size = 10
		for state in ["normal", "hover", "pressed"]:
			card.add_theme_stylebox_override(state, frame)
		card.get_node("Portrait").modulate = Color.WHITE if chosen else Color("c4c4c4")
		card.get_node("Role").add_theme_color_override("font_color", MuTheme.GOLD_HI if chosen else MuTheme.TEXT_MAIN)

func _panel_node() -> PanelContainer:
	var p := get_node_or_null("Panel") as PanelContainer
	if p != null:
		return p
	return get_node_or_null("ScrollContainer/CenterContainer/Panel") as PanelContainer


func _panel_vbox() -> VBoxContainer:
	var p := _panel_node()
	if p == null:
		return null
	return p.get_node_or_null("Margin/VBox") as VBoxContainer


func _apply_mu_chrome() -> void:
	# Login is a top-level screen with no themed ancestor: without an explicit
	# theme, every label/button/line-edit falls back to Godot's built-in font,
	# which has no CJK glyphs — the web login screen showed tofu for all body
	# text while the title (explicit Serif override below) rendered fine.
	# 2026-11-14: browser test of the re-exported web build proved it.
	var theme := Theme.new()
	theme.default_font = MuTheme.body_font()
	theme.default_font_size = MuTheme.FS_BODY
	MuTheme.apply_widget_theme(theme)
	self.theme = theme
	var bg := get_node_or_null("Bg") as ColorRect
	if bg:
		bg.color = MuTheme.LOGIN_BG
	# Keep the landscape bright on the left and shade the right-hand form.
	if get_node_or_null("LoginBg") == null:
		var grad := TextureRect.new()
		grad.name = "LoginBg"
		grad.texture = preload("res://assets/ui/backdrops/login_backdrop.jpg")
		grad.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		grad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		# Center-crop the 3:2 illustration, including on wide phones.
		grad.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		grad.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(grad)
		move_child(grad, 1)
		var shade := GradientTexture2D.new()
		shade.gradient = Gradient.new()
		shade.gradient.offsets = PackedFloat32Array([0.0, 0.38, 1.0])
		shade.gradient.colors = PackedColorArray([Color("fff5cf00"), Color("fff5cf00"), Color("18575433")])
		var veil := TextureRect.new()
		veil.texture = shade
		veil.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
		grad.add_child(veil)
	var panel := _panel_node()
	if panel:
		panel.add_theme_stylebox_override("panel", MuTheme.panel_style(true))
		panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var box := _panel_vbox()
	if box:
		box.add_theme_constant_override("separation", 5)
		var margin := panel.get_node_or_null("Margin") as MarginContainer if panel else null
		if margin:
			margin.add_theme_constant_override("margin_top", 14)
			margin.add_theme_constant_override("margin_bottom", 14)
			margin.add_theme_constant_override("margin_left", 24)
			margin.add_theme_constant_override("margin_right", 24)
		for lpath in ["UserLabel", "PassLabel", "ClassLabel", "UrlLabel"]:
			var lbl := box.get_node_or_null(lpath) as Label
			if lbl:
				lbl.add_theme_font_size_override("font_size", MuTheme.FS_SMALL)
				lbl.add_theme_color_override("font_color", MuTheme.INK)
	var title := box.get_node_or_null("Title") as Label if box else null
	if title:
		title.text = "Study with MU"
		title.add_theme_font_override("font", MuTheme.title_font())
		title.add_theme_font_size_override("font_size", MuTheme.FS_H1)
		title.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
		title.add_theme_constant_override("outline_size", 5)
		title.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.04, 0.95))
	var sub := box.get_node_or_null("Subtitle") as Label if box else null
	if sub:
		sub.text = "勇 者 大 陆   ·   账 号 登 录"
		sub.add_theme_font_size_override("font_size", MuTheme.FS_SMALL)
		sub.add_theme_color_override("font_color", MuTheme.INK)
	_ensure_brand_divider()
	_apply_entry_button_chrome()

func _ensure_brand_divider() -> void:
	var box := _panel_vbox()
	if box == null or box.get_node_or_null("BrandDivider") != null:
		return
	var divider := TextureRect.new()
	divider.name = "BrandDivider"
	divider.texture = MuTheme.chrome_tex("attr_divider.png")
	divider.custom_minimum_size = Vector2(0, 14)
	divider.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	divider.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sub := box.get_node_or_null("Subtitle")
	box.add_child(divider)
	if sub:
		box.move_child(divider, sub.get_index() + 1)
	else:
		box.move_child(divider, 2)

func _apply_entry_button_chrome() -> void:
	var box := _panel_vbox()
	if box == null:
		return
	var login_btn := box.get_node_or_null("BtnRow/LoginBtn") as Button
	if login_btn:
		_style_chrome_button(login_btn, "primary")
	for path in ["BtnRow/RegisterBtn", "OfflineBtn", "RemoteBtn", "PlatformBtn", "RoleBtn", "ParamsBtn", "TipBtn", "UpdateBtn", "WelcomeBtn", "WarnBtn", "BanBtn", "RegisterDialogBtn", "PaymentBtn", "RewardBtn", "FloatviewBtn", "AccountListBtn", "MusDialogBtn", "GooglePayBtn", "WebviewToolbarBtn", "ActivityLoginBtn", "ProgressBtn", "MsgTipBtn", "ErrorDialogBtn", "TopToastBtn"]:
		var button := box.get_node_or_null(path) as Button
		if button:
			_style_chrome_button(button, "secondary")
	if retry_button:
		_style_chrome_button(retry_button, "secondary")

func _style_chrome_button(button: Button, kind: String) -> void:
	# P2-1: shared chrome + ≥44 touch target + primary gold CTA text.
	MuTheme.apply_chrome_button(button, kind)

func _bar_track_style() -> StyleBoxTexture:
	# Nano Batch2: horizontal nine-slice so capsule/corner caps are not squashed.
	return MuTheme.bar_track_style()

func _bar_fill_style() -> StyleBoxTexture:
	# Gold XP fill matches "loading" semantics; nine-slice compresses with ProgressBar value.
	return MuTheme.bar_fill_style("xp")

func _build_preload_ui() -> void:
	var panel := $Panel
	var box := $Panel/Margin/VBox
	for path in ["BtnRow/LoginBtn", "BtnRow/RegisterBtn", "OfflineBtn", "RemoteBtn", "PlatformBtn", "RoleBtn", "ParamsBtn", "TipBtn", "UpdateBtn", "WelcomeBtn", "WarnBtn", "BanBtn", "RegisterDialogBtn", "PaymentBtn", "RewardBtn", "FloatviewBtn", "AccountListBtn", "MusDialogBtn", "GooglePayBtn", "WebviewToolbarBtn", "ActivityLoginBtn", "ProgressBtn", "MsgTipBtn", "ErrorDialogBtn", "TopToastBtn"]:
		var button: Button = box.get_node(path)
		button.custom_minimum_size.y = 44
		_entry_buttons.append(button)
	# Keep the form readable and touch-sized on short landscape screens.
	# Scroll rather than shrinking 44px targets or clipping controls offscreen.
	var scroll := ScrollContainer.new()
	scroll.name = "ScrollContainer"
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.offset_left = 12
	scroll.offset_top = 12
	scroll.offset_right = -12
	scroll.offset_bottom = -12
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var center := CenterContainer.new()
	center.name = "CenterContainer"
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)
	panel.reparent(center)
	panel.custom_minimum_size.x = 440
	preload_label = Label.new()
	preload_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	preload_label.add_theme_font_size_override("font_size", MuTheme.FS_SMALL)
	preload_label.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	box.add_child(preload_label)
	box.move_child(preload_label, 3)
	preload_bar = ProgressBar.new()
	preload_bar.custom_minimum_size.y = 16
	preload_bar.show_percentage = false
	# No 0.01 snapping: with 11 tables 100/11 is not a multiple of 0.01, so the
	# default step would report 9.09 for a true 9.0909...% step.
	preload_bar.step = 0.0
	preload_bar.add_theme_stylebox_override("background", _bar_track_style())
	preload_bar.add_theme_stylebox_override("fill", _bar_fill_style())
	box.add_child(preload_bar)
	box.move_child(preload_bar, 4)
	resource_label = Label.new()
	resource_label.add_theme_font_size_override("font_size", MuTheme.FS_SMALL)
	resource_label.add_theme_color_override("font_color", MuTheme.TEXT_MUTED)
	box.add_child(resource_label)
	box.move_child(resource_label, 5)
	resource_bar = ProgressBar.new()
	resource_bar.custom_minimum_size.y = preload_bar.custom_minimum_size.y
	resource_bar.show_percentage = false
	resource_bar.add_theme_stylebox_override("background", _bar_track_style())
	resource_bar.add_theme_stylebox_override("fill", _bar_fill_style())
	box.add_child(resource_bar)
	box.move_child(resource_bar, 6)
	retry_button = Button.new()
	retry_button.text = "重试加载"
	retry_button.custom_minimum_size.y = 44
	retry_button.pressed.connect(func() -> void: GameApp.static_data.start())
	_style_chrome_button(retry_button, "secondary")
	box.add_child(retry_button)
	box.move_child(retry_button, 5)

func _arrange_form() -> void:
	var box := _panel_vbox()
	var inset := MuTheme.card_style()
	inset.bg_color = MuTheme.SLOT_BG
	inset.border_color = Color("776045")
	var focus := inset.duplicate() as StyleBoxFlat
	focus.bg_color = MuTheme.PANEL_BG
	focus.border_color = MuTheme.TEXT_GOLD
	focus.set_border_width_all(2)
	focus.shadow_color = Color(1, 0.65, 0.16, 0.22)
	focus.shadow_size = 5
	box.get_node("UrlLabel").text = "服务器"
	for prefix in ["User", "Pass", "Class", "Url"]:
		var field := box.get_node("ClassOption" if prefix == "Class" else prefix + "Edit") as Control
		var caption := box.get_node(prefix + "Label")
		var row := HBoxContainer.new()
		row.name = prefix + "Row"
		box.add_child(row)
		box.move_child(row, caption.get_index())
		caption.reparent(row, false)
		field.reparent(row, false)
		field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		field.add_theme_stylebox_override("normal", inset)
		field.add_theme_stylebox_override("focus", focus)
		field.add_theme_color_override("font_placeholder_color", MuTheme.TEXT_MAIN)
	var server_row := url_edit.get_parent()
	box.move_child(server_row, box.get_node("UserRow").get_index())
	recent.text = "最近"
	url_edit.text_changed.connect(func(_text: String):
		status_label.text = ""
		tip_label.text = ""
	)
	recent.get_popup().id_pressed.connect(func(id: int):
		url_edit.text = history.servers[id]
		pass_edit.clear()
		tip_label.text = ""
		status_label.text = ""
	)
	reconnect.text = "重连"
	reconnect.pressed.connect(func(): await _wait_open(true))
	for button in [recent, reconnect]:
		server_row.add_child(button)
		_style_chrome_button(button, "secondary")
	# MenuButton defaults to flat, which hides the dark face behind gold text.
	recent.flat = false
	_entry_buttons.append(reconnect)
	class_option.add_theme_stylebox_override("hover", focus)
	class_option.add_theme_stylebox_override("pressed", focus)
	var popup := class_option.get_popup()
	popup.add_theme_stylebox_override("panel", inset)
	popup.add_theme_stylebox_override("hover", focus)
	popup.add_theme_color_override("font_color", MuTheme.TEXT_MAIN)
	popup.add_theme_color_override("font_hover_color", MuTheme.TEXT_GOLD)
	var actions := box.get_node("BtnRow")
	var offline := box.get_node("OfflineBtn") as Button
	offline.text = "离线预览"
	offline.reparent(actions, false)
	offline.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var login := actions.get_node("LoginBtn") as Button
	login.size_flags_stretch_ratio = 1.55
	var gold := MuTheme.card_style()
	gold.bg_color = Color("e5b55c")
	gold.border_color = Color("ffe5a1")
	gold.set_border_width_all(2)
	gold.shadow_size = 4
	gold.shadow_color = Color(0, 0, 0, 0.6)
	login.add_theme_stylebox_override("normal", gold)
	login.add_theme_color_override("font_color", Color("291608"))
	login.add_theme_constant_override("outline_size", 0)
	for label in [tip_label, status_label, preload_label, resource_label]:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_color_override("font_color", MuTheme.INK)
	tip_label.text = ""
	for label in [tip_label, status_label]:
		label.autowrap_mode = TextServer.AUTOWRAP_OFF
		label.clip_text = true
		label.max_lines_visible = 1
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	$ScrollContainer.follow_focus = true


func _fit_form() -> void:
	# Canvas stretch keeps a 720-unit landscape even on a 390px phone.
	var scale_y := get_viewport().get_final_transform().get_scale().y
	var target := maxi(54, ceili(45.0 / scale_y))
	var mobile := target > 60
	var font_size := 26 if mobile else 18
	var small := 21 if mobile else 15
	var width := 728 if mobile else 532
	var box := _panel_vbox()
	_panel_node().custom_minimum_size.x = width
	$ScrollContainer.offset_left = maxf(12, size.x - width - size.x * 0.16)
	var count := _portraits.get_child_count()
	var available: float = $ScrollContainer.offset_left - 44.0
	_portraits.visible = count > 0 and available >= count * 120
	if _portraits.visible:
		var span := minf(available, count * 208.0)
		_portraits.size = Vector2(span, span / count * 1.4 + 76)
		_portraits.position = (Vector2($ScrollContainer.offset_left, size.y) - _portraits.size) / 2
		for card in _portraits.get_children():
			card.get_node("Role").add_theme_font_size_override("font_size", 23 if mobile else 20)
	box.get_node("Subtitle").visible = not mobile
	box.add_theme_constant_override("separation", 4 if mobile else 7)
	var margin := box.get_parent() as MarginContainer
	margin.add_theme_constant_override("margin_top", 6 if mobile else 14)
	margin.add_theme_constant_override("margin_bottom", 6 if mobile else 14)
	box.get_node("Title").add_theme_font_size_override("font_size", 48 if mobile else 42)
	for label in [tip_label, status_label, preload_label, resource_label, box.get_node("Subtitle")]:
		label.add_theme_font_size_override("font_size", small)
	for progress in [preload_label, resource_label]:
		progress.add_theme_font_size_override("font_size", small + 2)
		progress.add_theme_color_override("font_color", MuTheme.INK)
	for message in [tip_label, status_label]:
		message.custom_minimum_size.y = ceili(MuTheme.body_font().get_height(small))
	for field in [user_edit, pass_edit, class_option, url_edit]:
		var caption := field.get_parent().get_child(0) as Label
		caption.custom_minimum_size.x = 124 if mobile else 90
		caption.add_theme_font_size_override("font_size", font_size)
		field.custom_minimum_size.y = target
		field.add_theme_font_size_override("font_size", font_size)
	for popup in [class_option.get_popup(), recent.get_popup()]:
		popup.add_theme_font_size_override("font_size", font_size)
		popup.add_theme_constant_override("v_separation", target - MuTheme.body_font().get_height(font_size))
	for button in _entry_buttons + [retry_button, _dev_toggle, recent]:
		button.custom_minimum_size.y = target
		button.add_theme_font_size_override("font_size", font_size)
	_dev_toggle.custom_minimum_size.x = target
	_dev_toggle.reset_size()
	box.get_node("BtnRow/LoginBtn").add_theme_font_size_override("font_size", font_size + 5)


func _refresh_resources() -> void:
	var data = GameApp.static_data
	resource_bar.value = 100.0 * data.resource_progress()
	resource_label.text = "地图准备中   ·   %d%%     |     可先登录" % resource_bar.value
	if not data.resource_errors.is_empty():
		resource_label.text = "部分地图资源将在进图时重试"
	# Keep one progress slot throughout the two independent preload phases.
	var show_world: bool = StaticGameData.is_ready and (resource_bar.value < 100 or not data.resource_errors.is_empty())
	resource_bar.visible = show_world
	resource_label.visible = show_world
	preload_bar.visible = not show_world
	preload_label.visible = not show_world

func _refresh_preload() -> void:
	var data = GameApp.static_data
	var available := StaticGameData.is_ready
	for button in _entry_buttons:
		button.disabled = not available or _connecting
	preload_bar.value = 100.0 * data.completed / StaticGameData.PATHS.size()
	if available:
		preload_bar.value = 100
		preload_label.text = "世界已就绪   ·   100%"
	elif not data.error.is_empty():
		preload_label.text = data.error
	else:
		preload_label.text = "游戏数据   ·   %d%%     |     %d / %d" % [preload_bar.value, data.completed, StaticGameData.PATHS.size()]
	retry_button.visible = not data.error.is_empty()
	retry_button.disabled = data.loading
	_refresh_resources()

func _on_toast(msg: String) -> void:
	tip_label.text = msg
	tip_label.modulate = MuTheme.TEXT_WARN

func _on_status(msg: String) -> void:
	status_label.text = "连接中…" if msg.begins_with("连接中…") and not _dev_open else msg

func _on_enter_ok(_eid: int, _mid: String, _x: int, _y: int, _n: String) -> void:
	var nick := str(_n)
	if nick.is_empty() and user_edit:
		nick = user_edit.text.strip_edges()
	_show_enter_chrome(nick)
	GameApp._apply_map_change({"mapId": _mid, "entityId": _eid, "x": _x, "y": _y})

func _class_id() -> int:
	var id := class_option.get_selected_id()
	return id if id > 0 else 1

func _remember_login(_token: String, _id: int, _class: int) -> void:
	history.remember(GameApp.ws_url, GameApp._username if _remember_account else "")
	_refresh_recent()

func _refresh_recent() -> void:
	var menu := recent.get_popup()
	menu.clear()
	for url in history.servers:
		menu.add_item(url)
	recent.disabled = history.servers.is_empty()

func _wait_open(force := false) -> bool:
	if _connecting or not GameApp.static_data_available():
		return false
	var url := url_edit.text.strip_edges()
	if not History.valid(url):
		status_label.text = "示例：ws://localhost:18080/ws"
		_on_toast("服务器地址无效，请使用 ws:// 或 wss://")
		url_edit.grab_focus()
		return false
	tip_label.text = ""
	if not force and GameApp.client.is_open() and GameApp.ws_url == url:
		return true
	_connecting = true
	url_edit.editable = false
	recent.disabled = true
	for button in _entry_buttons:
		button.disabled = true
	GameApp.client.close()
	var start := Time.get_ticks_msec()
	GameApp.connect_server(url)
	var elapsed := 0
	while GameApp.client.is_connecting() and elapsed < CONNECT_MS:
		status_label.text = "正在连接   ·   %.1f / 10 秒" % (elapsed / 1000.0)
		await get_tree().process_frame
		elapsed = Time.get_ticks_msec() - start
	_connecting = false
	url_edit.editable = true
	_refresh_recent()
	_refresh_preload()
	if GameApp.client.is_open():
		status_label.text = "已连接"
		return true
	# Stop automatic backoff only for a failed manual connection.
	GameApp.client.close()
	status_label.text = "检查地址和端口后点「重连」或选择离线预览"
	_on_toast("连接超时（10 秒）" if elapsed >= CONNECT_MS else "连接被拒绝或服务器不可达")
	return false

func _on_login_pressed() -> void:
	# Player-facing path: use the panel form directly (activity shell stays under Dev).
	_do_quick_login()

func _do_quick_login(account: String = "", password: String = "", remember := true) -> void:
	if not await _wait_open():
		return
	var u := account if not account.is_empty() else user_edit.text.strip_edges()
	var pw := password if not password.is_empty() else pass_edit.text
	if u.length() < 3 or pw.length() < 6:
		_on_toast("账号≥3，密码≥6")
		return
	if user_edit:
		user_edit.text = u
	if pass_edit:
		pass_edit.text = pw
	_remember_account = remember
	GameApp.login(u, pw)
	_show_enter_chrome(u)

func _on_register_pressed() -> void:
	await _on_register_dialog_submit(user_edit.text.strip_edges(), pass_edit.text)

func _on_offline_pressed() -> void:
	if not GameApp.static_data_available():
		return
	var dlg: Control = load("res://scenes/mu_confirm_dialog.tscn").instantiate() as Control
	add_child(dlg)
	dlg.call("configure", "离线预览", "不连接服务器，进入本地地图预览。", "进入", "取消", Callable(self, "_do_enter_offline"), Callable(), Callable())

func _do_enter_offline() -> void:
	tip_label.modulate = MuTheme.TEXT_OK
	tip_label.text = "离线预览…"
	var nick := user_edit.text.strip_edges() if user_edit else ""
	_show_enter_chrome(nick if not nick.is_empty() else "游客")
	GameApp.enter_offline()

func _on_remote_pressed() -> void:
	url_edit.text = GameConfig.SERVER_WS_URL_REMOTE
	_on_toast("已填远程地址，再点登录")

func _on_platform_pressed() -> void:
	# 打开平台选择界面（复刻自 APK demo_main_activity.xml）。
	var packed: PackedScene = load("res://scenes/platform_select.tscn") as PackedScene
	if packed == null:
		_on_toast("平台选择界面加载失败")
		return
	var ps: Node = packed.instantiate()
	if ps == null:
		_on_toast("平台选择界面实例化失败")
		return
	add_child(ps)
	if ps.has_method("set_return_to_login"):
		ps.call("set_return_to_login", Callable(self, "_on_back_from_platform"))

func _on_back_from_platform(url: String = "") -> void:
	# Platform select queue_free()s itself; apply chosen WS URL into the login field.
	if not url.is_empty() and url_edit != null:
		url_edit.text = url
		_on_toast("已填入平台地址，再点登录")

func _on_role_pressed() -> void:
	# APK dialog_input_role.xml shell; persist role fields in user://settings.cfg.
	var packed: PackedScene = load("res://scenes/role_input.tscn") as PackedScene
	if packed == null:
		_on_toast("角色信息界面加载失败")
		return
	var dlg: Control = packed.instantiate() as Control
	if dlg == null:
		_on_toast("角色信息界面实例化失败")
		return
	add_child(dlg)
	if dlg.has_method("set_return_callback"):
		dlg.call("set_return_callback", Callable(self, "_on_back_from_role"))

func _on_back_from_role() -> void:
	pass

func _on_params_pressed() -> void:
	# APK params_config_activity.xml shell; own settings persistence.
	var packed: PackedScene = load("res://scenes/params_config.tscn") as PackedScene
	if packed == null:
		_on_toast("参数配置界面加载失败")
		return
	var dlg: Control = packed.instantiate() as Control
	if dlg == null:
		_on_toast("参数配置界面实例化失败")
		return
	add_child(dlg)
	if dlg.has_method("set_return_callback"):
		dlg.call("set_return_callback", Callable(self, "_on_back_from_params"))

func _on_back_from_params() -> void:
	pass

func _maybe_show_tip_dialog() -> void:
	if GameApp.tip_dialog_seen:
		return
	_open_tip_dialog()

func _on_tip_pressed() -> void:
	_open_tip_dialog()

func _open_tip_dialog() -> void:
	var scene := load("res://scenes/mu_tip_dialog.tscn") as PackedScene
	if scene == null:
		return
	var dlg := scene.instantiate() as Control
	if dlg == null:
		return
	add_child(dlg)
	var body := "欢迎使用 Study with MU。

本客户端为学习与自研演示用途。请勿将未授权的商业游戏资源放入本项目。

同意后不再自动弹出；可在开发者选项中再次查看。"
	dlg.configure(
		"用户协议与隐私提示",
		body,
		"拒绝",
		"同意",
		Callable(self, "_on_tip_agree"),
		Callable(self, "_on_tip_refuse"),
	)

func _on_tip_agree() -> void:
	GameApp.mark_tip_dialog_seen()
	_on_toast("已同意协议提示")

func _on_tip_refuse() -> void:
	_on_toast("已拒绝；仍可继续预览，可随时再打开协议提示")
func _on_update_pressed() -> void:
	_open_update_dialog()

func _open_update_dialog() -> void:
	# APK a1_sdk_update_dialog: title + message + hint + 取消/确定.
	var scene := load("res://scenes/mu_update_dialog.tscn") as PackedScene
	if scene == null:
		return
	var dlg := scene.instantiate() as Control
	if dlg == null:
		return
	add_child(dlg)
	dlg.configure(
		"发现新版本",
		"检测到可选更新。本地预览不会跳转应用商店。",
		"当前为本地逻辑，无强制更新。",
		"确定",
		"取消",
		Callable(self, "_on_update_ok"),
		Callable(self, "_on_update_cancel"),
	)

func _on_update_ok() -> void:
	_on_toast("本地逻辑，无商店跳转")

func _on_update_cancel() -> void:
	_on_toast("已取消更新提示")

func _on_welcome_pressed() -> void:
	_open_welcome_dialog()

func _open_welcome_dialog() -> void:
	# APK a1_sdk_dialog_welcome: top strip "欢迎回来," + account.
	var scene := load("res://scenes/mu_welcome_dialog.tscn") as PackedScene
	if scene == null:
		return
	var dlg := scene.instantiate() as Control
	if dlg == null:
		return
	add_child(dlg)
	var account := ""
	if user_edit != null:
		account = user_edit.text.strip_edges()
	dlg.configure(account, "欢迎回来,")

func _on_warn_pressed() -> void:
	_open_warn_dialog()

func _open_warn_dialog() -> void:
	# APK a1_sdk_dialog_account_warn: orange title + body + 确定/联系客服.
	var scene := load("res://scenes/mu_account_warn_dialog.tscn") as PackedScene
	if scene == null:
		return
	var dlg := scene.instantiate() as Control
	if dlg == null:
		return
	add_child(dlg)
	dlg.configure()

func _on_ban_pressed() -> void:
	_open_ban_dialog()

func _open_ban_dialog() -> void:
	# APK a1_sdk_dialog_account_ban: orange title + content/date/reason + 确定/联系客服.
	var scene := load("res://scenes/mu_account_ban_dialog.tscn") as PackedScene
	if scene == null:
		return
	var dlg := scene.instantiate() as Control
	if dlg == null:
		return
	add_child(dlg)
	dlg.configure()

func _on_register_dialog_pressed() -> void:
	_open_register_dialog()

func _open_register_dialog() -> void:
	# APK a1_sdk_dialog_register: account/password/confirm/agree + 注册/取消.
	var scene := load("res://scenes/mu_register_dialog.tscn") as PackedScene
	if scene == null:
		return
	var dlg := scene.instantiate() as Control
	if dlg == null:
		return
	add_child(dlg)
	dlg.configure(Callable(self, "_on_register_dialog_submit"), Callable())

func _on_register_dialog_submit(account: String, password: String, remember := true) -> void:
	if not await _wait_open():
		return
	if account.length() < 3 or password.length() < 6:
		_on_toast("账号≥3，密码≥6")
		return
	_remember_account = remember
	GameApp.register_account(account, password, _class_id())

func _on_payment_pressed() -> void:
	_open_payment_dialog()

func _open_payment_dialog() -> void:
	# APK a1_sdk_dialog_payment: title + third-party / Google stubs (own logic, no SDK).
	var scene := load("res://scenes/mu_payment_dialog.tscn") as PackedScene
	if scene == null:
		return
	var dlg := scene.instantiate() as Control
	if dlg == null:
		return
	add_child(dlg)
	dlg.configure()
	dlg.set_on_close(Callable())

func _on_reward_pressed() -> void:
	_open_reward_dialog()

func _open_reward_dialog() -> void:
	# APK a1_sdk_reward_dialog: image-centric reward modal (own logic, no SDK).
	var scene := load("res://scenes/mu_reward_dialog.tscn") as PackedScene
	if scene == null:
		return
	var dlg := scene.instantiate() as Control
	if dlg == null:
		return
	add_child(dlg)
	dlg.configure()
	dlg.set_on_close(Callable())


func _on_floatview_pressed() -> void:
	_open_floatview()

func _open_floatview() -> void:
	# APK a1_sdk floatview: circle menu + hide remind + hidden bar (own logic, no SDK).
	var scene := load("res://scenes/mu_floatview.tscn") as PackedScene
	if scene == null:
		return
	var fv := scene.instantiate() as Control
	if fv == null:
		return
	add_child(fv)
	fv.configure([], {"gift": true})
	fv.set_on_close(Callable())

func _on_account_list_pressed() -> void:
	_open_account_list()

func _open_account_list() -> void:
	# APK a1_sdk_pop_account_list + item row (own logic, no SDK).
	var scene := load("res://scenes/mu_account_list.tscn") as PackedScene
	if scene == null:
		return
	var dlg := scene.instantiate() as Control
	if dlg == null:
		return
	add_child(dlg)
	dlg.configure(PackedStringArray())
	dlg.set_on_close(Callable())
	if dlg.has_signal("account_picked") and not dlg.account_picked.is_connected(_on_account_picked):
		dlg.account_picked.connect(_on_account_picked)

func _on_account_picked(account: String) -> void:
	if user_edit:
		user_edit.text = account
	_on_toast("已填入账号：%s" % account)

func _on_mus_dialog_pressed() -> void:
	_open_mus_dialog()

func _open_mus_dialog() -> void:
	# APK a1_mus_dialog: title + body + confirm/connect (own logic, no SDK).
	var scene := load("res://scenes/mu_mus_dialog.tscn") as PackedScene
	if scene == null:
		return
	var dlg := scene.instantiate() as Control
	if dlg == null:
		return
	add_child(dlg)
	dlg.configure("提示", "这是游戏内通用提示框预览。", true)
	dlg.set_on_close(Callable())
	dlg.set_on_confirm(Callable())
	dlg.set_on_connect(Callable())

func _on_googlepay_pressed() -> void:
	_open_googlepay()

func _open_googlepay() -> void:
	# APK a1_sdk_activity_googlepay: dim + wait bar (own stub, no BillingClient).
	var scene := load("res://scenes/mu_googlepay.tscn") as PackedScene
	if scene == null:
		return
	var dlg := scene.instantiate() as Control
	if dlg == null:
		return
	add_child(dlg)
	dlg.configure("請稍後...")
	dlg.set_on_close(Callable())

func _on_webview_toolbar_pressed() -> void:
	_open_webview_toolbar()

func _open_webview_toolbar() -> void:
	# APK a1_sdk_webview_tool_bar: bottom nav bar stub (own UI, no WebView SDK).
	var scene := load("res://scenes/mu_webview_toolbar.tscn") as PackedScene
	if scene == null:
		return
	var dlg := scene.instantiate() as Control
	if dlg == null:
		return
	add_child(dlg)
	dlg.configure("网页预览")
	dlg.set_on_close(Callable())

func _on_activity_login_pressed() -> void:
	_open_activity_login()

func _open_activity_login() -> void:
	# APK a1_sdk_activity_login: account/password shell → own GameApp login/register/guest.
	var scene := load("res://scenes/mu_activity_login.tscn") as PackedScene
	if scene == null:
		return
	var dlg := scene.instantiate() as Control
	if dlg == null:
		return
	add_child(dlg)
	var acc := user_edit.text.strip_edges() if user_edit else ""
	var pwd := pass_edit.text if pass_edit else ""
	dlg.configure(
		Callable(),
		Callable(self, "_on_activity_login_submit"),
		Callable(self, "_on_activity_register_submit"),
		Callable(self, "_on_activity_guest"),
		acc,
		pwd,
	)

func _on_activity_login_submit(account: String, password: String, _remember: bool = true) -> void:
	await _do_quick_login(account, password, _remember)

func _on_activity_register_submit(account: String, password: String, _remember: bool = true) -> void:
	if user_edit:
		user_edit.text = account
	if pass_edit:
		pass_edit.text = password
	await _on_register_dialog_submit(account, password, _remember)

func _on_activity_guest() -> void:
	_do_enter_offline()

func _fold_developer_tools() -> void:
	var box := _panel_vbox()
	if box == null:
		return
	_dev_nodes.clear()
	var control_names := [
		"RemoteBtn", "PlatformBtn", "RoleBtn", "ParamsBtn",
		"TipBtn", "UpdateBtn", "WelcomeBtn", "WarnBtn", "BanBtn", "RegisterDialogBtn",
		"PaymentBtn", "RewardBtn", "FloatviewBtn", "AccountListBtn", "MusDialogBtn",
		"GooglePayBtn", "WebviewToolbarBtn", "ActivityLoginBtn", "ProgressBtn",
		"MsgTipBtn", "ErrorDialogBtn", "TopToastBtn",
	]
	for name in control_names:
		var node := box.get_node_or_null(name) as Control
		if node:
			_dev_nodes.append(node)
			node.visible = _dev_open
	if _dev_toggle == null:
		_dev_toggle = Button.new()
		_dev_toggle.name = "DevToolsToggle"
		_dev_toggle.custom_minimum_size.y = 44
		_dev_toggle.pressed.connect(_on_dev_tools_toggle)
		_style_chrome_button(_dev_toggle, "secondary")
		add_child(_dev_toggle)
		_dev_toggle.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
		_dev_toggle.grow_vertical = Control.GROW_DIRECTION_BEGIN
		_dev_toggle.position += Vector2(16, -16)
	_sync_dev_toggle_label()

func _sync_dev_toggle_label() -> void:
	if _dev_toggle:
		_dev_toggle.text = "收起工具" if _dev_open else "•••"
		_dev_toggle.reset_size()
		_dev_toggle.tooltip_text = "开发者选项" if _dev_open else "更多"

func _on_dev_tools_toggle() -> void:
	_dev_open = not _dev_open
	for node in _dev_nodes:
		if is_instance_valid(node):
			node.visible = _dev_open
	_sync_dev_toggle_label()
	if _dev_open:
		# Wait for the container to sort the newly visible tools first.
		await get_tree().process_frame
		if _dev_open:
			$ScrollContainer.ensure_control_visible(_dev_nodes[0])
	else:
		$ScrollContainer.scroll_vertical = 0

func _start_login_music() -> void:
	_music_director = preload("res://scripts/game/music_director.gd").attach_to(self)
	if _music_director and _music_director.has_method("play_login"):
		_music_director.call("play_login")

func _stop_login_music() -> void:
	if _music_director and _music_director.has_method("stop_all"):
		_music_director.call("stop_all")

func _show_enter_chrome(account: String = "") -> void:
	_stop_login_music()
	var welcome := load("res://scenes/mu_welcome_dialog.tscn") as PackedScene
	if welcome:
		var w := welcome.instantiate() as Control
		if w:
			add_child(w)
			var name := account
			if name.is_empty() and user_edit:
				name = user_edit.text.strip_edges()
			w.configure(name, "欢迎回来,")
	var prog := load("res://scenes/mu_progress_dialog.tscn") as PackedScene
	if prog:
		var pdlg := prog.instantiate() as Control
		if pdlg:
			add_child(pdlg)
			pdlg.configure("正在进入世界…", 1.2, false)
			var spinner := pdlg.get_node("%Spinner") as ProgressBar
			spinner.add_theme_stylebox_override("background", _bar_track_style())
			spinner.add_theme_stylebox_override("fill", _bar_fill_style())

func _on_progress_pressed() -> void:
	_open_progress_dialog()

func _open_progress_dialog() -> void:
	# APK r1_sdk_dialog_progress / exact_progress shell (own logic, no RiverSDK).
	var scene := load("res://scenes/mu_progress_dialog.tscn") as PackedScene
	if scene == null:
		return
	var dlg := scene.instantiate() as Control
	if dlg == null:
		return
	add_child(dlg)
	dlg.configure("资源加载中…", 1.6, true)
	dlg.set_on_close(Callable())

func _on_msg_tip_pressed() -> void:
	_open_msg_tip_dialog()

func _open_msg_tip_dialog() -> void:
	# APK r1_sdk_dialog_msg_tip shell (own logic, no RiverSDK).
	var scene := load("res://scenes/mu_msg_tip_dialog.tscn") as PackedScene
	if scene == null:
		return
	var dlg := scene.instantiate() as Control
	if dlg == null:
		return
	add_child(dlg)
	dlg.configure("这是通用消息提示框预览。", "确定")
	dlg.set_on_close(Callable())

func _on_error_dialog_pressed() -> void:
	_open_error_dialog()

func _open_error_dialog() -> void:
	# APK r1_error_msg_dialog / dynamic_guide shell (own logic).
	var scene := load("res://scenes/mu_error_dialog.tscn") as PackedScene
	if scene == null:
		return
	var dlg := scene.instantiate() as Control
	if dlg == null:
		return
	add_child(dlg)
	dlg.configure("Error", "网络或本地逻辑异常预览（无 SDK）。", "OK")
	dlg.set_on_close(Callable())

func _on_top_toast_pressed() -> void:
	_open_top_toast()

func _open_top_toast() -> void:
	# APK r1_sdk_top_toast_layout shell (own auto-hide).
	var scene := load("res://scenes/mu_top_toast.tscn") as PackedScene
	if scene == null:
		return
	var dlg := scene.instantiate() as Control
	if dlg == null:
		return
	add_child(dlg)
	dlg.configure("顶部提示条预览", 2.0)
