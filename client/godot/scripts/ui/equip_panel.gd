# res://scripts/ui/equip_panel.gd
extends RefCounted
class_name EquipPanel

## Extracted from mu_hud.gd (U14). Holds a back-ref to the HUD Control; behavior unchanged.
## G3: base stats (str/agi/vit/ene) + free points + "+" buttons on the equip panel.
var hud: Control

const STAT_KEYS := ["str", "agi", "vit", "ene"]
const STAT_LABELS := ["力量", "敏捷", "体力", "智力"]
const PLUS_SIZE := 44.0
const STAT_BLOCK_TOP := 248.0
## Free-points line (22px) + 2×2 grid (2 × (PLUS_SIZE+4)) + gap before live-attrs footer.
const LIVE_ATTRS_TOP := STAT_BLOCK_TOP + 22.0 + 2.0 * (PLUS_SIZE + 4.0) + 6.0  # 372

var _stat_labels: Array[Label] = []
var _plus_buttons: Array[Button] = []
var _free_label: Label = null
var _auto_stat_btn: Button = null
var _preset_btn: Button
var _compare_btn: Button
var _built := false
var _preview_host: SubViewportContainer = null
var _preview_vp: SubViewport = null
var _preview_root: Node3D = null
var _preview_cam: Camera3D = null
var _preview_entity: EntityView = null
var _preview_class := -1
var _preview_drag := false
var _preview_yaw := 0.4

func _init(p_hud: Control) -> void:
	hud = p_hud

func live_attrs_top() -> float:
	return LIVE_ATTRS_TOP

## Shared metrics for central paperdoll + L/R square slots + bottom row (shield|wings|ring).
## Keeps EQUIP_KEYS order (wings=6, shield=7, ring=8); slots stay above G3 at y=256.
func _equip_layout(rect: Rect2) -> Dictionary:
	var top := 52.0
	var stats_top := STAT_BLOCK_TOP
	var avail := maxf(160.0, stats_top - top)
	var row_pitch := avail / 4.0
	# Prefer ≥44px tap targets; floor at 44 when pitch allows, else keep prior 40 floor.
	var slot := minf(64.0, maxf(44.0, row_pitch - 3.0))
	if slot > row_pitch - 1.0:
		slot = minf(64.0, maxf(40.0, row_pitch - 3.0))
	var left_x := 28.0
	var right_x := rect.size.x - 28.0 - slot
	return {
		"top": top,
		"row_pitch": row_pitch,
		"slot": slot,
		"left_x": left_x,
		"right_x": right_x,
	}

func _equip_rect(rect: Rect2, index: int) -> Rect2:
	var L: Dictionary = _equip_layout(rect)
	var top: float = L["top"]
	var row_pitch: float = L["row_pitch"]
	var slot: float = L["slot"]
	var bottom_y := top + row_pitch * 3.0 + (row_pitch - slot) * 0.5
	# Wings stay index 6 (bag index 46); shield/ring append beside it on the bottom row.
	if index == 6:
		var wings_x := float(L["left_x"]) + slot + 6.0
		var wings_w := maxf(slot, float(L["right_x"]) - 6.0 - wings_x)
		return Rect2(rect.position + Vector2(wings_x, bottom_y), Vector2(wings_w, slot))
	if index == 7:
		return Rect2(rect.position + Vector2(float(L["left_x"]), bottom_y), Vector2(slot, slot))
	if index == 8:
		return Rect2(rect.position + Vector2(float(L["right_x"]), bottom_y), Vector2(slot, slot))
	var row := index if index < 3 else index - 3
	var x: float = L["left_x"] if index < 3 else L["right_x"]
	var y := top + row_pitch * float(row) + (row_pitch - slot) * 0.5
	return Rect2(rect.position + Vector2(x, y), Vector2(slot, slot))

func paperdoll_rect(rect: Rect2) -> Rect2:
	var L: Dictionary = _equip_layout(rect)
	var top: float = L["top"]
	var row_pitch: float = L["row_pitch"]
	var slot: float = L["slot"]
	var inner_left := float(L["left_x"]) + slot + 6.0
	var inner_right := float(L["right_x"]) - 6.0
	var max_w := maxf(48.0, inner_right - inner_left)
	var max_h := maxf(48.0, row_pitch * 3.0 - 4.0)
	var w := minf(max_w, maxf(160.0, max_h * 1.25))
	var h := max_h
	var x := (inner_left + inner_right - w) * 0.5
	var y := top + (max_h - h) * 0.5
	return Rect2(rect.position + Vector2(x, y), Vector2(w, h))

## Build labels / + buttons once under PanelHost so they open/close with the equip panel.
func ensure_controls() -> void:
	if _built or hud == null:
		return
	var host: Control = hud.get_node_or_null("PanelHost") as Control
	if host == null:
		return
	_ensure_preview(host)
	_free_label = Label.new()
	_free_label.name = "StatFreePoints"
	_free_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_free_label.add_theme_font_size_override("font_size", MuTheme.FS_SMALL)
	_free_label.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	var body := MuTheme.body_font()
	if body != null:
		_free_label.add_theme_font_override("font", body)
	_free_label.visible = false
	host.add_child(_free_label)
	_auto_stat_btn = Button.new()
	_auto_stat_btn.name = "AutoStatButton"
	_auto_stat_btn.text = "推荐加点"
	_auto_stat_btn.focus_mode = Control.FOCUS_NONE
	_auto_stat_btn.custom_minimum_size = Vector2(88, 26)
	_auto_stat_btn.add_theme_font_size_override("font_size", MuTheme.FS_TINY)
	_auto_stat_btn.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	_auto_stat_btn.add_theme_color_override("font_hover_color", MuTheme.GOLD_HI)
	_auto_stat_btn.add_theme_color_override("font_pressed_color", MuTheme.TEXT_MAIN)
	if body != null:
		_auto_stat_btn.add_theme_font_override("font", body)
	_auto_stat_btn.add_theme_stylebox_override("normal", MuTheme.button_box("primary"))
	_auto_stat_btn.add_theme_stylebox_override("hover", MuTheme.button_box("hover"))
	_auto_stat_btn.add_theme_stylebox_override("pressed", MuTheme.button_box("pressed"))
	_auto_stat_btn.add_theme_stylebox_override("focus", MuTheme.button_box("primary"))
	_auto_stat_btn.pressed.connect(_on_auto_stat_pressed)
	_auto_stat_btn.visible = false
	host.add_child(_auto_stat_btn)
	_preset_btn = Button.new()
	_preset_btn.name = "GearPresets"
	_preset_btn.text = "装备预设"
	preload("res://scripts/ui/hud_panel_style.gd").chip(_preset_btn, true)
	_preset_btn.add_theme_font_override("font", MuTheme.body_font())
	_preset_btn.size = Vector2(108, 44)
	_preset_btn.pressed.connect(_open_presets)
	host.add_child(_preset_btn)
	_compare_btn = Button.new()
	_compare_btn.name = "GearCompare"
	_compare_btn.text = "装备对比"
	preload("res://scripts/ui/hud_panel_style.gd").chip(_compare_btn, true)
	_compare_btn.add_theme_font_override("font", MuTheme.body_font())
	_compare_btn.size = Vector2(108, 44)
	_compare_btn.pressed.connect(_open_compare)
	host.add_child(_compare_btn)
	for i in range(STAT_KEYS.size()):
		var lab := Label.new()
		lab.name = "StatLabel_" + STAT_KEYS[i]
		lab.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lab.add_theme_font_size_override("font_size", MuTheme.FS_BODY)
		lab.add_theme_color_override("font_color", MuTheme.TEXT_MAIN)
		if body != null:
			lab.add_theme_font_override("font", body)
		lab.visible = false
		host.add_child(lab)
		_stat_labels.append(lab)
		var b := Button.new()
		b.name = "StatPlus_" + STAT_KEYS[i]
		b.text = "+"
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(PLUS_SIZE, PLUS_SIZE)
		b.add_theme_font_size_override("font_size", MuTheme.FS_H2)
		b.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
		if body != null:
			b.add_theme_font_override("font", body)
		b.add_theme_stylebox_override("normal", MuTheme.button_box("secondary"))
		b.add_theme_stylebox_override("hover", MuTheme.button_box("hover"))
		b.add_theme_stylebox_override("pressed", MuTheme.button_box("pressed"))
		b.add_theme_stylebox_override("focus", MuTheme.button_box("secondary"))
		b.pressed.connect(_on_plus_pressed.bind(STAT_KEYS[i]))
		b.visible = false
		host.add_child(b)
		_plus_buttons.append(b)
		if hud.has_method("_wire_press_scale"):
			hud._wire_press_scale(b)
	_built = true
	if not GameApp.stat_points_changed.is_connected(_on_stat_points_changed):
		GameApp.stat_points_changed.connect(_on_stat_points_changed)
	if not GameApp.attr_sync.is_connected(_on_stat_points_changed):
		GameApp.attr_sync.connect(_on_stat_points_changed)
	if not GameApp.inventory.changed.is_connected(_on_inventory_changed):
		GameApp.inventory.changed.connect(_on_inventory_changed)

func _on_stat_points_changed(_payload: Variant = null) -> void:
	refresh()

func _on_plus_pressed(stat: String) -> void:
	GameApp.request_add_stat(stat)

func _recommended_stat_cycle() -> Array[String]:
	var root_cls := int(GameApp.my_class)
	if root_cls > 3:
		root_cls -= 3
	match root_cls:
		2:
			return ["ene", "ene", "ene", "vit", "agi"]
		3:
			return ["agi", "agi", "agi", "str", "vit"]
		_:
			return ["str", "str", "str", "vit", "agi"]

func _on_auto_stat_pressed() -> void:
	var pts := mini(int(GameApp.free_points), 5)
	if pts <= 0:
		return
	var cycle := _recommended_stat_cycle()
	for idx in range(pts):
		var stat: String = cycle[(idx + int(GameApp.stat_str + GameApp.stat_agi + GameApp.stat_vit + GameApp.stat_ene)) % cycle.size()]
		GameApp.request_add_stat(stat)

func _open_compare() -> void:
	var ui := preload("res://scripts/ui/equip_compare.gd").new()
	# Cover the equipment close button (relative z 20 under PanelHost).
	ui.z_index = hud.get_node("PanelHost").z_index + 21
	ui.inspect.connect(hud._on_item_pressed)
	hud.add_child(ui)

func _open_presets() -> void:
	hud.close_panel()
	var ui := preload("res://scripts/ui/preset_ui.gd").new()
	ui.z_index = 22
	hud.add_child(ui)
	hud._wire_overlay_chrome(ui)

func refresh() -> void:
	ensure_controls()
	_layout_stats()
	_layout_preview()
	# X10: menu red dot lives in RedDotRegistry (free_points source).

func _stat_value(key: String) -> int:
	match key:
		"str":
			return GameApp.stat_str
		"agi":
			return GameApp.stat_agi
		"vit":
			return GameApp.stat_vit
		"ene":
			return GameApp.stat_ene
	return 0

func _score_total() -> String:
	if not GameApp.inventory.gear_score:
		return "—"
	var total := 0
	for item in GameApp.inventory.equip.values():
		if not item.has("score"): return "—"
		total += int(item.score)
	return str(total)

func _layout_stats() -> void:
	if not _built or hud == null:
		return
	# F1: yield the bottom block while item detail is open so it cannot overlap the popup.
	var detail_open := hud.item_detail != null and int(hud.item_detail.selected) >= 0
	var open: bool = hud._panel == "equip" and not detail_open
	var rect: Rect2 = hud._panel_rect(hud._vp())
	_preset_btn.visible = open
	_preset_btn.position = rect.position + Vector2(104, 5)
	_compare_btn.visible = open
	_compare_btn.position = rect.position + Vector2(220, 5)
	var show_plus: bool = open and GameApp.free_points > 0
	if _free_label:
		_free_label.visible = open
		_free_label.text = "剩余点数 %d     穿戴总评分 %s" % [GameApp.free_points, _score_total()]
		_free_label.position = rect.position + Vector2(20.0, STAT_BLOCK_TOP)
		_free_label.size = Vector2(maxf(80.0, rect.size.x - 144.0), 22.0)
		if open:
			_free_label.move_to_front()
	if _auto_stat_btn:
		_auto_stat_btn.visible = show_plus
		_auto_stat_btn.position = Vector2(rect.end.x - 112.0, rect.position.y + STAT_BLOCK_TOP - 3.0)
		_auto_stat_btn.size = Vector2(92.0, 26.0)
		if show_plus:
			_auto_stat_btn.move_to_front()
	# 2×2 grid under the free-points line; each "+" is ≥44px touch target.
	var grid_top := STAT_BLOCK_TOP + 24.0
	var col_w := (rect.size.x - 48.0) * 0.5
	var row_h := PLUS_SIZE + 4.0
	for i in range(STAT_KEYS.size()):
		var col := i % 2
		var row := int(i / 2)
		var cell := Rect2(
			rect.position + Vector2(20.0 + float(col) * (col_w + 8.0), grid_top + float(row) * row_h),
			Vector2(col_w, PLUS_SIZE)
		)
		var lab: Label = _stat_labels[i]
		lab.visible = open
		lab.text = "%s %d" % [STAT_LABELS[i], _stat_value(STAT_KEYS[i])]
		lab.position = cell.position
		lab.size = Vector2(maxf(40.0, cell.size.x - PLUS_SIZE - 6.0), PLUS_SIZE)
		lab.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		if open:
			lab.move_to_front()
		var b: Button = _plus_buttons[i]
		b.visible = show_plus
		b.position = Vector2(cell.position.x + cell.size.x - PLUS_SIZE, cell.position.y)
		b.size = Vector2(PLUS_SIZE, PLUS_SIZE)
		if show_plus:
			b.move_to_front()


func _on_inventory_changed(_payload: Variant = null) -> void:
	_layout_stats()
	_layout_preview()

func _ensure_preview(host: Control) -> void:
	if _preview_host != null or host == null:
		return
	_preview_host = SubViewportContainer.new()
	_preview_host.name = "EquipPreview"
	_preview_host.stretch = true
	_preview_host.mouse_filter = Control.MOUSE_FILTER_STOP
	_preview_host.gui_input.connect(_on_preview_gui_input)
	host.add_child(_preview_host)
	_preview_vp = SubViewport.new()
	_preview_vp.transparent_bg = true
	_preview_vp.handle_input_locally = false
	_preview_vp.own_world_3d = true
	_preview_vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	_preview_host.add_child(_preview_vp)
	_preview_root = Node3D.new()
	_preview_root.name = "PreviewRoot"
	_preview_vp.add_child(_preview_root)
	var key := OmniLight3D.new()
	key.light_energy = 1.25
	key.omni_range = 10.0
	key.position = Vector3(1.15, 2.55, 2.65)
	_preview_root.add_child(key)
	var fill := OmniLight3D.new()
	fill.light_energy = 0.48
	fill.omni_range = 10.0
	fill.position = Vector3(-1.45, 1.65, 1.85)
	_preview_root.add_child(fill)
	_preview_cam = Camera3D.new()
	_preview_cam.current = true
	_preview_cam.fov = 34.0
	_preview_cam.position = Vector3(0.0, 1.32, 5.25)
	_preview_root.add_child(_preview_cam)
	_preview_cam.look_at(Vector3(0.0, 1.12, 0.0))

func _rebuild_preview_entity() -> void:
	if _preview_root == null:
		return
	if _preview_entity != null and is_instance_valid(_preview_entity):
		_preview_entity.queue_free()
	_preview_entity = EntityView.new()
	_preview_entity.name = "EquipPreviewEntity"
	_preview_root.add_child(_preview_entity)
	var eid := GameApp.my_entity_id if GameApp.my_entity_id != 0 else -900001
	var cname := GameApp.my_name if not str(GameApp.my_name).is_empty() else "hero"
	_preview_entity.setup(eid, cname, 0, 0, 0, GameApp.my_class)
	_preview_entity.position = Vector3.ZERO
	_preview_entity.rotation.y = _preview_yaw
	_preview_class = GameApp.my_class
	_hide_preview_chrome()

func _hide_preview_chrome() -> void:
	if _preview_entity == null or not is_instance_valid(_preview_entity):
		return
	if _preview_entity._label != null and is_instance_valid(_preview_entity._label):
		_preview_entity._label.visible = false
	if _preview_entity._hp_bar != null and is_instance_valid(_preview_entity._hp_bar):
		_preview_entity._hp_bar.visible = false
	if _preview_entity._foot_ring != null and is_instance_valid(_preview_entity._foot_ring):
		_preview_entity._foot_ring.visible = false
	# Hide unattached root-fallback equip meshes so helmet/shield don't float at character feet.
	if _preview_entity._model != null and is_instance_valid(_preview_entity._model):
		for child in _preview_entity._model.get_children():
			if str(child.name).begins_with("Equip_"):
				child.visible = false

func _layout_preview() -> void:
	if hud == null:
		return
	var host: Control = hud.get_node_or_null("PanelHost") as Control
	if host == null:
		return
	_ensure_preview(host)
	if _preview_host == null:
		return
	var detail_open := hud.item_detail != null and int(hud.item_detail.selected) >= 0
	var open: bool = hud._panel == "equip" and not detail_open
	_preview_host.visible = open
	if not open:
		return
	var rect: Rect2 = hud._panel_rect(hud._vp())
	var doll := paperdoll_rect(rect)
	_preview_host.position = doll.position
	_preview_host.size = doll.size
	if _preview_entity == null or not is_instance_valid(_preview_entity) or _preview_class != GameApp.my_class:
		_rebuild_preview_entity()
	elif _preview_entity != null:
		_preview_entity.rotation.y = _preview_yaw
		_hide_preview_chrome()

func _on_preview_gui_input(event: InputEvent) -> void:
	if _preview_host == null or not _preview_host.visible:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_preview_drag = event.pressed
		_preview_host.accept_event()
		return
	if event is InputEventScreenTouch:
		_preview_drag = event.pressed
		_preview_host.accept_event()
		return
	if not _preview_drag:
		return
	var dx := 0.0
	if event is InputEventMouseMotion:
		dx = float((event as InputEventMouseMotion).relative.x)
	elif event is InputEventScreenDrag:
		dx = float((event as InputEventScreenDrag).relative.x)
	else:
		return
	_preview_yaw -= dx * 0.01
	if _preview_entity != null and is_instance_valid(_preview_entity):
		_preview_entity.rotation.y = _preview_yaw
	_preview_host.accept_event()

func plus_button(stat: String) -> Button:
	ensure_controls()
	for i in range(STAT_KEYS.size()):
		if STAT_KEYS[i] == stat:
			return _plus_buttons[i]
	return null

func free_points_label() -> Label:
	ensure_controls()
	return _free_label
