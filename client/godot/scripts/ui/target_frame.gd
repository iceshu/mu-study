# res://scripts/ui/target_frame.gd
extends Control

## X2: top-center target frame. HP only from server (entity.hp/max_hp ← AOI / 1016).
## Border tint reuses MuTheme quality/faction colours; chrome is A1 nine-patch.
## Visibility follows HUD chrome (U1): hidden while any panel is open.
const MuTheme = preload("res://scripts/ui/mu_theme.gd")

const FRAME_W := 324.0
const FRAME_H := 74.0
const CLOSE_SIZE := 44.0
const PORTRAIT_SPACE := 58.0
const BOSS_RED := Color("9b2025")
const DEATH_HIDE_MS := 500

## Border kinds → MuTheme colours (no new palette).
const BORDER_MONSTER := MuTheme.TEXT_WARN
const BORDER_PLAYER := MuTheme.ITEM_BORDER_ENHANCED
const BORDER_BOSS := MuTheme.GOLD_HI

var _frame := MuTheme.panel_style()
var panel: Control
var name_label: Label
var level_label: Label
var hp_label: Label
var close_button: Button
var hp_ratio := 1.0
var _loss_edge := 1.0
var border_color: Color = BORDER_MONSTER

## Chrome gate from mu_hud._sync_panel_chrome_visibility (same path as top bar).
var _chrome_visible := true
## Snapshot kept across death so the frame can linger ≤0.5s after cancel_target.
var _snap_name := ""
var _snap_level := ""
var _snap_hp := 0
var _snap_max_hp := 1
var _snap_kind := "monster"
var _has_snap := false
var _hide_deadline_ms := -1
var _watch: EntityView = null
var _portrait: Texture2D

func _ready() -> void:
	name = "TargetFrame"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 12
	visible = false
	custom_minimum_size = Vector2(FRAME_W, FRAME_H)
	panel = Control.new()
	panel.name = "FramePanel"
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(panel)
	panel.draw.connect(_on_panel_draw)
	name_label = Label.new()
	name_label.name = "NameLabel"
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_label.add_theme_font_size_override("font_size", 22)
	name_label.add_theme_color_override("font_color", MuTheme.TEXT_MAIN)
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	panel.add_child(name_label)
	level_label = Label.new()
	level_label.name = "LevelLabel"
	level_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	level_label.add_theme_font_size_override("font_size", 19)
	level_label.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	panel.add_child(level_label)
	hp_label = Label.new()
	hp_label.name = "HpLabel"
	hp_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hp_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hp_label.add_theme_font_size_override("font_size", 18)
	hp_label.add_theme_color_override("font_color", Color.WHITE)
	hp_label.add_theme_color_override("font_outline_color", MuTheme.FONT_OUTLINE)
	hp_label.add_theme_constant_override("outline_size", 2)
	panel.add_child(hp_label)
	close_button = Button.new()
	close_button.name = "CloseButton"
	close_button.text = "✕"
	MuTheme.apply_close_button(close_button)
	close_button.custom_minimum_size = Vector2(CLOSE_SIZE, CLOSE_SIZE)
	close_button.add_theme_font_size_override("font_size", MuTheme.FS_BODY)
	close_button.pressed.connect(_on_close_pressed)
	panel.add_child(close_button)
	set_process(true)

func set_chrome_visible(show_chrome: bool) -> void:
	_chrome_visible = show_chrome
	_apply_visibility()

func _on_close_pressed() -> void:
	var world = _world()
	if world != null and world.has_method("cancel_target"):
		world.cancel_target()
	_clear_snap()
	_apply_visibility()

func _world():
	if not is_inside_tree():
		return null
	return get_tree().get_first_node_in_group("movement_authority")

func _process(delta: float) -> void:
	_sync_from_world()
	if _loss_edge > hp_ratio:
		_loss_edge = move_toward(_loss_edge, hp_ratio, delta * maxf(0.16, (_loss_edge - hp_ratio) * 5.0))
		panel.queue_redraw()
	if visible:
		_layout()

func _sync_from_world() -> void:
	var world = _world()
	var sel: EntityView = null
	if world != null and is_instance_valid(world.get("_selected_target")):
		sel = world._selected_target
	if is_instance_valid(sel):
		if not _has_snap or _watch != sel or _snap_hp != sel.hp or _snap_max_hp != maxi(sel.max_hp, 1):
			var taking_damage := _has_snap and _watch == sel and _snap_max_hp == sel.max_hp and sel.hp < _snap_hp
			if not _has_snap or _watch != sel:
				_portrait = _boss_portrait(sel)
			_watch = sel
			_capture(sel)
			if not taking_damage:
				_loss_edge = hp_ratio
			panel.queue_redraw()
		if sel.hp <= 0 or sel.is_in_group("mu_dying_entities"):
			_arm_death_hide()
		else:
			_hide_deadline_ms = -1
	elif _has_snap:
		# Selection cleared: death linger vs immediate cancel.
		var died := false
		if is_instance_valid(_watch):
			died = _watch.hp <= 0 or _watch.is_in_group("mu_dying_entities")
		else:
			# Freed after death despawn — treat as death if we were armed or snap hp is 0.
			died = _hide_deadline_ms >= 0 or _snap_hp <= 0
		if died:
			# Damage and deselection can arrive between two HUD frames.
			if is_instance_valid(_watch) and _watch.hp != _snap_hp:
				_capture(_watch)
				panel.queue_redraw()
			_arm_death_hide()
		else:
			_clear_snap()
			_watch = null
	else:
		_watch = null
	if _hide_deadline_ms >= 0 and Time.get_ticks_msec() >= _hide_deadline_ms:
		_clear_snap()
	_apply_visibility()

func _arm_death_hide() -> void:
	if _hide_deadline_ms < 0:
		_hide_deadline_ms = Time.get_ticks_msec() + DEATH_HIDE_MS

func _clear_snap() -> void:
	_has_snap = false
	_watch = null
	_portrait = null
	_hide_deadline_ms = -1
	_snap_name = ""
	_snap_level = ""
	_snap_hp = 0
	_snap_max_hp = 1
	_snap_kind = "monster"
	hp_ratio = 1.0

func _capture(ev: EntityView) -> void:
	_has_snap = true
	_snap_name = ev.display_name if ev.display_name != "" else str(ev.entity_id)
	_snap_hp = ev.hp
	_snap_max_hp = maxi(ev.max_hp, 1)
	hp_ratio = clampf(float(_snap_hp) / float(_snap_max_hp), 0.0, 1.0)
	_snap_kind = _kind_of(ev)
	border_color = _border_for(_snap_kind)
	var lv := _level_of(ev)
	_snap_level = ("Lv.%d" % lv) if lv >= 0 else "Lv.?"
	if name_label:
		name_label.text = _snap_name
	if level_label:
		level_label.text = _snap_level
	if hp_label:
		hp_label.text = "%d/%d" % [_snap_hp, _snap_max_hp]

func _boss_portrait(ev: EntityView) -> Texture2D:
	if ev.kind != 1:
		return null
	# AOI stores tplId under npc_tpl_id for all kinds. Offline previews
	# may only have a region row or a catalog name (e.g. Ice Queen).
	var tpl := int(ev.get_meta("npc_tpl_id", 0))
	if tpl <= 0:
		tpl = int(ev.monster_spec().get("tplId", 0))
	if tpl <= 0:
		var key = ServerRules.MONSTER_NAMES.find_key(ev.display_name)
		if key == null:
			return null
		tpl = int(key)
	var path := "res://assets/ui/portraits/boss_%d.png" % tpl
	return load(path) if ResourceLoader.exists(path) else null

func _kind_of(ev: EntityView) -> String:
	if ev.kind == 0:
		return "player"
	# Event bosses have a template but no regional boss flag.
	if _portrait != null or _is_boss(ev):
		return "boss"
	return "monster"

func _is_boss(ev: EntityView) -> bool:
	if ev.has_meta("boss") and bool(ev.get_meta("boss")):
		return true
	var spec: Dictionary = {}
	if ev.has_method("monster_spec"):
		spec = ev.monster_spec()
	return bool(spec.get("boss", false)) or str(spec.get("rank", "")) == "boss"

func _level_of(ev: EntityView) -> int:
	if ev.has_meta("level"):
		return int(ev.get_meta("level"))
	if ev.kind == 0:
		return -1
	var spec: Dictionary = {}
	if ev.has_method("monster_spec"):
		spec = ev.monster_spec()
	if spec.is_empty() or spec.get("level") == null:
		# No region/catalog level — show Lv.? rather than inventing Lv.12.
		return -1
	return int(spec.level)

func _border_for(kind: String) -> Color:
	match kind:
		"player":
			return BORDER_PLAYER
		"boss":
			return BORDER_BOSS
		_:
			return BORDER_MONSTER

func _apply_visibility() -> void:
	var want := _has_snap and _chrome_visible
	if want != visible:
		visible = want

func _layout() -> void:
	var hud := get_parent()
	var safe := Rect2(Vector2.ZERO, get_viewport_rect().size)
	if hud != null and hud.has_method("_safe_rect"):
		safe = hud._safe_rect()
	var desired := FRAME_W + (PORTRAIT_SPACE if _portrait else 0.0)
	# Match the HUD's narrow-screen control row at y=68.
	var compact := _portrait != null and safe.size.x < 1220.0
	var w := minf(desired, maxf(160.0, safe.size.x - 24.0))
	# Keep clear of left vitals (~280) and right minimap (~MINIMAP+margin).
	var minimap_reserve := 168.0 + 16.0 + 8.0
	var left_reserve := 12.0 + 64.0 + 8.0 + 120.0
	var max_w := maxf(140.0, safe.size.x - left_reserve - minimap_reserve)
	w = minf(w, max_w)
	var x := safe.position.x + (safe.size.x - w) * 0.5
	if compact and hud.has_method("_vitals_block_rect"):
		var vitals: Rect2 = hud._vitals_block_rect(get_viewport_rect().size)
		var left := vitals.end.x + 16.0
		w = minf(w, maxf(FRAME_W, safe.end.x - minimap_reserve - left))
		x = minf(maxf(left, x), safe.end.x - minimap_reserve - w)
	custom_minimum_size.y = 66.0 if compact else FRAME_H
	size = Vector2(w, custom_minimum_size.y)
	var tower_offset := 64.0 if not GameApp.event_state.is_empty() or int(GameApp.secret_state.get("tier", 0)) > 0 or int(GameApp.tower_state.get("floor", 0)) > 0 or GameApp.arena_state.get("active", false) else 0.0
	position = Vector2(x, safe.position.y + tower_offset + (1.0 if compact else 6.0))
	if panel:
		panel.position = Vector2.ZERO
		panel.size = size
	var pad := _content_pad()
	if close_button:
		close_button.position = Vector2(size.x - CLOSE_SIZE - 4.0, (size.y - CLOSE_SIZE) * 0.5)
		close_button.size = Vector2(CLOSE_SIZE, CLOSE_SIZE)
	var text_right := size.x - CLOSE_SIZE - 10.0
	if level_label:
		level_label.position = Vector2(pad + 4.0, 4.0 if compact else 7.0)
		level_label.size = Vector2(76.0, 28.0)
	if name_label:
		name_label.position = Vector2(pad + 82.0, 1.0 if compact else 4.0)
		name_label.size = Vector2(maxf(40.0, text_right - name_label.position.x), 32.0)
	if hp_label:
		var bar := _hp_rect()
		hp_label.position = Vector2(bar.position.x, bar.position.y - 1.0)
		hp_label.size = bar.size

func _content_pad() -> float:
	return 10.0 + (PORTRAIT_SPACE if _portrait else 0.0)

func _hp_rect() -> Rect2:
	var pad := _content_pad()
	var right := size.x - CLOSE_SIZE - 10.0
	return Rect2(pad + 3.0, size.y - 35.0, maxf(40.0, right - pad - 3.0), 23.0)

func _on_panel_draw() -> void:
	if not _has_snap:
		return
	var rect := Rect2(Vector2.ZERO, panel.size)
	_frame.draw(panel.get_canvas_item(), rect)
	# Inner fill so text stays readable over the nine-patch.
	var inner := rect.grow(-8.0)
	panel.draw_rect(inner, Color("160f0c"))
	if _snap_kind == "boss":
		panel.draw_rect(inner, BOSS_RED, false, 2.0)
		panel.draw_rect(inner.grow(1.0), BORDER_BOSS, false)
	if _portrait:
		var side := rect.size.y - 22.0
		var face := Rect2(13, 11, side, side)
		panel.draw_rect(face.grow(2.0), BOSS_RED)
		panel.draw_texture_rect(_portrait, face, false)
		panel.draw_rect(face, BORDER_BOSS, false)
	var bar := _hp_rect()
	panel.draw_rect(bar.grow(1.0), Color("ad8045"))
	panel.draw_rect(bar, Color("311817"))
	MuTheme.draw_bar(panel, bar, hp_ratio, "hp")
	# The red edge and numbers snap immediately; only the lost segment fades back.
	var edge := bar.position.x + bar.size.x * hp_ratio
	if _loss_edge > hp_ratio:
		panel.draw_rect(Rect2(edge, bar.position.y + 2, bar.size.x * (_loss_edge - hp_ratio), bar.size.y - 4), Color("f7ac4bbc"))
	for quarter in range(1, 4):
		var x := bar.position.x + bar.size.x * quarter / 4.0
		panel.draw_rect(Rect2(x, bar.position.y, 2, 5), MuTheme.GOLD_HI)
	if hp_ratio > 0.0 and hp_ratio < 1.0:
		panel.draw_rect(Rect2(edge - 1, bar.position.y + 1, 2, bar.size.y - 2), Color("fff2bd"))
	# Retain faction/rank on the left rail without tinting the gold carving.
	panel.draw_rect(Rect2(5, 12, 3, rect.size.y - 24), border_color)
