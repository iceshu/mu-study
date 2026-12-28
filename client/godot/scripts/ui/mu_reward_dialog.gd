## APK shell: a1_sdk_reward_dialog — fullscreen reward image + claim/close (own logic, no SDK).
extends Control

const MuTheme = preload("res://scripts/ui/mu_theme.gd")

var _on_close: Callable = Callable()
var _reward_tex: TextureRect
var _title: Label
var _claim_btn: Button
var _close_btn: Button

func _ready() -> void:
	_apply_chrome()
	if has_node("%RewardImage"):
		_reward_tex = %RewardImage as TextureRect
	if has_node("%Title"):
		_title = %Title as Label
	if has_node("%ClaimBtn"):
		_claim_btn = %ClaimBtn as Button
		_claim_btn.pressed.connect(_on_claim_pressed)
	if has_node("%CloseBtn"):
		_close_btn = %CloseBtn as Button
		_close_btn.pressed.connect(_on_close_pressed)
	if has_node("Bg"):
		var bg := get_node("Bg") as Control
		if bg:
			bg.gui_input.connect(_on_bg_input)

func _apply_chrome() -> void:
	var panel := get_node_or_null("Panel") as PanelContainer
	if panel:
		panel.add_theme_stylebox_override("panel", MuTheme.panel_style())
	if _title:
		var tf := MuTheme.title_font()
		if tf:
			_title.add_theme_font_override("font", tf)
		_title.add_theme_font_size_override("font_size", MuTheme.FS_H2)
		_title.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	for path in ["Panel/Margin/VBox/ClaimBtn", "Panel/Margin/VBox/CloseBtn"]:
		var b := get_node_or_null(path) as Button
		if b == null:
			continue
		var kind := "primary" if b.name == "ClaimBtn" else "secondary"
		b.add_theme_stylebox_override("normal", MuTheme.button_box(kind))
		b.add_theme_stylebox_override("hover", MuTheme.button_box("hover"))
		b.add_theme_stylebox_override("pressed", MuTheme.button_box("pressed"))
		b.add_theme_color_override("font_color", MuTheme.TEXT_GOLD if kind == "primary" else MuTheme.TEXT_MAIN)

func configure(title: String = "奖励", texture: Texture2D = null) -> void:
	if _title == null and has_node("%Title"):
		_title = %Title as Label
	if _reward_tex == null and has_node("%RewardImage"):
		_reward_tex = %RewardImage as TextureRect
	if _title:
		_title.text = title
	if _reward_tex:
		if texture != null:
			_reward_tex.texture = texture
			_reward_tex.visible = true
		else:
			# Placeholder: dark navy panel like APK image area when asset missing.
			_reward_tex.texture = null
			_reward_tex.modulate = Color(0.11, 0.08, 0.06, 1.0)
			_reward_tex.visible = true

func set_on_close(cb: Callable) -> void:
	_on_close = cb

func _on_claim_pressed() -> void:
	GameApp.toast.emit("领取奖励（占位），不走 SDK")
	_dismiss()

func _on_close_pressed() -> void:
	_dismiss()

func _on_bg_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_dismiss()
	elif event is InputEventScreenTouch and event.pressed:
		_dismiss()

func _dismiss() -> void:
	if _on_close.is_valid():
		_on_close.call()
	queue_free()
