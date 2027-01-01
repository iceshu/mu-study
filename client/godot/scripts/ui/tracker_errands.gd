extends HBoxContainer
## Shortcuts reflect only received snapshots. Opening daily/chain fetches fresh data.
const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const MU = preload("res://scripts/ui/mu_theme.gd")
var daily := Button.new()
var chain := Button.new()
var hud: Control
var _date := ""

func _ready() -> void:
	name = "TrackerErrands"
	hud = get_parent()
	mouse_filter = MOUSE_FILTER_IGNORE
	for b in [daily, chain]:
		add_child(b)
		PanelSkin.chip(b)
		b.custom_minimum_size.x = 92
		b.add_theme_font_size_override("font_size", MU.FS_TINY)
	daily.pressed.connect(hud.open_daily)
	chain.pressed.connect(func(): hud.open_daily().open_chain())
	GameApp.daily_changed.connect(_daily)
	GameApp.chain_changed.connect(_chain)
	_daily()

func _daily() -> void:
	var state: Dictionary = GameApp.daily_state
	if _date != state.get("date", ""):
		_date = state.get("date", "")
		chain.text = ""
	var tasks: Array = state.get("tasks", [])
	var done := 0
	for task in tasks:
		if task.count >= task.target: done += 1
	daily.text = "日常 %d/%d" % [done, tasks.size()] if tasks else ""
	if chain.text == "" and tasks: chain.text = "每日任务链"
	sync()

func _chain(data: Dictionary) -> void:
	if not data.get("rings") is Array: return
	chain.text = "任务链 %d/%d" % [data.done, data.rings.size()]
	sync()

func sync() -> void:
	var safe: Rect2 = hud._safe_rect()
	var card: Rect2 = hud.quest_tracker.get_rect()
	daily.visible = daily.text != ""
	chain.visible = chain.text != ""
	visible = hud.quest_tracker.visible and hud._tracker_tab == "quest" and (daily.visible or chain.visible) and not hud.chat_expanded()
	position = card.position + Vector2(0, card.size.y + 8)
	if safe.size.y < 520:
		visible = visible and not hud.onboarding.visible
	elif hud.onboarding.visible:
		position.y += hud.onboarding.size.y + 4
