extends RefCounted
class_name MuTheme

## Font scale (U6): TINY only for outlined badge digits; body text ≥ SMALL.
const FS_TINY := 12
const FS_SMALL := 14
const FS_BODY := 16
const FS_H2 := 20
const FS_H1 := 28
const THEME_PATH := "res://assets/ui/mu_theme.tres"
const CHROME_DIR := "res://assets/ui/chrome/"
const EQUIP_DIR := "res://assets/ui/equip/"
const FONT_SANS_PATH := "res://assets/ui/fonts/NotoSansSC-Regular.otf"
const FONT_SERIF_PATH := "res://assets/ui/fonts/NotoSerifSC-Regular.otf"
## Dark frame source cuts: 48px contains the stone/gold corner bevel.
const PANEL_ASSET_L := 48.0
const PANEL_ASSET_T := 48.0
const PANEL_ASSET_R := 48.0
const PANEL_ASSET_B := 48.0
## Godot StyleBoxTexture margins are absolute screen px; preserve crisp filigree
## corners while keeping generous interior room for panel content.
const PANEL_MARGIN := 24
const PANEL_CONTENT_MARGIN := 28
const BTN_MARGIN_L := 136.0
const BTN_MARGIN_T := 76.0
const BTN_MARGIN_R := 136.0
const BTN_MARGIN_B := 76.0
## Screen-px top margin after slice scale — keeps a warm vintage face on ~44–110px buttons.
const BTN_SCREEN_T := 10.0
const TITLE_BAR_ASSET_L := 39.0
const TITLE_BAR_ASSET_R := 38.0
const TITLE_BAR_ASSET_H := 152.0
const TITLE_BAR_ASSET_W := 1024.0
const TITLE_BAR_H := 44.0
const SLOT_EMPTY_L := 66.0
const SLOT_EMPTY_T := 69.0
const SLOT_EMPTY_R := 66.0
const SLOT_EMPTY_B := 67.0
const SLOT_SELECTED_L := 66.0
const SLOT_SELECTED_T := 68.0
const SLOT_SELECTED_R := 66.0
const SLOT_SELECTED_B := 68.0
## Bag/equip slots are ~44–56px; raw asset cuts (~66) must scale down like the panel.
const SLOT_SCREEN_MARGIN := 8.0
## Nano Batch2 horizontal bars — capsule end radius ≈ half asset height.
const BAR_FILL_ASSET_L := 79.0
const BAR_FILL_ASSET_R := 79.0
const BAR_TRACK_ASSET_L := 70.0
const BAR_TRACK_ASSET_R := 70.0
## Login ProgressBar ~16px tall → screen cap ≈ half height.
const BAR_STYLE_SCREEN_CAP := 8.0
## Attr divider tips (pointed ends); crest stays in stretch strip at fixed 8/12px height.
const DIVIDER_ASSET_L := 168.0
const DIVIDER_ASSET_R := 168.0
const DIVIDER_SCREEN_L := 36.0
const TEXT_MAIN := Color(1.0, 0.96, 0.86)
const TEXT_SUB := Color(0.95, 0.84, 0.52)
const TEXT_GOLD := Color(1.0, 0.86, 0.32)
const GOLD := Color(1.0, 0.84, 0.28)
const GOLD_HI := Color(1.0, 0.95, 0.62)
const GOLD_DIM := Color(0.82, 0.58, 0.16)
const BORDER := Color(0.82, 0.58, 0.16)
const BORDER_HI := Color(1.0, 0.84, 0.28)
const SLOT_BG := Color(0.055, 0.055, 0.052, 0.95)
const PANEL_BG := Color(0.075, 0.073, 0.068, 0.90)
const PANEL_TOP := Color(0.12, 0.105, 0.095, 0.90)
## Fullscreen dim behind open panels (U4 option A); keeps panel chrome readable.
const PANEL_SHADE := Color(0.0, 0.0, 0.0, 0.55)
const SHADOW := Color(0.0, 0.0, 0.0, 0.45)
const TRACK := Color(0.04, 0.065, 0.145, 0.94)
const EXCELLENT := Color(0.35, 1.0, 0.45)
## Bag/equip slot borders (U13, MU): white / +7+ blue / excellent green.
const ITEM_BORDER_NORMAL := Color(1.0, 1.0, 1.0)
const ITEM_BORDER_ENHANCED := Color(0.35, 0.55, 1.0)
## Attribute-row palette (UI_ATTR B1): base / enhance / add / excellent / socket / req.
const ATTR_BASE := TEXT_MAIN
const ATTR_ENHANCE := ITEM_BORDER_ENHANCED
const ATTR_ADD := TEXT_GOLD
const ATTR_EXCELLENT := EXCELLENT
const ATTR_SOCKET := Color(0.55, 0.75, 1.0)
const ATTR_REQ_FAIL := TEXT_WARN
const ATTR_REQ_OK := TEXT_MUTED
## Login chrome (cooler gray vs in-game PANEL_BG blue).
const LOGIN_BG := Color(0.04, 0.05, 0.09, 1.0)
const LOGIN_VIGNETTE := Color(0.02, 0.03, 0.06, 0.55)
const LOGIN_PANEL := Color(0.06, 0.095, 0.195, 0.95)
const TEXT_MUTED := Color(0.72, 0.68, 0.62)
const TEXT_WARN := Color(1.0, 0.55, 0.45)
const TEXT_OK := Color(0.6, 0.9, 0.7)
const BUTTON_PRIMARY := Color(0.25, 0.035, 0.045, 0.96)
const GLOSS := Color(1.0, 0.92, 0.55, 0.10)
const FONT_OUTLINE := Color(0.02, 0.02, 0.03, 0.95)
const BAR_MARK := Color(1.0, 1.0, 1.0, 0.22)
const HP_LIGHT := Color(0.95, 0.16, 0.18)
const HP_GLOSS := Color(1.0, 0.52, 0.42, 0.50)
const MP_LIGHT := Color(0.18, 0.48, 1.0)
const MP_GLOSS := Color(0.55, 0.78, 1.0, 0.48)
const XP_LIGHT := Color(1.0, 0.78, 0.18)
const XP_GLOSS := Color(1.0, 0.94, 0.55, 0.45)

static var _tex_cache: Dictionary = {}
static var _slice_tex_cache: Dictionary = {}
static var _body_font_cache: Font = null
static var _title_font_cache: Font = null

static func body_font() -> Font:
	if _body_font_cache == null:
		_body_font_cache = load(FONT_SANS_PATH) as Font
	return _body_font_cache

## Cached Noto Serif SC for panel / login titles.
static func title_font() -> Font:
	if _title_font_cache == null:
		_title_font_cache = load(FONT_SERIF_PATH) as Font
	return _title_font_cache

## Legacy callers keep their names; only the chrome route changes.
static func _chrome_file(file_name: String) -> String:
	var replacements := {
		"panel_frame.png": "panel_frame.png", "panel_title_bar.png": "header_bar.png",
		"btn_normal.png": "btn_red.png", "btn_pressed.png": "btn_red_pressed.png",
		"btn_disabled.png": "btn_red.png", "btn_close.png": "btn_close.png",
		"slot_empty.png": "slot_dark.png", "slot_selected.png": "slot_gold.png",
	}
	return "dark/" + str(replacements[file_name]) if replacements.has(file_name) else file_name

static func chrome_tex(file_name: String) -> Texture2D:
	var path := CHROME_DIR + _chrome_file(file_name)
	if _tex_cache.has(path):
		return _tex_cache[path] as Texture2D
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	if tex == null:
		var abs_path := ProjectSettings.globalize_path(path)
		if FileAccess.file_exists(abs_path):
			var img := Image.load_from_file(abs_path)
			if img != null and not img.is_empty():
				tex = ImageTexture.create_from_image(img)
	_tex_cache[path] = tex
	return tex

static func equip_tex(file_name: String) -> Texture2D:
	var path := EQUIP_DIR + file_name
	if _tex_cache.has(path):
		return _tex_cache[path] as Texture2D
	var tex := load(path) as Texture2D
	_tex_cache[path] = tex
	return tex

## Batch3: equip-key → chrome silhouette (6 part slots). Wings / unknown → slot_empty.
static func equip_slot_chrome(equip_key: String) -> String:
	match equip_key:
		"helmet", "head":
			return "slot_head.png"
		"armor", "body":
			return "slot_body.png"
		"pants", "legs":
			return "slot_legs.png"
		"boots":
			return "slot_boots.png"
		"gloves":
			return "slot_gloves.png"
		"weapon":
			return "slot_weapon.png"
		"shield":
			return "slot_shield.png"
		"ring":
			return "slot_ring.png"
		_:
			return "slot_empty.png"

static func _flat_box(bg: Color, border: Color, border_w: int = 1, radius: int = 6, pad_x: int = 10, pad_y: int = 7) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(border_w)
	s.set_corner_radius_all(radius)
	s.content_margin_left = pad_x
	s.content_margin_right = pad_x
	s.content_margin_top = pad_y
	s.content_margin_bottom = pad_y
	return s

static func card_style(highlight: bool = false) -> StyleBoxFlat:
	return _flat_box(
		Color(0.13, 0.12, 0.10, 0.90) if highlight else PANEL_BG,
		GOLD if highlight else Color(0.66, 0.52, 0.22, 0.80),
		1, 6, 10, 8
	)

static func apply_widget_theme(t: Theme) -> void:
	if t == null:
		return
	var sans := body_font()
	if sans != null:
		t.default_font = sans
	t.default_font_size = FS_BODY
	t.set_font_size("font_size", "Label", FS_BODY)
	t.set_font_size("font_size", "Button", FS_BODY)
	t.set_color("font_color", "Label", TEXT_MAIN)
	t.set_color("font_color", "Button", TEXT_GOLD)
	t.set_color("font_color", "CheckButton", TEXT_MAIN)
	t.set_color("font_color", "CheckBox", TEXT_MAIN)

	# Recessed charcoal input field with thin antique-gold rim.
	var le_norm := _flat_box(SLOT_BG, Color(0.62, 0.48, 0.20, 0.85), 1, 5, 10, 7)
	var le_focus := _flat_box(PANEL_TOP, GOLD_HI, 1, 5, 10, 7)
	var le_ro := _flat_box(Color(0.045, 0.045, 0.042, 0.78), Color(0.42, 0.34, 0.18, 0.60), 1, 5, 10, 7)
	t.set_stylebox("normal", "LineEdit", le_norm)
	t.set_stylebox("focus", "LineEdit", le_focus)
	t.set_stylebox("read_only", "LineEdit", le_ro)
	t.set_color("font_color", "LineEdit", TEXT_MAIN)
	t.set_color("font_placeholder_color", "LineEdit", Color(0.62, 0.58, 0.52, 0.85))
	t.set_color("caret_color", "LineEdit", GOLD_HI)
	t.set_color("selection_color", "LineEdit", Color(0.75, 0.55, 0.16, 0.45))

	# OptionButton & PopupMenu
	t.set_stylebox("normal", "OptionButton", le_norm)
	t.set_stylebox("hover", "OptionButton", le_focus)
	t.set_stylebox("pressed", "OptionButton", le_focus)
	t.set_stylebox("focus", "OptionButton", le_norm)
	t.set_color("font_color", "OptionButton", TEXT_GOLD)
	t.set_color("font_hover_color", "OptionButton", GOLD_HI)
	t.set_stylebox("panel", "PopupMenu", _flat_box(PANEL_BG, GOLD_DIM, 1, 6, 6, 6))
	t.set_stylebox("hover", "PopupMenu", _flat_box(PANEL_TOP, GOLD, 1, 4, 6, 4))
	t.set_color("font_color", "PopupMenu", TEXT_MAIN)
	t.set_color("font_hover_color", "PopupMenu", GOLD_HI)

	# ProgressBar
	t.set_stylebox("background", "ProgressBar", bar_track_style())
	t.set_stylebox("fill", "ProgressBar", bar_fill_style("xp"))

	# ScrollBar: sleek thin dark-gold bar
	var sb_track := _flat_box(Color(0.03, 0.04, 0.08, 0.55), Color(0.0, 0.0, 0.0, 0.0), 0, 4, 2, 2)
	var sb_grab := _flat_box(Color(0.62, 0.46, 0.18, 0.78), GOLD_DIM, 1, 4, 2, 2)
	var sb_grab_hi := _flat_box(Color(0.85, 0.66, 0.25, 0.92), GOLD_HI, 1, 4, 2, 2)
	for sb_type in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", sb_type, sb_track)
		t.set_stylebox("scroll_focus", sb_type, sb_track)
		t.set_stylebox("grabber", sb_type, sb_grab)
		t.set_stylebox("grabber_highlight", sb_type, sb_grab_hi)
		t.set_stylebox("grabber_pressed", sb_type, sb_grab_hi)

static func build_theme() -> Theme:
	var t := Theme.new()
	apply_widget_theme(t)
	return t

static var _theme_cache: Theme = null

static func load_theme() -> Theme:
	if _theme_cache != null:
		return _theme_cache
	if ResourceLoader.exists(THEME_PATH):
		var loaded := load(THEME_PATH) as Theme
		if loaded != null:
			apply_widget_theme(loaded)
			_theme_cache = loaded
			return loaded
	_theme_cache = build_theme()
	return _theme_cache

## FS_TINY badge / corner digits must carry an outline on phones.
static func apply_tiny_outlined(ctrl: Control, outline_size: int = 3) -> void:
	ctrl.add_theme_font_size_override("font_size", FS_TINY)
	ctrl.add_theme_constant_override("outline_size", outline_size)
	ctrl.add_theme_color_override("font_outline_color", FONT_OUTLINE)

## Load source PNG from disk for nine-slice rescale. Avoids S3TC/ETC2 get_image
## mip-size errors after chrome asset swaps (Batch2 bars/divider).
static func _chrome_image(file_name: String) -> Image:
	var abs_path := ProjectSettings.globalize_path(CHROME_DIR + _chrome_file(file_name))
	if FileAccess.file_exists(abs_path):
		var disk := Image.load_from_file(abs_path)
		if disk != null and not disk.is_empty():
			if disk.get_format() != Image.FORMAT_RGBA8:
				disk.convert(Image.FORMAT_RGBA8)
			return disk
	var src := chrome_tex(file_name)
	if src != null:
		var img: Image = src.get_image()
		if img != null and not img.is_empty():
			img = img.duplicate()
			if img.is_compressed():
				img.decompress()
			if img.get_format() != Image.FORMAT_RGBA8:
				img.convert(Image.FORMAT_RGBA8)
			if not img.is_empty():
				return img
	return null

static func _scaled_slice(file_name: String, asset_l: float, asset_t: float, asset_r: float, asset_b: float, screen_l: float) -> Dictionary:
	var key := "%s|%.2f" % [file_name, screen_l]
	if _slice_tex_cache.has(key):
		return _slice_tex_cache[key]
	var src := chrome_tex(file_name)
	var out := {"texture": src, "l": asset_l, "t": asset_t, "r": asset_r, "b": asset_b}
	if src != null and asset_l > 0.0 and screen_l > 0.0 and absf(screen_l - asset_l) > 0.5:
		var s := screen_l / asset_l
		var img := _chrome_image(file_name)
		if img != null:
			var tw := maxi(1, int(round(float(img.get_width()) * s)))
			var th := maxi(1, int(round(float(img.get_height()) * s)))
			img.resize(tw, th, Image.INTERPOLATE_LANCZOS)
			out["texture"] = ImageTexture.create_from_image(img)
			out["l"] = asset_l * s
			out["t"] = asset_t * s
			out["r"] = asset_r * s
			out["b"] = asset_b * s
	_slice_tex_cache[key] = out
	return out

static func _apply_slice_margins(box: StyleBoxTexture, slice: Dictionary) -> void:
	box.texture = slice["texture"] as Texture2D
	box.texture_margin_left = float(slice["l"])
	box.texture_margin_top = float(slice["t"])
	box.texture_margin_right = float(slice["r"])
	box.texture_margin_bottom = float(slice["b"])

static func panel_style() -> StyleBoxTexture:
	var box := StyleBoxTexture.new()
	var slice := _scaled_slice(
		"panel_frame.png",
		PANEL_ASSET_L, PANEL_ASSET_T, PANEL_ASSET_R, PANEL_ASSET_B,
		float(PANEL_MARGIN)
	)
	_apply_slice_margins(box, slice)
	box.set_content_margin_all(PANEL_CONTENT_MARGIN)
	box.modulate_color = Color(1, 1, 1, 0.90)
	return box

## P2-1: apply chrome StyleBox + ≥44px height + primary gold CTA font + visible disabled state.
static func apply_chrome_button(button: Button, kind: String) -> void:
	if button == null:
		return
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size.y = maxf(button.custom_minimum_size.y, 44.0)
	button.add_theme_stylebox_override("normal", button_box(kind))
	button.add_theme_stylebox_override("focus", button_box(kind))
	button.add_theme_stylebox_override("hover", button_box("hover"))
	button.add_theme_stylebox_override("pressed", button_box("pressed"))
	button.add_theme_stylebox_override("disabled", button_box("disabled"))
	if kind in ["tab", "tab_active"]:
		apply_tab(button, kind == "tab_active")
		return
	var font_c := Color(0.19, 0.10, 0.035) if kind in ["primary", "gold"] else TEXT_GOLD
	button.add_theme_color_override("font_color", font_c)
	button.add_theme_color_override("font_hover_color", GOLD_HI)
	button.add_theme_color_override("font_pressed_color", TEXT_MAIN)
	button.add_theme_color_override("font_focus_color", font_c)
	button.add_theme_color_override("font_disabled_color", Color(0.55, 0.58, 0.66, 0.90))
	button.add_theme_constant_override("outline_size", 2)
	button.add_theme_color_override("font_outline_color", Color(0.9, 0.68, 0.28, 0.5) if kind in ["primary", "gold"] else FONT_OUTLINE)

## P2-3: excellent border pulse — 2s period, alpha 0.55↔1.0.
static func excellent_breath_alpha() -> float:
	var t := float(Time.get_ticks_msec()) / 1000.0
	return lerpf(0.55, 1.0, 0.5 + 0.5 * sin(t * PI))

## P2-2: empty-state control (glyph + hint). kind = bag|mail|quest.
## Prefer chrome PNG; if missing, draw a procedural muted-gold glyph.
static func make_empty_state(kind: String, hint: String) -> Control:
	var root := VBoxContainer.new()
	root.name = "EmptyState"
	root.alignment = BoxContainer.ALIGNMENT_CENTER
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tex := chrome_tex("empty_%s.png" % kind)
	if tex != null:
		var art := TextureRect.new()
		art.name = "Art"
		art.texture = tex
		art.custom_minimum_size = Vector2(96, 96)
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		art.modulate = Color(1.0, 1.0, 1.0, 0.92)
		root.add_child(art)
	else:
		var art := Control.new()
		art.name = "Art"
		art.custom_minimum_size = Vector2(96, 96)
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var draw_kind := kind
		art.draw.connect(func() -> void: _draw_empty_glyph(art, draw_kind))
		root.add_child(art)
	var label := Label.new()
	label.name = "Hint"
	label.text = hint
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", FS_BODY)
	label.add_theme_color_override("font_color", TEXT_MUTED)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(label)
	return root

static func _draw_empty_glyph(canvas: Control, kind: String) -> void:
	var r := Rect2(Vector2.ZERO, canvas.size)
	if r.size.x < 8.0 or r.size.y < 8.0:
		return
	var c := GOLD_DIM
	var hi := GOLD
	match kind:
		"mail":
			var box := Rect2(r.position + Vector2(r.size.x * 0.18, r.size.y * 0.28), r.size * Vector2(0.64, 0.44))
			canvas.draw_rect(box, Color(PANEL_BG.r, PANEL_BG.g, PANEL_BG.b, 0.85), true)
			canvas.draw_rect(box, hi, false, 2.0)
			canvas.draw_line(box.position, box.position + Vector2(box.size.x * 0.5, box.size.y * 0.55), c, 2.0)
			canvas.draw_line(box.position + Vector2(box.size.x, 0), box.position + Vector2(box.size.x * 0.5, box.size.y * 0.55), c, 2.0)
		"quest":
			var mid := Rect2(r.position + Vector2(r.size.x * 0.30, r.size.y * 0.18), r.size * Vector2(0.40, 0.64))
			canvas.draw_rect(mid, Color(PANEL_BG.r, PANEL_BG.g, PANEL_BG.b, 0.85), true)
			canvas.draw_rect(mid, hi, false, 2.0)
			for i in range(3):
				var y := mid.position.y + mid.size.y * (0.28 + 0.18 * float(i))
				canvas.draw_line(Vector2(mid.position.x + 10.0, y), Vector2(mid.end.x - 10.0, y), c, 2.0)
		_:
			# bag / default: chest
			var body := Rect2(r.position + Vector2(r.size.x * 0.20, r.size.y * 0.36), r.size * Vector2(0.60, 0.42))
			canvas.draw_rect(body, Color(PANEL_BG.r, PANEL_BG.g, PANEL_BG.b, 0.85), true)
			canvas.draw_rect(body, hi, false, 2.0)
			canvas.draw_line(Vector2(body.position.x, body.position.y + 12.0), Vector2(body.end.x, body.position.y + 12.0), c, 2.0)
			canvas.draw_circle(body.position + Vector2(body.size.x * 0.5, 18.0), 5.0, hi)

## kind: primary/secondary/normal → btn_normal; hover → brighten; pressed → btn_pressed; disabled → btn_disabled.
static func button_box(kind: String) -> StyleBoxTexture:
	var box := StyleBoxTexture.new()
	var file := "dark/btn_gold.png" if kind in ["primary", "gold"] else ("btn_pressed.png" if kind == "pressed" else "btn_normal.png")
	# Fixed pill caps, scaled to short mobile buttons before nine-slicing.
	var screen_l := BTN_MARGIN_L * (BTN_SCREEN_T / BTN_MARGIN_T)
	var slice := _scaled_slice(file, BTN_MARGIN_L, BTN_MARGIN_T, BTN_MARGIN_R, BTN_MARGIN_B, screen_l)
	if kind == "tab":
		slice = _scaled_slice("dark/tab_side.png", 40.0, 80.0, 40.0, 80.0, 8.0)
	_apply_slice_margins(box, slice)
	box.set_content_margin_all(8)
	match kind:
		"hover":
			box.modulate_color = Color(1.18, 1.12, 1.02, 1.0)
		"primary":
			box.modulate_color = Color(1.08, 1.02, 0.94, 1.0)
		"pressed":
			box.modulate_color = Color(0.96, 0.90, 0.84, 1.0)
		"disabled":
			box.modulate_color = Color(0.86, 0.84, 0.82, 0.90)
		"destructive":
			box.modulate_color = Color(1.12, 0.72, 0.70, 1.0)
		_:
			# Secondary / inactive: warm weathered charcoal-bronze so primary/selected state pops cleanly
			box.modulate_color = Color(0.76, 0.72, 0.66, 0.96)
	return box

static func tab_style(active: bool = false) -> StyleBoxTexture:
	var box := button_box("tab")
	box.modulate_color = Color(1.25, 1.18, 1.08) if active else Color(0.78, 0.75, 0.69)
	return box

static func apply_tab(button: Button, active: bool) -> void:
	for state in ["normal", "focus", "hover", "pressed"]:
		button.add_theme_stylebox_override(state, tab_style(active or state in ["hover", "pressed"]))
	button.add_theme_color_override("font_color", GOLD_HI if active else GOLD_DIM)
	button.add_theme_color_override("font_hover_color", GOLD_HI)
	button.add_theme_color_override("font_pressed_color", TEXT_GOLD)

static func close_button_style(state: String = "normal") -> StyleBoxTexture:
	var box := StyleBoxTexture.new()
	box.texture = chrome_tex("btn_close.png")
	# Round fixed-size control — whole texture, no nine-slice.
	box.texture_margin_left = 0
	box.texture_margin_top = 0
	box.texture_margin_right = 0
	box.texture_margin_bottom = 0
	box.set_content_margin_all(0)
	match state:
		"hover":
			box.modulate_color = Color(1.15, 1.12, 1.0, 1.0)
		"pressed":
			box.modulate_color = Color(0.85, 0.8, 0.7, 1.0)
		_:
			box.modulate_color = Color.WHITE
	return box

static func apply_close_button(button: Button) -> void:
	if button == null:
		return
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(maxf(button.custom_minimum_size.x, 44.0), maxf(button.custom_minimum_size.y, 44.0))
	for st in ["normal", "hover", "pressed", "focus"]:
		button.add_theme_stylebox_override(st, close_button_style("normal" if st == "focus" else st))
	button.add_theme_color_override("font_color", TEXT_MAIN)
	button.add_theme_color_override("font_hover_color", GOLD_HI)
	button.add_theme_color_override("font_pressed_color", TEXT_GOLD)
	button.add_theme_constant_override("outline_size", 2)
	button.add_theme_color_override("font_outline_color", FONT_OUTLINE)

static func title_bar_style(_band_width: float) -> StyleBoxTexture:
	var box := StyleBoxTexture.new()
	var slice := _scaled_slice("panel_title_bar.png", 180.0, 0.0, 180.0, 0.0, 24.0)
	_apply_slice_margins(box, slice)
	box.set_content_margin_all(0)
	return box

static func slot_style(selected: bool, filled: bool = false) -> StyleBoxTexture:
	var box := StyleBoxTexture.new()
	if selected:
		var slice := _scaled_slice(
			"slot_selected.png",
			SLOT_SELECTED_L, SLOT_SELECTED_T, SLOT_SELECTED_R, SLOT_SELECTED_B,
			SLOT_SCREEN_MARGIN
		)
		_apply_slice_margins(box, slice)
	else:
		var slice := _scaled_slice(
			"dark/slot_green.png" if filled else "slot_empty.png",
			SLOT_EMPTY_L, SLOT_EMPTY_T, SLOT_EMPTY_R, SLOT_EMPTY_B,
			SLOT_SCREEN_MARGIN
		)
		_apply_slice_margins(box, slice)
	box.set_content_margin_all(0)
	return box

## Horizontal nine-slice track for ProgressBar / login bars.
static func bar_track_style() -> StyleBoxTexture:
	var box := StyleBoxTexture.new()
	var slice := _scaled_slice(
		"bar_track.png",
		BAR_TRACK_ASSET_L, 0.0, BAR_TRACK_ASSET_R, 0.0,
		BAR_STYLE_SCREEN_CAP
	)
	_apply_slice_margins(box, slice)
	box.set_content_margin_all(0)
	return box

## Horizontal nine-slice fill (hp/mp/xp). Default xp for login loading bars.
static func bar_fill_style(kind: String = "xp") -> StyleBoxTexture:
	var file := "bar_xp.png"
	match kind:
		"hp":
			file = "bar_hp.png"
		"mp":
			file = "bar_mp.png"
		"exp", "xp":
			file = "bar_xp.png"
	var box := StyleBoxTexture.new()
	var slice := _scaled_slice(
		file,
		BAR_FILL_ASSET_L, 0.0, BAR_FILL_ASSET_R, 0.0,
		BAR_STYLE_SCREEN_CAP
	)
	_apply_slice_margins(box, slice)
	box.set_content_margin_all(0)
	return box

## Full-width metallic divider — render symmetrically without horizontally stretching the center ruby gem.
static func attr_divider_style() -> StyleBoxTexture:
	var box := StyleBoxTexture.new()
	box.texture = chrome_tex("attr_divider.png")
	box.texture_margin_left = 0.0
	box.texture_margin_top = 0.0
	box.texture_margin_right = 0.0
	box.texture_margin_bottom = 0.0
	box.set_content_margin_all(0)
	return box

## Draw before titles, including custom-painted windows without Label children.
static func draw_panel_crest(canvas: Control, rect: Rect2) -> void:
	if rect.size.x < 240.0 or rect.size.y < 180.0:
		return
	var dragon := chrome_tex("dark/panel_dragon_corner.png")
	if dragon:
		var h := 52.0
		var corner := Rect2(rect.position + Vector2(-10, -12), Vector2(h * 687.0 / 401.0, h))
		canvas.draw_texture_rect(dragon, corner, false)

static func draw_title(canvas: Control, origin: Vector2, text: String, width: float, px := FS_H2) -> void:
	var font := title_font()
	while px > 14 and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > width:
		px -= 1
	var measured := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	# Even a long localized name plus NPC subtitle must clear the close button.
	canvas.draw_set_transform(origin, 0, Vector2(minf(1, width / maxf(measured, 1)), 1))
	canvas.draw_string_outline(font, Vector2.ZERO, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 5, Color("300a05"))
	canvas.draw_string(font, Vector2.ZERO, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, TEXT_GOLD)
	canvas.draw_set_transform(Vector2.ZERO)

static func style_title(label: Label) -> void:
	label.add_theme_font_override("font", title_font())
	label.add_theme_color_override("font_color", TEXT_GOLD)
	label.add_theme_color_override("font_outline_color", Color("3a0a05"))
	label.add_theme_constant_override("outline_size", 5)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	label.add_theme_constant_override("shadow_offset_y", 2)
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

static func draw_panel(canvas: Control, rect: Rect2) -> void:
	var frame := panel_style()
	frame.draw(canvas.get_canvas_item(), rect)
	var title_tex := chrome_tex("panel_title_bar.png")
	if title_tex != null and rect.size.x > 8.0:
		var inset_x := 10.0
		var inset_y := 6.0
		var band_w := maxf(8.0, rect.size.x - inset_x * 2.0)
		var band_h := clampf(band_w * (TITLE_BAR_ASSET_H / TITLE_BAR_ASSET_W), 34.0, 40.0)
		var band := Rect2(rect.position + Vector2(inset_x, inset_y), Vector2(band_w, band_h))
		var title_box := title_bar_style(band_w)
		title_box.modulate_color = Color(0.65, 0.16, 0.12)
		title_box.draw(canvas.get_canvas_item(), band)
	draw_panel_crest(canvas, rect)

static func draw_gold_corners(canvas: Control, rect: Rect2, length: float = 14.0) -> void:
	var w := 2.0
	var p := rect.position
	var e := rect.end
	var c := GOLD_HI
	canvas.draw_line(p, p + Vector2(length, 0), c, w)
	canvas.draw_line(p, p + Vector2(0, length), c, w)
	canvas.draw_line(Vector2(e.x, p.y), Vector2(e.x - length, p.y), c, w)
	canvas.draw_line(Vector2(e.x, p.y), Vector2(e.x, p.y + length), c, w)
	canvas.draw_line(Vector2(p.x, e.y), Vector2(p.x + length, e.y), c, w)
	canvas.draw_line(Vector2(p.x, e.y), Vector2(p.x, e.y - length), c, w)
	canvas.draw_line(e, e - Vector2(length, 0), c, w)
	canvas.draw_line(e, e - Vector2(0, length), c, w)

## U13: empty→gold dim; common→white; enhanced(+7+)→blue; excellent→green.
static func text_gradient_color(t: float) -> Color:
	# 卓越金渐变：从 TEXT_GOLD 向更亮的金色过渡
	return Color(1.0, lerp(0.86, 1.0, t), lerp(0.32, 0.55, t))

static func item_quality_kind(item: Dictionary) -> String:
	if item.is_empty():
		return "empty"
	var exc = item.get("exc", [])
	if exc is Array:
		for code in exc:
			if not str(code).begins_with("gem:") and not str(code).begins_with("element:") and not str(code).begins_with("word:"):
				return "excellent"
	if int(item.get("lvl", 0)) >= 7:
		return "enhanced"
	return "common"

static func slot_border_color(kind: String) -> Color:
	match kind:
		"excellent":
			return EXCELLENT
		"enhanced":
			return ITEM_BORDER_ENHANCED
		"common":
			return ITEM_BORDER_NORMAL
		_:
			return GOLD_DIM

## X5: `selected` swaps in slot_selected.png (gold frame) and keeps the quality
## colour as an inner line so the item's rarity stays readable.
## Equipment and bag slots share the dark empty base; filled slots glow green.
static func _slot_border_modulated(kind: String) -> Color:
	var border := slot_border_color(kind)
	# P2-3: excellent items breathe; layout geometry unchanged for bag_equip_verify.
	if kind == "excellent":
		border.a = excellent_breath_alpha()
	return border

static func draw_slot(canvas: Control, rect: Rect2, kind: String, selected: bool = false, equip_key: String = "") -> void:
	var box: StyleBoxTexture = null
	var border := _slot_border_modulated(kind)
	if not equip_key.is_empty() and kind == "empty":
		var tex := chrome_tex("slot_empty.png")
		if tex != null:
			slot_style(selected).draw(canvas.get_canvas_item(), rect)
		else:
			box = slot_style(selected)
			if box.texture != null:
				box.draw(canvas.get_canvas_item(), rect)
			else:
				canvas.draw_rect(rect, SLOT_BG)
		if selected:
			canvas.draw_rect(rect.grow(-3.0), border, false, 1.5)
			canvas.draw_rect(rect, GOLD, false, 3.0)
		return
	box = slot_style(selected, kind != "empty")
	if box.texture != null:
		box.draw(canvas.get_canvas_item(), rect)
	else:
		canvas.draw_rect(rect, SLOT_BG)
	if selected:
		canvas.draw_rect(rect.grow(-3.0), border, false, 1.5)
		# The selected chrome's inset frame does not reach the slot edge.
		canvas.draw_rect(rect, GOLD, false, 3.0)
	elif kind != "empty":
		# Preserve quality/enhance colour without hiding the ornate stone frame.
		canvas.draw_rect(rect.grow(-2.0), border, false, 1.0)

## Horizontal 3-slice: fixed L/R caps (asset tip/capsule), stretched center.
## Screen cap width tracks bar height so round ends stay circular at any ratio.
static func _draw_nine_hbar(
	canvas: Control, tex: Texture2D, rect: Rect2, asset_l: float, asset_r: float
) -> void:
	if tex == null or rect.size.x <= 0.5 or rect.size.y <= 0.5:
		return
	var tw := float(tex.get_width())
	var th := float(tex.get_height())
	var al := minf(asset_l, tw * 0.49)
	var ar := minf(asset_r, tw * 0.49)
	var cap_l := minf(rect.size.y * 0.5, rect.size.x * 0.5)
	var cap_r := minf(rect.size.y * 0.5, maxf(0.0, rect.size.x - cap_l))
	if cap_l < 0.5 or al < 1.0:
		canvas.draw_texture_rect(tex, rect, false)
		return
	canvas.draw_texture_rect_region(
		tex,
		Rect2(rect.position, Vector2(cap_l, rect.size.y)),
		Rect2(0.0, 0.0, al, th)
	)
	var mid_w := rect.size.x - cap_l - cap_r
	if mid_w > 0.5:
		canvas.draw_texture_rect_region(
			tex,
			Rect2(rect.position + Vector2(cap_l, 0.0), Vector2(mid_w, rect.size.y)),
			Rect2(al, 0.0, tw - al - ar, th)
		)
	if cap_r > 0.5:
		canvas.draw_texture_rect_region(
			tex,
			Rect2(Vector2(rect.end.x - cap_r, rect.position.y), Vector2(cap_r, rect.size.y)),
			Rect2(tw - ar, 0.0, ar, th)
		)

static func draw_bar(canvas: Control, rect: Rect2, ratio: float, kind: String) -> void:
	var fill := rect
	fill.size.x *= clampf(ratio, 0.0, 1.0)
	var fill_name := "bar_fill.png"
	match kind:
		"hp":
			fill_name = "bar_hp.png"
		"mp":
			fill_name = "bar_mp.png"
		"ag":
			fill_name = "bar_xp.png"
		"exp", "xp":
			fill_name = "bar_xp.png"
	var track_tex := chrome_tex("bar_track.png")
	var fill_tex := chrome_tex(fill_name)
	if track_tex != null and fill_tex != null:
		_draw_nine_hbar(canvas, track_tex, rect, BAR_TRACK_ASSET_L, BAR_TRACK_ASSET_R)
		if fill.size.x > 0.0:
			_draw_nine_hbar(canvas, fill_tex, fill, BAR_FILL_ASSET_L, BAR_FILL_ASSET_R)
			if kind == "exp" or kind == "xp":
				# Subtle lime-emerald MU EXP sheen when full bottom EXP bar draws
				canvas.draw_rect(fill, Color(0.28, 0.92, 0.25, 0.42), true)
	else:
		## Texture miss: keep solid track + body + gloss so bars never vanish.
		canvas.draw_rect(rect, TRACK)
		var body := HP_LIGHT if kind == "hp" else (MP_LIGHT if kind == "mp" else XP_LIGHT)
		var gloss_c := HP_GLOSS if kind == "hp" else (MP_GLOSS if kind == "mp" else XP_GLOSS)
		canvas.draw_rect(fill, body)
		var gloss := fill
		gloss.size.y *= 0.42
		canvas.draw_rect(gloss, gloss_c)
	var marks: Array[float] = [0.25, 0.5, 0.75]
	for t in marks:
		var x: float = rect.position.x + rect.size.x * t
		if x < fill.end.x:
			canvas.draw_line(Vector2(x, rect.position.y + 1.0), Vector2(x, rect.end.y - 1.0), BAR_MARK, 1.0)
	canvas.draw_rect(rect, GOLD, false, 1.5)
