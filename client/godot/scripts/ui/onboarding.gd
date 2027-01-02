extends HBoxContainer
## Per-character, local only. Never issue gameplay commands from a state update.
const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const MU = preload("res://scripts/ui/mu_theme.gd")
const OFFER := 1 # 南门的蜘蛛
const EQUIP_QUEST := 104
const TALK := 1
const ACCEPT := 2
const KILL := 3
const RETURN := 4
const EQUIP := 5
const AUTO := 6
var step := 0
var hud: Control
var action := Button.new()
var skip := Button.new()
var _save_path := ""
var _full := false
var _equipped := false
var _last_gear := {}

func _ready() -> void:
	name = "Onboarding"
	hud = get_parent()
	mouse_filter = MOUSE_FILTER_IGNORE
	z_index = 10
	hide()
	for b in [action, skip]:
		add_child(b)
		PanelSkin.chip(b, b == action)
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", MU.FS_SMALL)
		b.custom_minimum_size = Vector2(190 if b == action else 50, 44)
	skip.text = "跳过"
	skip.pressed.connect(finish)
	action.pressed.connect(_act)
	GameApp.inventory.changed.connect(_inventory_changed)
	_last_gear = GameApp.inventory.equip.duplicate(true)
	_inventory_changed()
	if GameApp.character_id <= 0: return
	GameApp.quest_state.guide_offer = 0
	var key := "%s:%d" % [GameApp.ws_url, GameApp.character_id]
	_save_path = "user://onboard_%s.txt" % key.sha256_text()
	var saved := FileAccess.get_file_as_string(_save_path) if FileAccess.file_exists(_save_path) else ""
	if saved == "done": return
	if saved == "":
		# The first attribute packet may arrive after the HUD is constructed.
		for row in GameApp.roster:
			if int(row.id) == GameApp.character_id and (int(row.level) > 1 or int(row.rebirth) > 0): return
		if GameApp.level > 1 or GameApp.quest_state.is_finished(OFFER): return
		_save("active")
		hud.guidance_toast.call_deferred("初装已穿戴 · 移动领取补给，菜单 → 新手引导查看初行手册")
	_equipped = saved == "equipped"
	step = TALK
	GameApp.quest_state.changed.connect(refresh)
	refresh()
	if step: hud._tracker_tab = "quest"

func _save(value: String) -> void:
	var file := FileAccess.open(_save_path, FileAccess.WRITE)
	if file: file.store_string(value)

func finish() -> void:
	step = 0
	_save("done")
	hide()
	GameApp.quest_state.guide_offer = 0
	hud._quest_changed()

func _inventory_changed() -> void:
	var inv = GameApp.inventory
	var full: bool = inv.bag.size() >= inv.capacity
	if full and not _full:
		hud.guidance_toast.call_deferred("背包已满 · 回收多余装备或扩容后再拾取、交任务")
	_full = full
	# Initial inventory sync includes a starter weapon, not a player action.
	if step == EQUIP and _has_new_gear(inv.equip):
		_equipped = true
		_save("equipped")
		refresh()
	_last_gear = inv.equip.duplicate(true)

func _has_new_gear(gear: Dictionary) -> bool:
	for slot in gear:
		if gear[slot].tplId != _last_gear.get(slot, {}).get("tplId", 0): return true
	return false

func refresh() -> void:
	if not step: return
	var state: QuestState = GameApp.quest_state
	if state.definition(OFFER).is_empty(): return
	if state.is_finished(OFFER):
		step = AUTO if _equipped or state.is_finished(EQUIP_QUEST) else EQUIP
	elif state.quests.has(OFFER):
		step = RETURN if state.complete_reason(OFFER).is_empty() else KILL
	else:
		step = ACCEPT if state.npc_quest_ids.has(OFFER) else TALK
	state.guide_offer = OFFER if step <= RETURN else 0
	var hints := ["", "找酒吧老板对话", "接南门蜘蛛任务", "点蜘蛛攻击", "原地交任务", "查看穿戴指引", "开启自动挂机"]
	action.text = "%d/6  ›  %s" % [step, hints[step]]
	reset_size()

func sync() -> void:
	if not step: return
	var world = hud._map_world()
	if step == AUTO and world and world._adventure.enabled:
		finish()
		return
	visible = hud.quest_tracker.visible and GameApp.hp > 0 and not action.text.is_empty() and not hud._has_blocking_overlay() and not hud.chat_expanded()
	if not visible: return
	var safe: Rect2 = hud._safe_rect()
	var card: Rect2 = hud.quest_tracker.get_rect()
	var compact := safe.size.y < 520
	var width := 138 if compact else 190
	if action.custom_minimum_size.x != width:
		action.custom_minimum_size.x = width
		skip.custom_minimum_size.x = 46 if compact else 50
		action.add_theme_font_size_override("font_size", 13 if compact else MU.FS_SMALL)
		reset_size()
	position = Vector2(card.position.x, card.end.y + 8)
	position.x = minf(position.x, safe.end.x - size.x)

func _act() -> void:
	match step:
		ACCEPT: hud._open_quest_panel(OFFER)
		RETURN: GameApp.send_quest_complete(OFFER)
		EQUIP: hud.open_journey(true)
		AUTO:
			hud._auto_battle_button.pressed.emit()
			sync()
		_:
			var world = hud._map_world()
			if not world or not world._adventure.navigate_quest(OFFER):
				hud._open_quest_panel(OFFER)
