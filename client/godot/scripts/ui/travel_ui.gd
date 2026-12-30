extends Control

const PanelSkin =  preload("res://scripts/ui/hud_panel_style.gd")
var expanded := false
var tab := Button.new()
var scroll := ScrollContainer.new()
var rows := VBoxContainer.new()
var status := Label.new()
var snapshot := {}
var deadline := 0
var seconds := 0
var pending := false

func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	visible = false
	add_child(tab)
	PanelSkin.chip(tab, true)
	tab.text = "快速旅行"
	tab.pressed.connect(_toggle)
	add_child(status)
	status.add_theme_color_override("font_color", MuTheme.TEXT_SUB)
	add_child(scroll)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.add_child(rows)
	rows.size_flags_horizontal = SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 6)
	GameApp.travel_changed.connect(_receive)
	set_process(false)

func fit(rect: Rect2, active: bool) -> void:
	visible = active
	if not active:
		expanded = false
		set_process(false)
		return
	position = rect.position
	size = rect.size
	_refresh_layout()

func _refresh_layout() -> void:
	mouse_filter = MOUSE_FILTER_STOP if expanded else MOUSE_FILTER_IGNORE
	tab.position = Vector2(size.x * 0.5 - 61, 10)
	tab.size = Vector2(122, 44)
	tab.text = "返回地图" if expanded else "快速旅行"
	scroll.visible = expanded
	status.visible = expanded
	status.position = Vector2(24, 62)
	scroll.position = Vector2(20, 94)
	scroll.size = size - Vector2(40, 110)
	queue_redraw()

func _toggle() -> void:
	expanded = not expanded
	_refresh_layout()
	set_process(false)
	if expanded:
		pending = false
		_clear()
		scroll.scroll_vertical = 0
		status.text = "正在查询…" if GameApp.request_travel() else "请连接服务器查看旅行点"

func _draw() -> void:
	if expanded:
		PanelSkin.draw_window(self, Rect2(Vector2.ZERO, size))
		draw_string(MuTheme.title_font(), Vector2(24, 39), "快速旅行", HORIZONTAL_ALIGNMENT_LEFT, 180, 23, MuTheme.TEXT_GOLD)

func _clear() -> void:
	for child in rows.get_children():
		rows.remove_child(child)
		child.queue_free()

func _receive(data: Dictionary) -> void:
	if not visible or not expanded:
		return
	snapshot = data
	pending = data.get("moved", false)
	seconds = int(data.get("remaining", 0))
	deadline = Time.get_ticks_msec() + seconds * 1000
	set_process(seconds > 0 and not pending)
	_render()

func _process(_dt: float) -> void:
	var left := maxi(0, ceili((deadline - Time.get_ticks_msec()) / 1000.0))
	if seconds == left:
		return
	seconds = left
	if seconds == 0:
		set_process(false)
		_render()
	else:
		_summary()

func _summary() -> void:
	var clock := "冷却剩余 %d 秒" % seconds if seconds else "冷却 %d 秒" % int(snapshot.get("cooldownSec", 0))
	status.text = "持有 %d 金币     ·     %s     ·     首次到访地图即可解锁" % [int(snapshot.get("gold", 0)), clock]

func _render() -> void:
	_clear()
	_summary()
	var msg := str(snapshot.get("msg", ""))
	if not msg.is_empty():
		status.text = {"dead":"死亡时无法旅行", "in event":"活动中无法旅行", "level too low":"等级不足", "not enough gold":"金币不足"}.get(msg, msg)
	if pending:
		status.text = "正在前往目的地…"
		return
	for point in snapshot.get("points", []):
		var here: bool = point.current
		var unlocked: bool = point.unlocked
		var row := PanelContainer.new()
		row.add_theme_stylebox_override("panel", PanelSkin.face(here))
		rows.add_child(row)
		var line := HBoxContainer.new()
		row.add_child(line)
		var title := Label.new()
		title.size_flags_horizontal = SIZE_EXPAND_FILL
		title.text = "  %s    Lv.%d" % [point.name, maxi(1, int(point.minLevel))]
		title.add_theme_color_override("font_color", MuTheme.TEXT_GOLD if here else (MuTheme.TEXT_MAIN if unlocked else MuTheme.TEXT_MUTED))
		line.add_child(title)
		var fare := Label.new()
		fare.text = "%d 金币     " % int(point.fee)
		fare.add_theme_color_override("font_color", MuTheme.TEXT_SUB)
		line.add_child(fare)
		var action := Button.new()
		line.add_child(action)
		action.custom_minimum_size.x = 116
		action.text = "当前位置" if here else ("未到访" if not unlocked else ("冷却中" if seconds else "传送"))
		action.disabled = here or not unlocked or seconds > 0
		PanelSkin.chip(action, not action.disabled)
		action.pressed.connect(_go.bind(str(point.mapId)))

func _go(id: String) -> void:
	if pending:
		return
	pending = GameApp.request_travel(id)
	status.text = "正在请求…" if pending else "请连接服务器"
