# res://scripts/ui/death_revive_ui.gd
extends Control

## X4: death / revive overlay. Dim shade + defeat line + countdown.
## Matches server playerReviveDelay (combat.go = 3s). No town-revive button:
## the server has no client-initiated revive command (tickRevive only).
const MuTheme = preload("res://scripts/ui/mu_theme.gd")

## Must stay in sync with server/internal/game/combat.go playerReviveDelay.
const REVIVE_DELAY_SEC := 3.0

var shade: ColorRect
var panel: Control
var message_label: Label
var countdown_label: Label
var hint := Label.new()
var _remaining := 0.0
var _active := false
var _fade: Tween

func _ready() -> void:
	name = "DeathReviveUI"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 25
	visible = false
	# Visual-only shade: does not eat stick / HUD hits. Movement is gated by
	# MapWorld._pickup_dead so revive restores the stick instantly.
	shade = ColorRect.new()
	shade.name = "Shade"
	shade.color = MuTheme.PANEL_SHADE
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	panel = Control.new()
	panel.name = "Panel"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel)
	panel.draw.connect(func() -> void:
		var rect := Rect2(Vector2.ZERO, panel.size)
		panel.draw_rect(rect, Color("100c0cf7"))
		panel.draw_rect(rect, MuTheme.GOLD_DIM, false, 2)
		MuTheme.draw_gold_corners(panel, rect, 22)
		var rail := Rect2(36, panel.size.y - 22, panel.size.x - 72, 4)
		panel.draw_rect(rail, Color("493520"))
		rail.size.x *= _remaining / REVIVE_DELAY_SEC
		panel.draw_rect(rail, MuTheme.TEXT_GOLD)
	)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 18)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(margin)
	var layout := VBoxContainer.new()
	layout.alignment = BoxContainer.ALIGNMENT_CENTER
	layout.add_theme_constant_override("separation", 10)
	layout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(layout)
	message_label = Label.new()
	message_label.name = "MessageLabel"
	message_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	message_label.add_theme_font_size_override("font_size", MuTheme.FS_H2)
	message_label.add_theme_color_override("font_color", MuTheme.TEXT_WARN)
	message_label.add_theme_color_override("font_outline_color", MuTheme.FONT_OUTLINE)
	message_label.add_theme_constant_override("outline_size", 2)
	message_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layout.add_child(message_label)
	countdown_label = Label.new()
	countdown_label.name = "CountdownLabel"
	countdown_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	countdown_label.add_theme_font_size_override("font_size", MuTheme.FS_H1)
	countdown_label.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	countdown_label.add_theme_color_override("font_outline_color", MuTheme.FONT_OUTLINE)
	countdown_label.add_theme_constant_override("outline_size", 2)
	countdown_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layout.add_child(countdown_label)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", MuTheme.FS_SMALL)
	hint.add_theme_color_override("font_color", MuTheme.TEXT_MAIN)
	layout.add_child(hint)
	resized.connect(_fit)
	_fit()
	set_process(false)

func is_showing() -> bool:
	return _active

func remaining() -> float:
	return _remaining

func show_death(killer_name: String = "") -> void:
	if killer_name.strip_edges() != "":
		message_label.text = "你被 %s 击败" % killer_name.strip_edges()
	else:
		message_label.text = "你被击败"
	hint.text = "自动复活后，点任务追踪重新寻路" if GameApp.quest_state.tracked_id() else "自动复活后，先补充药水再出发"
	_remaining = float(GameApp.respawn_sec) if GameApp.respawn_sec > 0 else REVIVE_DELAY_SEC
	if not _active:
		modulate.a = 0.0
		_fade = create_tween()
		_fade.tween_property(self, "modulate:a", 1.0, 0.12)
	_active = true
	visible = true
	_refresh_countdown()
	_fit()
	set_process(true)
	move_to_front()

func hide_death() -> void:
	# Drop the HUD blocker immediately; the avatar's revive pulse handles the reveal.
	if _fade and _fade.is_valid():
		_fade.kill()
	_active = false
	_remaining = 0.0
	visible = false
	set_process(false)

func _process(delta: float) -> void:
	if not _active:
		return
	_remaining = maxf(0.0, _remaining - delta)
	_refresh_countdown()

func _refresh_countdown() -> void:
	# Show one decimal so the live check can stay within 0.5s of the server.
	var text := "复活倒计时 %.1f" % _remaining if _remaining > 0.05 else "等待复活…"
	if countdown_label.text != text:
		countdown_label.text = text
		panel.queue_redraw()

func _fit() -> void:
	var vp := size
	if vp.x <= 1.0 or vp.y <= 1.0:
		return
	var pw := mini(420.0, vp.x * 0.72)
	var ph := minf(184.0, vp.y * 0.55)
	panel.size = Vector2(pw, ph)
	panel.position = Vector2((vp.x - pw) * 0.5, (vp.y - ph) * 0.42)
	panel.queue_redraw()
