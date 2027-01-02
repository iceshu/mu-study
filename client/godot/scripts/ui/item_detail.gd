## Tap-to-act inventory presentation. No speculative inventory mutations.
extends Control

var hud: Control
var selected := -1
var veil: ColorRect
var panel_bg: ColorRect
var panel: PanelContainer
var crest_art: TextureRect
var title: Label
var subtitle: Label
var stars_label: Label
var body: VBoxContainer
var icon: TextureRect
var action: Button
var enhance: Button
var gems: Button
var cancel: Button
var close_x: Button
var dye: Button
var header_art: TextureRect
var attr_divider: Panel
var enhance_badge: TextureRect
## B3: live attrs + selected-piece rows as a VBox (not a single gold Label).
var stats: VBoxContainer
var _live_attrs_key := ""
var cache: Dictionary = {}
var potion_until: Dictionary = {}
var potion_counts: Array[int] = [0, 0]
var potion_wait: Array[float] = [0.0, 0.0]
## F1: keep refs so layout() can adapt chrome / body for short viewports.
var main_box: VBoxContainer
var header_wrap: Control
var body_scroll: ScrollContainer
var list_market: Button
var favorite: Button
var discard: Button
var discard_confirm: ConfirmationDialog
var buttons_row: HBoxContainer
var flow_overlay: ColorRect
var _flow_mat: ShaderMaterial
var dual_row: HBoxContainer
var req_col: VBoxContainer
var misc_col: VBoxContainer
var _body_height_set := false
var _body_w := 0.0
const DETAIL_BG := Color(0.055, 0.052, 0.048, 0.98)
## Nine-patch border + safe content inset (512² sculpted rim ~22px).
const DETAIL_FRAME_MARGIN := 24
const DETAIL_CONTENT_MARGIN := 30
const FLOW_PAD := 6.0
const FLOW_SHADER_PATH := "res://shaders/detail_border_flow.gdshader"
const SUBTITLE_ORANGE := Color(1.0, 0.55, 0.22, 1.0)
const BTN_GOLD := Color(0.62, 0.42, 0.14, 1.0)
const BTN_RED := Color(0.72, 0.14, 0.14, 1.0)

## Catalog has no grade/tier field — leave empty rather than inventing copy.
func _subtitle_text(item: Dictionary) -> String:
	if not item.has("score"):
		return ""
	var score := int(item.score)
	if not item.has("scoreDelta"):
		return "已穿戴 · 评分 %d" % score
	var delta := int(item.scoreDelta)
	var change := "↑ +%d" % delta if delta > 0 else ("↓ %d" % delta if delta < 0 else "持平")
	return "评分 %d  ·  当前 %d  %s" % [score, score - delta, change]

func _detail_panel_style() -> StyleBoxTexture:
	var box := MuTheme.panel_style()
	# Content must sit inside ornate frame — 14px left text under gold filigree.
	box.set_content_margin_all(DETAIL_CONTENT_MARGIN)
	return box

func _flat_btn_box(bg: Color, mul: float) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(clampf(bg.r * mul, 0.0, 1.0), clampf(bg.g * mul, 0.0, 1.0), clampf(bg.b * mul, 0.0, 1.0), bg.a)
	s.set_corner_radius_all(6)
	s.set_content_margin_all(8)
	s.border_width_left = 1
	s.border_width_top = 1
	s.border_width_right = 1
	s.border_width_bottom = 1
	s.border_color = Color(1.0, 0.88, 0.45, 0.55)
	return s

func _apply_btn_colors(btn: Button, bg: Color, fg: Color) -> void:
	btn.add_theme_stylebox_override("normal", _flat_btn_box(bg, 1.0))
	btn.add_theme_stylebox_override("hover", _flat_btn_box(bg, 1.12))
	btn.add_theme_stylebox_override("pressed", _flat_btn_box(bg, 0.88))
	btn.add_theme_color_override("font_color", fg)
	btn.add_theme_color_override("font_hover_color", fg)
	btn.add_theme_color_override("font_pressed_color", fg)

func _setup_flow_overlay() -> void:
	flow_overlay = ColorRect.new()
	flow_overlay.name = "DetailFlow"
	flow_overlay.mouse_filter = MOUSE_FILTER_IGNORE
	flow_overlay.color = Color(1, 1, 1, 1)
	var shader: Shader = null
	if ResourceLoader.exists(FLOW_SHADER_PATH):
		shader = load(FLOW_SHADER_PATH) as Shader
	if shader != null:
		_flow_mat = ShaderMaterial.new()
		_flow_mat.shader = shader
		# Animated golden border shimmer + outer aura halo along frame rim.
		_flow_mat.set_shader_parameter("border_uv", 0.022)
		_flow_mat.set_shader_parameter("glow_uv", 0.012)
		_flow_mat.set_shader_parameter("speed", 0.95)
		_flow_mat.set_shader_parameter("band_width", 0.08)
		_flow_mat.set_shader_parameter("intensity", 0.20)
		_flow_mat.set_shader_parameter("purple_mix", 0.05)
		_flow_mat.set_shader_parameter("gold_color", Color(1.0, 0.88, 0.36, 1.0))
		flow_overlay.material = _flow_mat
	flow_overlay.visible = false
	veil.add_child(flow_overlay)

func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	stats = VBoxContainer.new()
	stats.name = "LiveAttrs"
	stats.mouse_filter = MOUSE_FILTER_IGNORE
	stats.add_theme_constant_override("separation", 2)
	add_child(stats)
	veil = ColorRect.new()
	# Keep the full-screen input shield, but paint around the bag when docked.
	veil.color = Color.TRANSPARENT
	veil.draw.connect(_draw_detail_veil)
	veil.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	veil.gui_input.connect(func(e: InputEvent) -> void:
		if (e is InputEventMouseButton and e.pressed) or (e is InputEventScreenTouch and e.pressed):
			close())
	add_child(veil)
	# F1: opaque fill under StyleBoxTexture panel (frame center is translucent;
	# without this, equip PanelHost stats bleed through and look like overlapping rows).
	panel_bg = ColorRect.new()
	panel_bg.name = "DetailPanelBg"
	panel_bg.mouse_filter = MOUSE_FILTER_IGNORE
	panel_bg.color = DETAIL_BG
	veil.add_child(panel_bg)
	panel = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _detail_panel_style())
	veil.add_child(panel)
	crest_art = TextureRect.new()
	crest_art.name = "DetailCrest"
	crest_art.mouse_filter = MOUSE_FILTER_IGNORE
	crest_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	crest_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	crest_art.texture = _chrome_tex("panel_crest_top.png")
	crest_art.visible = false
	veil.add_child(crest_art)
	_setup_flow_overlay()
	main_box = VBoxContainer.new()
	main_box.add_theme_constant_override("separation", 6)
	panel.add_child(main_box)
	# B5: ornamental header band behind the icon/title row (missing PNG → skip).
	header_wrap = Control.new()
	header_wrap.name = "HeaderWrap"
	header_wrap.custom_minimum_size = Vector2(0, 72)
	header_wrap.size_flags_horizontal = SIZE_EXPAND_FILL
	main_box.add_child(header_wrap)
	header_art = TextureRect.new()
	header_art.name = "DetailHeader"
	header_art.mouse_filter = MOUSE_FILTER_IGNORE
	header_art.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	header_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	header_art.stretch_mode = TextureRect.STRETCH_SCALE
	header_art.texture = MuTheme.chrome_tex("dark/header_bar.png")
	header_art.modulate = Color(0.65, 0.16, 0.12)
	header_art.visible = header_art.texture != null
	header_wrap.add_child(header_art)
	var row := HBoxContainer.new()
	row.name = "HeaderRow"
	row.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	# Corner gem / scrollwork: pull row further left so the close circle clears it.
	# Compact (844) tightens further in _apply_compact_chrome.
	row.offset_right = -96.0
	row.add_theme_constant_override("separation", 12)
	header_wrap.add_child(row)
	# Fixed icon slot so the texture cannot spill over the title.
	var icon_slot := Control.new()
	icon_slot.name = "IconSlot"
	icon_slot.custom_minimum_size = Vector2(64, 64)
	icon_slot.clip_contents = true
	icon_slot.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(icon_slot)
	icon = TextureRect.new()
	icon.name = "ItemIcon"
	icon.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = MOUSE_FILTER_IGNORE
	icon_slot.add_child(icon)
	var title_col := VBoxContainer.new()
	title_col.name = "TitleCol"
	title_col.size_flags_horizontal = SIZE_EXPAND_FILL
	title_col.size_flags_vertical = SIZE_SHRINK_CENTER
	title_col.add_theme_constant_override("separation", 0)
	row.add_child(title_col)
	title = Label.new()
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	title.clip_text = false
	title.autowrap_mode = TextServer.AUTOWRAP_OFF
	title.add_theme_color_override("font_color", hud.MuTheme.TEXT_GOLD)
	# B5 fixup (Muse acceptance): title sits on the sapphire header art —
	# dark outline keeps gold/green names readable over the ornament.
	title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	title.add_theme_constant_override("outline_size", 6)
	title_col.add_child(title)
	subtitle = Label.new()
	subtitle.name = "DetailSubtitle"
	subtitle.size_flags_horizontal = SIZE_EXPAND_FILL
	subtitle.add_theme_color_override("font_color", SUBTITLE_ORANGE)
	subtitle.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	subtitle.add_theme_constant_override("outline_size", 3)
	subtitle.add_theme_font_size_override("font_size", hud.MuTheme.FS_SMALL)
	subtitle.visible = false
	title_col.add_child(subtitle)
	stars_label = Label.new()
	stars_label.name = "DetailStars"
	stars_label.size_flags_horizontal = SIZE_EXPAND_FILL
	stars_label.add_theme_color_override("font_color", hud.MuTheme.GOLD_HI)
	stars_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	stars_label.add_theme_constant_override("outline_size", 3)
	stars_label.add_theme_font_size_override("font_size", hud.MuTheme.FS_SMALL)
	stars_label.visible = false
	title_col.add_child(stars_label)
	enhance_badge = TextureRect.new()
	enhance_badge.name = "EnhanceBadge"
	enhance_badge.custom_minimum_size = Vector2(28, 28)
	enhance_badge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	enhance_badge.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	enhance_badge.texture = _chrome_tex("badge_enhance.png")
	enhance_badge.visible = false
	enhance_badge.modulate = hud.MuTheme.ATTR_ENHANCE
	enhance_badge.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(enhance_badge)
	favorite = Button.new()
	favorite.tooltip_text = "本机收藏同款，防止出售、回收、分解和丢弃"
	favorite.custom_minimum_size = Vector2(42, 42)
	favorite.size_flags_vertical = SIZE_SHRINK_CENTER
	favorite.add_theme_font_size_override("font_size", 23)
	favorite.add_theme_color_override("font_color", MuTheme.GOLD_HI)
	favorite.pressed.connect(func():
		var item := item_at(selected)
		if not item.is_empty():
			GameApp.toggle_favorite(int(item.tplId))
			show_item(selected))
	row.add_child(favorite)
	close_x = Button.new()
	close_x.text = "✕"
	MuTheme.apply_close_button(close_x)
	close_x.custom_minimum_size = Vector2(36, 36)
	close_x.size_flags_vertical = SIZE_SHRINK_CENTER
	close_x.add_theme_font_size_override("font_size", hud.MuTheme.FS_SMALL)
	close_x.pressed.connect(close)
	row.add_child(close_x)
	attr_divider = Panel.new()
	attr_divider.name = "AttrDivider"
	attr_divider.custom_minimum_size = Vector2(0, 12)
	attr_divider.size_flags_horizontal = SIZE_EXPAND_FILL
	# Horizontal nine-slice: tip margins fixed, crest not flattened by STRETCH_SCALE.
	attr_divider.add_theme_stylebox_override("panel", hud.MuTheme.attr_divider_style())
	attr_divider.visible = _chrome_tex("attr_divider.png") != null
	attr_divider.mouse_filter = MOUSE_FILTER_IGNORE
	main_box.add_child(attr_divider)
	# F1: scroll body so tall attr lists stay inside short viewports (844×390).
	body_scroll = ScrollContainer.new()
	body_scroll.name = "BodyScroll"
	body_scroll.size_flags_horizontal = SIZE_EXPAND_FILL
	body_scroll.size_flags_vertical = SIZE_SHRINK_BEGIN
	body_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	main_box.add_child(body_scroll)
	body = VBoxContainer.new()
	body.size_flags_horizontal = SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 4)
	body_scroll.add_child(body)
	buttons_row = HBoxContainer.new()
	buttons_row.add_theme_constant_override("separation", 8)
	main_box.add_child(buttons_row)
	# Primary action (装备/使用/卸下) is the gold expand-fill CTA; enhance is secondary.
	action = Button.new()
	action.custom_minimum_size.y = 48
	action.size_flags_horizontal = SIZE_EXPAND_FILL
	MuTheme.apply_chrome_button(action, "primary")
	action.pressed.connect(activate)
	buttons_row.add_child(action)
	discard = Button.new()
	discard.text = "丢弃"
	discard.custom_minimum_size = Vector2(68, 48)
	MuTheme.apply_chrome_button(discard, "destructive")
	discard.pressed.connect(request_discard)
	buttons_row.add_child(discard)
	list_market = Button.new()
	list_market.text = "上架"
	list_market.custom_minimum_size = Vector2(68, 48)
	MuTheme.apply_chrome_button(list_market, "secondary")
	list_market.pressed.connect(func() -> void: hud.open_market(selected))
	buttons_row.add_child(list_market)
	enhance = Button.new()
	enhance.text = "强化"
	enhance.custom_minimum_size = Vector2(68, 48)
	MuTheme.apply_chrome_button(enhance, "secondary")
	enhance.pressed.connect(_on_enhance_pressed)
	buttons_row.add_child(enhance)
	gems = Button.new()
	gems.text = "宝石"
	MuTheme.apply_chrome_button(gems, "secondary")
	gems.pressed.connect(_open_gems)
	buttons_row.add_child(gems)
	# Dye: visible for equippable items (bag or worn).
	dye = Button.new()
	dye.text = "染色"
	dye.custom_minimum_size = Vector2(68, 48)
	MuTheme.apply_chrome_button(dye, "secondary")
	dye.pressed.connect(_on_dye_pressed)
	buttons_row.add_child(dye)
	# Bottom red「关闭」removed — header ✕ + veil/outside already dismiss.
	cancel = null
	close()

func texture(tpl: int) -> Texture2D:
	if not cache.has(tpl) and ServerRules.item_data(tpl).has("gem"):
		cache[tpl] = preload("res://scripts/ui/gem_panel.gd").icon_for(tpl)
	if not cache.has(tpl):
		var path := "res://assets/ui/icons/item_%d.png" % tpl
		var pref = hud.get_node_or_null("UiPrefetch") if hud else null
		if pref and pref.has_method("take_texture"):
			cache[tpl] = pref.take_texture(path)
		else:
			cache[tpl] = load(path) if ResourceLoader.exists(path) else null
	return cache[tpl]

## B5: load chrome ornament; missing / unimported → null (no error spam / no black panel).
func _chrome_tex(file_name: String) -> Texture2D:
	var path := "res://assets/ui/chrome/%s" % file_name
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	var abs_path := ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(abs_path):
		var img := Image.load_from_file(abs_path)
		if img != null and not img.is_empty():
			return ImageTexture.create_from_image(img)
	return null

func item_at(index: int) -> Dictionary:
	return GameApp.inventory.bag.get(index,{}) if index < 80 else GameApp.inventory.equip.get(hud.EQUIP_KEYS[index-80],{})

func show_item(index: int) -> void:
	var item := item_at(index)
	if item.is_empty():
		close()
		return
	selected = index
	var tpl := int(item.tplId)
	icon.texture = texture(tpl)
	var info := ItemAttrView.title_info(item)
	title.text = str(info.text)
	title.add_theme_color_override("font_color", info.color)
	var sub := _subtitle_text(item)
	if subtitle != null:
		var diff := int(item.get("scoreDelta", 0))
		subtitle.add_theme_color_override("font_color", Color("8ff5ab") if diff > 0 else (Color("ff9280") if diff < 0 else hud.MuTheme.GOLD_HI))
		subtitle.text = sub
		subtitle.visible = not sub.is_empty()
	var lvl := int(item.get("lvl", 0))
	if stars_label != null:
		var is_eq := str(ServerRules.item_data(tpl).get("type", "")) == "equip"
		if is_eq:
			var star_cnt := 2
			if ItemAttrView.has_excellent_option(item):
				star_cnt = 5
			elif lvl >= 7:
				star_cnt = 4
			elif lvl >= 3:
				star_cnt = 3
			stars_label.text = "★".repeat(star_cnt) + "☆".repeat(5 - star_cnt)
			stars_label.visible = true
		else:
			stars_label.visible = false
	if enhance_badge != null:
		enhance_badge.visible = enhance_badge.texture != null and lvl >= 1
		if enhance_badge.visible:
			enhance_badge.modulate = hud.MuTheme.ATTR_ENHANCE if lvl < 7 else hud.MuTheme.ATTR_ENHANCE
			if ItemAttrView.has_excellent_option(item):
				enhance_badge.modulate = hud.MuTheme.ATTR_EXCELLENT
	gems.visible = item.has("gemSlots") or ServerRules.item_data(tpl).has("gem")
	favorite.text = "★" if GameApp.inventory.locked(item) else "☆"
	discard.disabled = GameApp.inventory.locked(item)
	discard.visible = index < 80
	list_market.visible = index < 80
	_rebuild_body(item, index >= 80)
	var vp: Vector2 = hud._vp()
	var margin := 12.0 if vp.y <= 420.0 else 16.0
	var panel_w := minf(510.0, vp.x - margin * 2.0)
	_body_w = maxf(80.0, panel_w - float(DETAIL_CONTENT_MARGIN) * 2.0 - 8.0)
	_body_height_set = false
	action.text = "卸下" if index >= 80 else ("使用" if ServerRules.item_type(tpl) in ["hp","mp","treasure"] else "装备")
	# Activate CTA: gold when actionable; mute copy when nothing to do.
	var can_act := not (index < 80 and ServerRules.item_type(tpl) == "")
	action.disabled = not can_act
	action.visible = true
	if can_act:
		_apply_btn_colors(action, BTN_GOLD, Color(1.0, 0.96, 0.85))
	else:
		action.text = "暂无可用操作"
	# P2-1: keep the primary chrome face so the CTA reads as gold main button.
	action.add_theme_stylebox_override("normal", MuTheme.button_box("primary"))
	action.add_theme_stylebox_override("hover", MuTheme.button_box("hover"))
	action.add_theme_stylebox_override("pressed", MuTheme.button_box("pressed"))
	action.add_theme_stylebox_override("focus", MuTheme.button_box("primary"))
	# Enhance: visible for equip in bag or worn; C2S still bag-index only (toast if worn).
	if enhance:
		enhance.text = "附魔" if selected >= 80 and hud.EQUIP_KEYS[selected-80] == "weapon" else "强化"
		enhance.visible = ServerRules.item_data(tpl).get("type","") == "equip"
		enhance.disabled = false
	# Dye: visible for equippable items only; worn gear can be dyed too (server-side decides).
	if dye:
		dye.visible = ServerRules.item_data(tpl).get("type","") == "equip"
		dye.disabled = false
	veil.show()
	veil.move_to_front()
	if flow_overlay != null:
		flow_overlay.visible = true
		flow_overlay.move_to_front()
	layout()
	_redraw_slots()
	if hud and hud.has_method("_sync_panel_close_button_visibility"):
		hud._sync_panel_close_button_visibility()

func _is_right_col_row(row: Dictionary) -> bool:
	var kind := str(row.kind)
	var text := str(row.text)
	if kind == "meta":
		return true
	if text.begins_with("职业"):
		return true
	return false

func _is_left_col_row(row: Dictionary) -> bool:
	var kind := str(row.kind)
	if kind in ["req", "req_fail"] and not _is_right_col_row(row):
		return true
	return false

func _rebuild_body(item: Dictionary, removing: bool) -> void:
	# Free immediately so probes reading body_plain() in the same frame see only new rows.
	while body.get_child_count() > 0:
		var child: Node = body.get_child(0)
		body.remove_child(child)
		child.free()
	# dual_row lives in main_box (pinned above buttons_row since the #169
	# fix), NOT in body — free the old one too, or every rebuild appends
	# another copy and the panel grows unboundedly.
	if dual_row != null and is_instance_valid(dual_row):
		main_box.remove_child(dual_row)
		dual_row.free()
	dual_row = null
	req_col = null
	misc_col = null
	var left_rows: Array = []
	var right_rows: Array = []
	for row in ItemAttrView.build_rows(item):
		if _is_left_col_row(row):
			left_rows.append(row)
		elif _is_right_col_row(row):
			right_rows.append(row)
		else:
			# Keep base/enhance/add/socket/excellent/set as direct Labels for colour probes.
			_add_body_line(str(row.text), row.color)
	for drow in delta_rows(item, removing):
		_add_body_line(str(drow.text), drow.color)
	if not left_rows.is_empty() or not right_rows.is_empty():
		dual_row = HBoxContainer.new()
		dual_row.name = "DualCols"
		dual_row.size_flags_horizontal = SIZE_EXPAND_FILL
		dual_row.add_theme_constant_override("separation", 16)
		req_col = VBoxContainer.new()
		req_col.name = "ReqCol"
		req_col.size_flags_horizontal = SIZE_EXPAND_FILL
		req_col.add_theme_constant_override("separation", 4)
		misc_col = VBoxContainer.new()
		misc_col.name = "MiscCol"
		misc_col.size_flags_horizontal = SIZE_EXPAND_FILL
		misc_col.add_theme_constant_override("separation", 4)
		dual_row.add_child(req_col)
		dual_row.add_child(misc_col)
		main_box.add_child(dual_row)
		# Place dual_row between body_scroll and buttons_row so it's NOT inside
		# body_scroll's scrolling viewport and can't overlap buttons_row.
		var bs_idx = -1
		for i in range(main_box.get_child_count()):
			if main_box.get_child(i) == body_scroll:
				bs_idx = i
				break
		if bs_idx >= 0:
			main_box.move_child(dual_row, bs_idx + 1)
		for row2 in left_rows:
			_add_col_line(req_col, str(row2.text), row2.color)
		for row3 in right_rows:
			_add_col_line(misc_col, str(row3.text), row3.color)

func _add_col_line(col: VBoxContainer, text: String, color: Color) -> void:
	var line := Label.new()
	line.text = text
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.size_flags_horizontal = SIZE_EXPAND_FILL
	line.add_theme_font_size_override("font_size", _body_font_size())
	line.add_theme_constant_override("line_spacing", 2)
	line.add_theme_color_override("font_color", color)
	col.add_child(line)

func _add_body_line(text: String, color: Color) -> void:
	var line := Label.new()
	line.text = text
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.size_flags_horizontal = SIZE_EXPAND_FILL
	line.add_theme_font_size_override("font_size", _body_font_size())
	line.add_theme_constant_override("line_spacing", 2)
	line.add_theme_color_override("font_color", color)
	body.add_child(line)

## F1: short phone landscape uses FS_SMALL so rows keep readable gaps inside 390px height.
func _body_font_size() -> int:
	var vp: Vector2 = hud._vp() if hud else Vector2(1280, 720)
	return hud.MuTheme.FS_SMALL if vp.y <= 420.0 else hud.MuTheme.FS_BODY

func _is_compact_vp() -> bool:
	var vp: Vector2 = hud._vp() if hud else Vector2(1280, 720)
	return vp.y <= 420.0

func _collect_labels(node: Node, parts: PackedStringArray) -> void:
	if node is Label:
		parts.append((node as Label).text)
	for child in node.get_children():
		_collect_labels(child, parts)

## Joined body labels for probes that previously read body.text.
## dual_row lives outside body (pinned above buttons_row since the #169
## fix), but its requirement rows are still part of the detail text.
func body_plain() -> String:
	var parts: PackedStringArray = []
	_collect_labels(body, parts)
	if dual_row != null:
		_collect_labels(dual_row, parts)
	return "\n".join(parts)

## X9: compare this piece to the worn slot using server catalog fields only.
## Format: 当前：攻 30 → 新：攻 42（+12）. Missing fields are omitted (no client estimate).
func delta_text(item: Dictionary, removing: bool = false) -> String:
	var parts: PackedStringArray = []
	for row in delta_rows(item, removing):
		parts.append(str(row.text))
	return "\n".join(parts)

## Coloured X9 delta rows: positive green, negative red, zero muted.
func delta_rows(item: Dictionary, removing: bool = false) -> Array:
	var result: Array = []
	var data := ServerRules.item_data(int(item.get("tplId", 0)))
	if str(data.get("type", "")) != "equip":
		return result
	var worn: Dictionary = GameApp.inventory.equip.get(str(data.get("slot", "")), {})
	var previous := ServerRules.item_data(int(worn.get("tplId", 0)))
	var cur_data := data if removing else previous
	var new_data := {} if removing else data
	if not removing:
		for change in item.get("setChanges", []):
			var signum := 1 if int(change.after) > int(change.before) else -1
			result.append(_delta_row(ItemAttrView.set_change_text(change), signum))
	var focus := data
	if _has_atk_field(focus):
		var cur_v := _atk_of(cur_data)
		var new_v := _atk_of(new_data)
		var diff := new_v - cur_v
		result.append(_delta_row("当前：攻 %d → 新：攻 %d（%+d）" % [cur_v, new_v, diff], diff))
	if focus.has("def"):
		var cur_d := int(cur_data.def) if cur_data.has("def") else 0
		var new_d := int(new_data.def) if new_data.has("def") else 0
		var diff_d := new_d - cur_d
		result.append(_delta_row("当前：防 %d → 新：防 %d（%+d）" % [cur_d, new_d, diff_d], diff_d))
	if focus.has("matk"):
		var cur_m := int(cur_data.matk) if cur_data.has("matk") else 0
		var new_m := int(new_data.matk) if new_data.has("matk") else 0
		var diff_m := new_m - cur_m
		result.append(_delta_row("当前：魔攻 %d → 新：魔攻 %d（%+d）" % [cur_m, new_m, diff_m], diff_m))
	return result

func _delta_row(text: String, diff: int) -> Dictionary:
	var kind := "delta_flat"
	if diff > 0:
		kind = "delta_up"
	elif diff < 0:
		kind = "delta_down"
	return {"text": text, "color": ItemAttrView.color_for_kind(kind), "kind": kind}

static func _has_atk_field(data: Dictionary) -> bool:
	return data.has("atkMax") or data.has("atkMin") or data.has("atk")

## Same priority as X8 / AttrSync dmgMax: atkMax → atkMin → atk → 0.
static func _atk_of(data: Dictionary) -> int:
	if data.has("atkMax"):
		return int(data.atkMax)
	if data.has("atkMin"):
		return int(data.atkMin)
	if data.has("atk"):
		return int(data.atk)
	return 0

func _open_gems() -> void:
	if selected >= 80:
		GameApp.toast.emit("请先卸下装备，再从背包镶嵌宝石")
		return
	var ui = preload("res://scripts/ui/gem_panel.gd").new()
	ui.name = "GemPanel"
	ui.slot = selected
	ui.gem = int(item_at(selected).tplId)
	close()
	hud.add_child(ui)

func _on_enhance_pressed() -> void:
	if selected < 0:
		return
	# C2S_ENHANCE only accepts bag indices — worn gear must unequip first.
	if selected >= 80 and hud.EQUIP_KEYS[selected-80] != "weapon":
		GameApp.toast.emit("请先卸下装备，再从背包详情强化")
		return
	var item := item_at(selected)
	if item.is_empty() or ServerRules.item_data(int(item.get("tplId", 0))).get("type", "") != "equip":
		return
	var slot := selected
	close()
	var ui := preload("res://scripts/ui/enhance_ui.gd").new()
	hud.add_child(ui)
	if slot >= 80:
		ui.switch_element()
	else:
		ui.open_item(slot)

func activate() -> void:
	if selected < 0 or item_at(selected).is_empty():
		close()
		return
	if selected < 80:
		GameApp.activate_bag_slot(selected)
	else:
		GameApp.send_unequip(hud.EQUIP_KEYS[selected-80])
	close()

func close() -> void:
	var had := selected >= 0
	selected = -1
	_body_height_set = false
	if veil:
		veil.hide()
	if crest_art:
		crest_art.visible = false
	if flow_overlay:
		flow_overlay.visible = false
	if had:
		_redraw_slots()
	if hud and hud.has_method("_sync_panel_close_button_visibility"):
		hud._sync_panel_close_button_visibility()

# X5: selection is visual only; the slot grid is drawn by the HUD canvas.
func _redraw_slots() -> void:
	if hud == null:
		return
	var canvas = hud.get("_panel_layer")
	if canvas is CanvasItem:
		canvas.queue_redraw()
	hud.queue_redraw()

func stat_text() -> String:
	# Probe-facing joined string (bag_equip_verify / ui_redesign_verify).
	var parts: PackedStringArray = []
	for row in live_attr_rows():
		parts.append(str(row.text))
	return "\n".join(parts)

## B3: ordered live-attr rows for the equip panel footer.
func live_attr_rows() -> Array:
	var rows: Array = []
	var a: Dictionary = GameApp.latest_attrs
	if not a.is_empty():
		rows.append({"text": "实时属性 · Lv.%d" % int(a.get("level", 0)), "color": MuTheme.TEXT_GOLD, "kind": "header"})
		# Keep legacy joined forms in probe string via dedicated lines that still
		# contain "攻击 N  防御 N" / "HP a/b" substrings when flattened.
		rows.append({"text": "攻击 %d  防御 %d  魔攻 %d" % [int(a.get("atk", 0)), int(a.get("def", 0)), int(a.get("matk", 0))], "color": MuTheme.ATTR_BASE, "kind": "live"})
		rows.append({"text": "HP %d/%d" % [int(a.get("hp", 0)), int(a.get("maxHp", 0))], "color": MuTheme.ATTR_BASE, "kind": "live"})
		rows.append({"text": "MP %d/%d" % [int(a.get("mp", 0)), int(a.get("maxMp", 0))], "color": MuTheme.ATTR_BASE, "kind": "live"})
		return rows
	# U10: offline table tip only while offline AND in a debug build (never online / release).
	if not GameApp.offline or hud == null or not hud._is_debug_build():
		return rows
	var totals := {"atkMin": 0, "atkMax": 0, "def": 0, "matk": 0}
	for item in GameApp.inventory.equip.values():
		var d := ServerRules.item_data(int(item.get("tplId", 0)))
		for key in totals:
			totals[key] += int(d.get(key, 0))
	rows.append({"text": "离线 · 仅装备基础表合计", "color": MuTheme.TEXT_GOLD, "kind": "header"})
	rows.append({"text": "攻击 %d–%d  防御 %d  魔攻 %d" % [totals.atkMin, totals.atkMax, totals.def, totals.matk], "color": MuTheme.ATTR_BASE, "kind": "live"})
	rows.append({"text": "等级 / HP / MP：等待服务器同步", "color": MuTheme.ATTR_REQ_OK, "kind": "live"})
	return rows

## Capture body height at the real column width so ScrollContainer can compute
## a scroll range and show the scrollbar when content exceeds body_budget.
## Set once per detail open.
func _capture_body_height() -> void:
	if body == null or _body_height_set:
		return
	var body_natural := body.get_combined_minimum_size().y
	body.custom_minimum_size = Vector2(_body_w, body_natural)
	_body_height_set = true

## One shared docking calculation for the HUD bag rect and this popup. Keep
## the bag centered when possible; otherwise move it only far enough to fit
## the detail on the side requiring the smaller displacement (right on ties).
func bag_detail_dock(bag: Rect2) -> Dictionary:
	if hud._vp().x < 1100.0 or hud._panel != "bag" or selected < 0 or not is_visible_in_tree() or not veil.visible:
		return {}
	var safe: Rect2 = hud._safe_rect()
	var gap := 14.0
	var detail_w := 510.0
	var bounds := safe.grow(-16.0)
	if bounds.size.x < bag.size.x + gap + detail_w:
		return {}
	var right_x := minf(bag.position.x, bounds.end.x - detail_w - gap - bag.size.x)
	var left_x := maxf(bag.position.x, bounds.position.x + detail_w + gap)
	var on_right := absf(right_x - bag.position.x) <= absf(left_x - bag.position.x)
	bag.position.x = right_x if on_right else left_x
	return {"bag": bag, "detail_x": bag.end.x + gap if on_right else bag.position.x - gap - detail_w}

func _draw_detail_veil() -> void:
	var shade := Color(0, 0, 0, 0.65)
	var screen := Rect2(Vector2.ZERO, hud._vp())
	var dock := bag_detail_dock(hud._panel_rect(hud._vp()))
	if dock.is_empty():
		veil.draw_rect(screen, shade)
		return
	var bag: Rect2 = dock.bag
	veil.draw_rect(Rect2(Vector2.ZERO, Vector2(screen.size.x, bag.position.y)), shade)
	veil.draw_rect(Rect2(Vector2(0, bag.end.y), Vector2(screen.size.x, screen.size.y - bag.end.y)), shade)
	veil.draw_rect(Rect2(Vector2(0, bag.position.y), Vector2(bag.position.x, bag.size.y)), shade)
	veil.draw_rect(Rect2(Vector2(bag.end.x, bag.position.y), Vector2(screen.size.x - bag.end.x, bag.size.y)), shade)

func layout() -> void:
	var vp: Vector2 = hud._vp()
	var r: Rect2 = hud._panel_rect(vp)
	var detail_open := selected >= 0
	# F1: hide equip live-attrs footer while the detail popup is open so it cannot
	# sit under/through the veil or collide with the centered panel on 844×390.
	# Sit below G3 (剩余点数 + 2×2) so gold headers / atk lines no longer share y=256.
	var live_y := 384.0
	if hud._equip_panel != null and hud._equip_panel.has_method("live_attrs_top"):
		live_y = float(hud._equip_panel.live_attrs_top())
	stats.position = r.position + Vector2(20, live_y)
	stats.visible = hud._panel == "equip" and not detail_open
	var key := _live_attrs_fingerprint()
	if key != _live_attrs_key or stats.get_child_count() == 0:
		_live_attrs_key = key
		_rebuild_live_attrs()
	stats.size = Vector2(maxf(160.0, r.size.x - 40.0), 0)
	_apply_compact_chrome()
	var margin := 12.0 if _is_compact_vp() else 16.0
	var panel_w := minf(510.0, vp.x - margin * 2.0)
	var max_h := maxf(120.0, vp.y - margin * 2.0)
	var chrome := _popup_chrome_height()
	var btn_h := 44.0 if _is_compact_vp() else 48.0
	var header_h := header_wrap.custom_minimum_size.y
	var div_h := attr_divider.custom_minimum_size.y if attr_divider and attr_divider.visible else 0.0
	var sep_h := float(main_box.get_theme_constant("separation")) * 3.0
	if body_scroll != null and body != null:
		var body_budget := maxf(48.0, max_h - chrome - btn_h)
		# Panel size is clamped to its combined minimum, so a body_budget
		# that leaves the panel minimum above max_h can never fit (844×390:
		# panel min was 404 vs max_h 366, frame bottom cut off). The body is
		# scrollable by design, so shrink its viewport until the whole panel
		# fits; layout() runs every frame, so this converges in 1-2 frames.
		var non_body_min := panel.get_combined_minimum_size().y - body_scroll.custom_minimum_size.y
		body_budget = minf(body_budget, maxf(48.0, max_h - non_body_min))
		# Width must be set so labels wrap at the real column width before measuring height.
		var body_w := maxf(80.0, panel_w - float(DETAIL_CONTENT_MARGIN) * 2.0 - 8.0)
		body.custom_minimum_size = Vector2(body_w, 0)
		# Measure natural height after width propagates; let ScrollContainer
		# compute scroll range when body content exceeds body_budget.
		call_deferred("_capture_body_height")
		body_scroll.custom_minimum_size = Vector2(0, body_budget)
		# dual_row is now a sibling between body_scroll and buttons_row.
		# Estimate its height for panel sizing (actual will be computed by layout).
		var dual_h := 0.0
		if dual_row != null:
			dual_h = dual_row.get_combined_minimum_size().y
		var panel_h := header_h + div_h + body_budget + dual_h + btn_h + sep_h
		panel_h = clampf(panel_h, 120.0, max_h)
		panel.size = Vector2(panel_w, panel_h)
		# body_scroll recalculates on next _process via custom_minimum_size change
	var pos := (vp - panel.size) * 0.5
	pos.x = clampf(pos.x, margin, maxf(margin, vp.x - panel.size.x - margin))
	pos.y = clampf(pos.y, margin, maxf(margin, vp.y - panel.size.y - margin))
	var dock := bag_detail_dock(r)
	veil.queue_redraw()
	if not dock.is_empty():
		var safe: Rect2 = hud._safe_rect()
		pos.x = float(dock.detail_x)
		pos.y = clampf(pos.y, safe.position.y + margin, maxf(safe.position.y + margin, safe.end.y - panel.size.y - margin))
	panel.position = pos
	if panel_bg != null:
		var inset := float(DETAIL_CONTENT_MARGIN) * 0.55
		panel_bg.position = panel.position + Vector2(inset, inset)
		panel_bg.size = Vector2(maxf(8.0, panel.size.x - inset * 2.0), maxf(8.0, panel.size.y - inset * 2.0))
		panel_bg.color = DETAIL_BG
	if flow_overlay != null:
		flow_overlay.visible = detail_open
		if detail_open:
			flow_overlay.position = panel.position - Vector2(FLOW_PAD, FLOW_PAD)
			flow_overlay.size = panel.size + Vector2(FLOW_PAD, FLOW_PAD) * 2.0
	if crest_art != null:
		var show_crest := detail_open and crest_art.texture != null and not _is_compact_vp()
		crest_art.visible = show_crest
		if show_crest:
			var cw := clampf(panel.size.x * 0.34, 96.0, 148.0)
			var ch := cw * (224.0 / 512.0)
			crest_art.size = Vector2(cw, ch)
			crest_art.position = Vector2(panel.position.x + (panel.size.x - cw) * 0.5, maxf(2.0, panel.position.y - ch * 0.50))
			crest_art.move_to_front()

func _live_attrs_fingerprint() -> String:
	if not stats.visible:
		return "hidden"
	var parts: PackedStringArray = [str(selected), stat_text()]
	if selected >= 0:
		parts.append(delta_text(item_at(selected), selected >= 80))
		if selected >= 80:
			var piece := item_at(selected)
			parts.append(ItemAttrView.compact_text(piece))
			parts.append(str(ItemAttrView.title_info(piece).text))
	return "|".join(parts)

func _rebuild_live_attrs() -> void:
	while stats.get_child_count() > 0:
		var child: Node = stats.get_child(0)
		stats.remove_child(child)
		child.free()
	if not stats.visible:
		return
	# Selected equipped piece: B1 rows above totals (detail popup also shows the same set).
	if selected >= 80:
		var piece := item_at(selected)
		if not piece.is_empty():
			var info := ItemAttrView.title_info(piece)
			_add_live_line(str(info.text), info.color, "header")
			for row in ItemAttrView.build_rows(piece):
				var kind := str(row.kind)
				if kind in ["enhance", "add", "socket", "excellent", "base"]:
					_add_live_line(str(row.text), row.color, kind)
			for drow in delta_rows(piece, true):
				_add_live_line(str(drow.text), drow.color, drow.kind)
	elif selected >= 0:
		for drow in delta_rows(item_at(selected), false):
			_add_live_line(str(drow.text), drow.color, drow.kind)
	for row in live_attr_rows():
		_add_live_line(str(row.text), row.color, str(row.kind))

func _add_live_line(text: String, color: Color, kind: String = "") -> void:
	var line := Label.new()
	line.text = text
	line.mouse_filter = MOUSE_FILTER_IGNORE
	line.autowrap_mode = TextServer.AUTOWRAP_OFF
	line.add_theme_font_size_override("font_size", hud.MuTheme.FS_SMALL)
	line.add_theme_constant_override("line_spacing", 2)
	line.add_theme_color_override("font_color", color)
	# P3: 描边 + 卓越金渐变（与目标客户端颜色阶层文字对齐）。
	if kind == "excellent":
		line.add_theme_constant_override("outline_size", 2)
		line.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
		line.add_theme_color_override("font_color", hud.MuTheme.text_gradient_color(0.5))
	elif kind in ["enhance", "add", "socket", "base"]:
		line.add_theme_constant_override("outline_size", 1)
		line.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	elif kind == "header":
		line.add_theme_constant_override("outline_size", 2)
		line.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	stats.add_child(line)

func _apply_compact_chrome() -> void:
	var compact := _is_compact_vp()
	if main_box:
		main_box.add_theme_constant_override("separation", 4 if compact else 6)
	if header_wrap:
		header_wrap.custom_minimum_size = Vector2(0, 52 if compact else 72)
	var icon_slot := header_wrap.get_node_or_null("HeaderRow/IconSlot") if header_wrap else null
	if icon_slot is Control:
		(icon_slot as Control).custom_minimum_size = Vector2(48, 48) if compact else Vector2(64, 64)
	elif icon:
		icon.custom_minimum_size = Vector2(48, 48) if compact else Vector2(64, 64)
	if attr_divider:
		attr_divider.custom_minimum_size = Vector2(0, 8 if compact else 12)
	if body:
		body.add_theme_constant_override("separation", 4 if compact else 3)
		var fs := _body_font_size()
		_apply_body_font(body, fs)
	if action:
		action.custom_minimum_size.y = 44 if compact else 48
	if enhance:
		enhance.custom_minimum_size = Vector2(60 if gems.visible else (88 if compact else 96), 44 if compact else 48)
	if cancel:
		cancel.custom_minimum_size = Vector2(88 if compact else 100, 44 if compact else 48)
	var header_row := header_wrap.get_node_or_null("HeaderRow") if header_wrap else null
	if header_row is Control:
		# 844: pull close further from the green corner gem / scrollwork.
		(header_row as Control).offset_right = -120.0 if compact else -96.0
	if close_x:
		close_x.custom_minimum_size = Vector2(28, 28) if compact else Vector2(36, 36)

func _apply_body_font(node: Node, fs: int) -> void:
	if node is Label:
		(node as Label).add_theme_font_size_override("font_size", fs)
	for child in node.get_children():
		_apply_body_font(child, fs)

func _popup_chrome_height() -> float:
	var h := float(DETAIL_CONTENT_MARGIN) * 2.0
	if main_box:
		h += float(main_box.get_theme_constant("separation")) * 3.0
	if header_wrap:
		h += header_wrap.custom_minimum_size.y
	if attr_divider and attr_divider.visible:
		h += attr_divider.custom_minimum_size.y
	var btn_h := 44.0 if _is_compact_vp() else 48.0
	h += btn_h
	return h

# The server has no potion CD. A labelled 0.3s local anti-double-tap gate only;
# inventory counts always come from 1026, never decrement speculatively.
func quick_potion(tpl: int) -> void:
	var now := Time.get_ticks_msec()/1000.0
	if now < float(potion_until.get(tpl,0)):
		return
	GameApp.send_use_item(tpl)
	potion_until[tpl] = now+0.3

func _process(_delta: float) -> void:
	layout()
	if selected >= 0 and item_at(selected).is_empty():
		close()
	for j in range(2):
		var tpl := 101+j
		var count := 0
		for slot in GameApp.inventory.bag:
			var item: Dictionary = GameApp.inventory.bag[slot]
			if int(item.get("tplId",0)) == tpl:
				count += int(item.get("count",0))
		var b: Button = hud._skill_buttons[4+j]
		var remaining := maxf(0.0, float(potion_until.get(tpl,0))-Time.get_ticks_msec()/1000.0)
		# Keep the stack visible during the local guard; the pad paints both layers.
		if count != potion_counts[j] or remaining != potion_wait[j]:
			potion_counts[j] = count
			potion_wait[j] = remaining
			hud.queue_redraw()
		b.disabled = count == 0 or remaining > 0
		b.tooltip_text += " · 数量 %d（服务器同步）" % count

func _on_dye_pressed() -> void:
	if selected < 0:
		return
	var item := item_at(selected)
	if item.is_empty() or ServerRules.item_data(int(item.get("tplId", 0))).get("type", "") != "equip":
		return
	var slot_key: String = ""
	if selected >= 80:
		slot_key = hud.EQUIP_KEYS[selected - 80]
	if slot_key.is_empty():
		GameApp.toast.emit("无法确定装备部位")
		return
	# Compact preset-color picker as a modal popup.
	var popup = AcceptDialog.new()
	popup.title = "染色"
	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	vbox.add_theme_constant_override("margin_top", 12)
	vbox.add_theme_constant_override("margin_left", 12)
	vbox.add_theme_constant_override("margin_right", 12)
	vbox.add_theme_constant_override("margin_bottom", 12)
	var label = Label.new()
	label.text = "选择颜色："
	label.add_theme_font_size_override("font_size", hud.MuTheme.FS_SMALL)
	vbox.add_child(label)
	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var presets: Array[Dictionary] = [
		{"name": "神圣金", "color": Color(1.0, 0.82, 0.2, 1.0)},
		{"name": "幽魂蓝", "color": Color(0.4, 0.6, 1.0, 1.0)},
		{"name": "鲜血红", "color": Color(1.0, 0.25, 0.25, 1.0)},
		{"name": "翡翠绿", "color": Color(0.3, 0.8, 0.4, 1.0)},
		{"name": "暗紫", "color": Color(0.7, 0.4, 1.0, 1.0)},
	]
	for p in presets:
		var btn = Button.new()
		btn.text = p.name
		btn.custom_minimum_size = Vector2(80, 40)
		btn.add_theme_color_override("font_color", Color.WHITE)
		btn.add_theme_stylebox_override("normal", _flat_btn_box(p.color, 1.0))
		btn.add_theme_stylebox_override("hover", _flat_btn_box(p.color, 1.12))
		btn.add_theme_stylebox_override("pressed", _flat_btn_box(p.color, 0.88))
		btn.pressed.connect(func(): _apply_dye(p.color, slot_key))
		row.add_child(btn)
	vbox.add_child(row)
	popup.add_child(vbox)
	popup.popup_centered()

func _apply_dye(color: Color, slot_key: String) -> void:
	if slot_key.is_empty():
		GameApp.toast.emit("无法确定装备部位")
		return
	GameApp.send_dye(slot_key, color)
	close()

func request_discard() -> void:
	if selected < 0 or selected >= 80:
		return
	var item := item_at(selected).duplicate(true)
	if item.is_empty():
		return
	var slot := selected
	var count := int(item.get("count", 0))
	if discard_confirm != null:
		discard_confirm.queue_free()
	discard_confirm = ConfirmationDialog.new()
	discard_confirm.title = "确认丢弃"
	discard_confirm.dialog_text = "销毁 %s ×%d？\n整组物品将永久消失，不会掉到地面。\n不可撤销，金币不变。" % [ServerRules.item_name(int(item.get("tplId", 0))), count]
	discard_confirm.ok_button_text = "确认销毁"
	discard_confirm.cancel_button_text = "取消"
	discard_confirm.confirmed.connect(func() -> void:
		# Selection and contents may change while a confirmation is open.
		if GameApp.inventory.bag.get(slot, {}) != item:
			GameApp.toast.emit("物品已变化，请重新确认")
			return
		GameApp.send_discard(slot, count)
		close())
	hud.add_child(discard_confirm)
	discard_confirm.popup_centered(Vector2i(380, 180))
