# res://scripts/ui/red_dot_registry.gd
extends RefCounted
class_name RedDotRegistry

## X10: menu-item -> pending red-dot registry.
## Reuses equip_panel ColorRect style (10x10, top-right of the button).
## Keys: equip (free points), mail, quest, guild, event.
## Menu button shows when any child key is pending.
## free-points mirrors GameApp.free_points (not cleared on open).
## mail / quest / guild / event clear when the matching page opens.

const DOT_COLOR := Color(0.92, 0.18, 0.16, 1.0)
const DOT_SIZE := Vector2(10, 10)
const KEYS := ["equip", "mail", "quest", "guild", "event", "daily", "sevenday", "pass"]

var hud: Control = null
var _pending: Dictionary = {} ## key -> bool (visible intent)
var _acked: Dictionary = {} ## key -> bool (cleared-on-open until source drops)
var _buttons: Dictionary = {} ## key -> Button
var _dots: Dictionary = {} ## key -> ColorRect
var _menu_button: Button = null
var _menu_dot: ColorRect = null
var _wired := false

func _init(p_hud: Control = null) -> void:
	hud = p_hud
	for k in KEYS:
		_pending[k] = false
		_acked[k] = false

func attach(p_hud: Control) -> void:
	hud = p_hud
	if hud == null:
		return
	_bind_menu(hud._menu_button)
	for b in hud._fn_buttons:
		if b == null:
			continue
		var key := str(b.name).trim_prefix("FnButton_")
		if key == "equip" or key == "mail" or key == "guild":
			_bind_item(key, b)
	if hud._seven_button:
		_bind_item("sevenday", hud._seven_button)
	if hud._pass_button:
		_bind_item("pass", hud._pass_button)
	if hud._daily_button:
		_bind_item("daily", hud._daily_button)
	if hud._event_button:
		_bind_item("event", hud._event_button)
	if hud.quest_tracker:
		_bind_item("quest", hud.quest_tracker)
	_wire_sources()
	refresh()

func _bind_menu(button: Button) -> void:
	_menu_button = button
	if _menu_button == null:
		return
	# Keep FreePointsDot name so stat_points_verify assertions still resolve.
	_menu_dot = _ensure_dot(_menu_button, "FreePointsDot")

func _bind_item(key: String, button: Button) -> void:
	if button == null or key.is_empty():
		return
	_buttons[key] = button
	_dots[key] = _ensure_dot(button, "RedDot")

func _ensure_dot(parent: Control, dot_name: String) -> ColorRect:
	var existing := parent.get_node_or_null(dot_name) as ColorRect
	if existing != null and is_instance_valid(existing):
		return existing
	var dot := ColorRect.new()
	dot.name = dot_name
	dot.color = DOT_COLOR
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dot.size = DOT_SIZE
	dot.visible = false
	parent.add_child(dot)
	return dot

func _wire_sources() -> void:
	if _wired:
		return
	_wired = true
	if not GameApp.offline and GameApp.client.is_open():
		GameApp.send_mail_list()
	GameApp.offline_rewards_changed.connect(refresh)
	GameApp.daily_changed.connect(refresh)
	GameApp.sevenday_changed.connect(refresh)
	GameApp.pass_changed.connect(refresh)
	if not GameApp.stat_points_changed.is_connected(_on_stat_points):
		GameApp.stat_points_changed.connect(_on_stat_points)
	if not GameApp.attr_sync.is_connected(_on_stat_points):
		GameApp.attr_sync.connect(_on_stat_points)
	if not GameApp.mail_notify.is_connected(_on_mail_notify):
		GameApp.mail_notify.connect(_on_mail_notify)
	if not GameApp.mail_list.is_connected(_on_mail_list):
		GameApp.mail_list.connect(_on_mail_list)
	if not GameApp.quest_state.changed.is_connected(_on_quest_changed):
		GameApp.quest_state.changed.connect(_on_quest_changed)
	if not GameApp.guild_invite.is_connected(_on_guild_invite):
		GameApp.guild_invite.connect(_on_guild_invite)
	if not GameApp.event_schedule_changed.is_connected(_on_event_schedule):
		GameApp.event_schedule_changed.connect(_on_event_schedule)

func _on_stat_points(_payload: Variant = null) -> void:
	# Continuous mirror — not acked on open (stat_points_verify contract).
	_pending["equip"] = GameApp.free_points > 0
	_acked["equip"] = false
	refresh()

func _on_mail_notify(_payload: Dictionary = {}) -> void:
	# Fresh notify always re-lights even after a prior clear-on-open.
	_acked["mail"] = false
	_set_source("mail", true)

func _on_mail_list(payload: Dictionary) -> void:
	if not bool(payload.get("ok", false)):
		return
	if payload.has("unread"):
		_acked["mail"] = false
		_set_source("mail", int(payload.unread) > 0)
		return
	var has_unread := false
	for raw in payload.get("mails", []):
		if raw is Dictionary and not bool(raw.get("isRead", false)):
			has_unread = true
			break
	_set_source("mail", has_unread)

func _on_quest_changed() -> void:
	_set_source("quest", _has_deliverable_quest())

func _on_guild_invite(_payload: Dictionary = {}) -> void:
	# Fresh invite always re-lights even after a prior clear-on-open.
	_acked["guild"] = false
	_set_source("guild", not GameApp.guild_incoming.is_empty())

func _on_event_schedule(_events: Array = []) -> void:
	_set_source("event", _has_open_event())

## Source-driven pending with clear-on-open ack.
func _set_source(key: String, active: bool) -> void:
	if active:
		if bool(_acked.get(key, false)):
			_pending[key] = false
		else:
			_pending[key] = true
	else:
		_pending[key] = false
		_acked[key] = false
	refresh()

func clear_on_open(key: String) -> void:
	if not KEYS.has(key):
		return
	_pending[key] = false
	_acked[key] = true
	refresh()

func is_pending(key: String) -> bool:
	return bool(_pending.get(key, false))

func any_pending() -> bool:
	for k in KEYS:
		if bool(_pending.get(k, false)):
			return true
	return false

func refresh() -> void:
	_pending["pass"] = bool(GameApp.season_pass.get("claimable", false))
	_pending["sevenday"] = bool(GameApp.sevenday.get("claimable", false))
	_pending["daily"] = GameApp.daily_ready()
	# Re-sync continuous sources in case attach raced ahead of data.
	_pending["equip"] = GameApp.free_points > 0
	if not GameApp.guild_incoming.is_empty() and not bool(_acked.get("guild", false)):
		_pending["guild"] = true
	for k in KEYS:
		_place_dot(_dots.get(k) as ColorRect, _buttons.get(k) as Button, bool(_pending.get(k, false)))
	_place_dot(_menu_dot, _menu_button, any_pending())

func _place_dot(dot: ColorRect, button: Button, show: bool) -> void:
	if dot == null or not is_instance_valid(dot):
		return
	dot.visible = show
	if show and button != null and is_instance_valid(button):
		dot.position = Vector2(button.size.x - 12.0, 2.0)

func _has_deliverable_quest() -> bool:
	var state = GameApp.quest_state
	for id in state.quests:
		if state.is_finished(int(id)):
			continue
		if state.complete_reason(int(id)).is_empty():
			return true
	return false

func _has_open_event() -> bool:
	for row in GameApp.event_schedule:
		if row is Dictionary and str(row.get("state", "")) == "open":
			return true
	return false
