# res://scripts/ui/better_gear_prompt.gd
extends Control

## X8: better-gear toast above the skill pad.
## Prefer server swap gains; fall back to catalog atk/def for legacy servers.
## show "更好装备 · <name> [装备]" for 5s; Equip sends C2S 1030; same piece once.
const MuTheme = preload("res://scripts/ui/mu_theme.gd")

const AUTO_HIDE_SEC := 5.0

var panel: PanelContainer
var title_label: Label
var equip_button: Button
var _bag_slot := -1
var _item_key := ""
var _remaining := 0.0
var _prompted: Dictionary = {} # fingerprint -> true
var _busy := false

func _ready() -> void:
	name = "BetterGearPrompt"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	z_index = 14
	visible = false
	panel = PanelContainer.new()
	panel.name = "Card"
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_theme_stylebox_override("panel", MuTheme.panel_style())
	add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	panel.add_child(row)
	title_label = Label.new()
	title_label.name = "Title"
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title_label.add_theme_font_size_override("font_size", MuTheme.FS_BODY)
	title_label.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(title_label)
	equip_button = Button.new()
	equip_button.name = "EquipButton"
	equip_button.text = "装备"
	equip_button.custom_minimum_size = Vector2(88, 44)
	equip_button.focus_mode = Control.FOCUS_NONE
	equip_button.add_theme_stylebox_override("normal", MuTheme.button_box("primary"))
	equip_button.add_theme_stylebox_override("hover", MuTheme.button_box("hover"))
	equip_button.add_theme_stylebox_override("pressed", MuTheme.button_box("pressed"))
	equip_button.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	equip_button.pressed.connect(_on_equip_pressed)
	row.add_child(equip_button)
	if not GameApp.inventory.changed.is_connected(_on_inventory_changed):
		GameApp.inventory.changed.connect(_on_inventory_changed)
	set_process(false)

func _exit_tree() -> void:
	if GameApp.inventory.changed.is_connected(_on_inventory_changed):
		GameApp.inventory.changed.disconnect(_on_inventory_changed)

func is_showing() -> bool:
	return _busy and visible

func remaining() -> float:
	return _remaining

func current_bag_slot() -> int:
	return _bag_slot

func current_item_key() -> String:
	return _item_key

func was_prompted(key: String) -> bool:
	return bool(_prompted.get(key, false))

func hide_prompt() -> void:
	_busy = false
	_bag_slot = -1
	_item_key = ""
	_remaining = 0.0
	visible = false
	set_process(false)

## Test helper: clear once-only memory without remounting the widget.
func clear_prompted_for_test() -> void:
	_prompted.clear()
	hide_prompt()

func _on_inventory_changed() -> void:
	if _busy:
		# Drop the card if the prompted bag cell vanished or changed identity.
		if _bag_slot < 0 or not GameApp.inventory.bag.has(_bag_slot):
			hide_prompt()
			_scan_for_better()
			return
		var now_key := _fingerprint(_bag_slot, GameApp.inventory.bag[_bag_slot])
		var current: Dictionary = GameApp.inventory.bag[_bag_slot]
		if now_key != _item_key or not _is_better_candidate(current):
			hide_prompt()
			_scan_for_better()
		else:
			_update_title(current)
		return
	_scan_for_better()

func _scan_for_better() -> void:
	var best_slot := -1
	var best_item: Dictionary = {}
	var best_key := ""
	var best_atk := -1
	var best_def := -1
	for slot in GameApp.inventory.bag.keys():
		var item: Dictionary = GameApp.inventory.bag[slot]
		var key := _fingerprint(int(slot), item)
		if _prompted.has(key):
			continue
		if not _is_better_candidate(item):
			continue
		var data := ServerRules.item_data(int(item.get("tplId", 0)))
		var atk := int(item.get("powerDelta", _atk_of(data)))
		var defense := _def_of(data)
		if best_slot < 0 or atk > best_atk or (atk == best_atk and defense > best_def):
			best_slot = int(slot)
			best_item = item
			best_key = key
			best_atk = atk
			best_def = defense
	if best_slot < 0:
		return
	_show_item(best_slot, best_item, best_key)

func _show_item(slot: int, item: Dictionary, key: String) -> void:
	_bag_slot = slot
	_item_key = key
	_prompted[key] = true
	_remaining = AUTO_HIDE_SEC
	_busy = true
	_update_title(item)
	visible = true
	_fit()
	set_process(true)
	move_to_front()

func _update_title(item: Dictionary) -> void:
	title_label.text = "更好装备 · %s" % ItemAttrView.compact_text(item)
	if item.has("powerDelta"):
		title_label.text += "\n战力 +%d" % int(item.powerDelta)
	title_label.add_theme_color_override("font_color", ItemAttrView.title_info(item).color)

func _on_equip_pressed() -> void:
	if not _busy or _bag_slot < 0:
		hide_prompt()
		return
	var slot := _bag_slot
	hide_prompt()
	GameApp.activate_bag_slot(slot)

func _process(delta: float) -> void:
	if not _busy:
		return
	_remaining = maxf(0.0, _remaining - delta)
	_fit()
	if _remaining <= 0.0:
		hide_prompt()

func _fit() -> void:
	var hud := get_parent()
	var safe := Rect2(Vector2.ZERO, get_viewport_rect().size)
	if hud != null and hud.has_method("_safe_rect"):
		safe = hud._safe_rect()
	var atk_c := Vector2(safe.end.x - 62.0, safe.end.y - 62.0)
	if hud != null and hud.has_method("_attack_center"):
		atk_c = hud._attack_center()
	var card_w := minf(340.0, maxf(220.0, safe.size.x * 0.42))
	var card_h := 56.0
	panel.custom_minimum_size = Vector2(card_w, card_h)
	panel.size = Vector2(card_w, card_h)
	# Sit just above the skill fan (highest offset ≈ -112 - SKILL_R).
	var y := atk_c.y - 160.0 - card_h
	y = maxf(safe.position.y + 8.0, y)
	var x := atk_c.x - card_w + 42.0
	x = clampf(x, safe.position.x + 8.0, safe.end.x - card_w - 8.0)
	panel.position = Vector2(x, y)

func _is_better_candidate(item: Dictionary) -> bool:
	var tpl := int(item.get("tplId", 0))
	var data := ServerRules.item_data(tpl)
	if str(data.get("type", "")) != "equip":
		return false
	var slot_name := str(data.get("slot", ""))
	if slot_name.is_empty():
		return false
	if not _class_ok(data):
		return false
	var req_level := int(data.get("reqLevel", 0))
	if req_level > 0 and GameApp.level < req_level:
		return false
	if item.has("powerDelta"):
		return int(item.powerDelta) > 0
	var worn: Dictionary = GameApp.inventory.equip.get(slot_name, {})
	var old_data := ServerRules.item_data(int(worn.get("tplId", 0)))
	return _is_better_stats(data, old_data)

func _class_ok(data: Dictionary) -> bool:
	var classes: Array = data.get("classes", [])
	if classes.is_empty():
		return true
	var my_class := int(GameApp.my_class)
	for c in classes:
		if int(c) == my_class:
			return true
	return false

## Server catalog atk/def only — ignore item lvl / exc on the client.
static func _atk_of(data: Dictionary) -> int:
	if data.has("atkMax"):
		return int(data.atkMax)
	if data.has("atkMin"):
		return int(data.atkMin)
	if data.has("atk"):
		return int(data.atk)
	return 0

static func _def_of(data: Dictionary) -> int:
	return int(data.get("def", 0))

static func _is_better_stats(new_data: Dictionary, old_data: Dictionary) -> bool:
	var na := _atk_of(new_data)
	var oa := _atk_of(old_data)
	if na > oa:
		return true
	if na < oa:
		return false
	return _def_of(new_data) > _def_of(old_data)

static func _fingerprint(slot: int, item: Dictionary) -> String:
	var exc: Array = item.get("exc", [])
	var exc_parts: PackedStringArray = []
	for e in exc:
		exc_parts.append(str(e))
	return "%d|%d|%d|%s" % [slot, int(item.get("tplId", 0)), int(item.get("lvl", 0)), ",".join(exc_parts)]
