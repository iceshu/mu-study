extends Control

const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
# Suggested hunting bands from configs/spawns.yaml + monsters.yaml; these
# never grant access. The lower bound and all travel gates come from 1215.
const HUNT_TO := {
	"lorencia":9, "noria":19, "devias":36, "dungeon":69, "loren":102,
	"crywolf":134, "raklion":142, "atlans":107, "elbeland":150,
	"darkforest":150, "tarkan":129, "kanturu":175, "icarus":146,
	"calmness":175, "karutan":215, "kalima":215,
}
const MINT := Color("85e6bd")
const AMBER := Color("ffbe72")
var expanded := false
var tab := Button.new()
var scroll := ScrollContainer.new()
var rows := VBoxContainer.new()
var status := Label.new()
var hint := Label.new()
var snapshot := {}
var deadline := 0
var seconds := 0
var pending := false
var unlocked_count := 0

func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	visible = false
	add_child(tab)
	PanelSkin.chip(tab, true)
	tab.pressed.connect(_toggle)
	for label in [status, hint]:
		add_child(label)
		label.add_theme_color_override("font_color", MuTheme.TEXT_SUB)
		label.add_theme_font_size_override("font_size", 15)
		label.clip_text = true
	add_child(scroll)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.add_child(rows)
	rows.size_flags_horizontal = SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 5)
	GameApp.travel_changed.connect(_receive)
	GameApp.boss_schedule_changed.connect(_refresh_markers)
	GameApp.timed_changed.connect(_refresh_markers)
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
	tab.position = Vector2(size.x * 0.5 - 72, 9)
	tab.size = Vector2(144, 44)
	tab.text = "返回本地地图" if expanded else "世界地图 · 旅行"
	for node in [scroll, status, hint]:
		node.visible = expanded
	status.position = Vector2(22, 60)
	hint.position = Vector2(22, size.y - 36)
	status.size.x = size.x - 44
	hint.size.x = size.x - 44
	scroll.position = Vector2(18, 88)
	scroll.size = size - Vector2(36, 130)
	queue_redraw()

func _toggle() -> void:
	expanded = not expanded
	_refresh_layout()
	set_process(false)
	if expanded:
		pending = false
		snapshot = {}
		_clear()
		hint.text = "首次到访解锁快速旅行   ·   找勇者大陆传送使者 (53,63) 普通传送，另计路费"
		scroll.scroll_vertical = 0
		status.text = "正在查询…" if GameApp.request_travel() else "请连接服务器查看旅行点"

func _draw() -> void:
	if expanded:
		PanelSkin.draw_window(self, Rect2(Vector2.ZERO, size))
		draw_string(MuTheme.title_font(), Vector2(24, 39), "世界地图", HORIZONTAL_ALIGNMENT_LEFT, 120, 23, MuTheme.TEXT_GOLD)
		if not snapshot.is_empty():
			var count := "已解锁  %d / %d" % [unlocked_count, rows.get_child_count()]
			draw_string(MuTheme.body_font(), Vector2(size.x - 208, 38), count, HORIZONTAL_ALIGNMENT_RIGHT, 148, 17, MINT)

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
	var clock := "冷却剩余 %d 秒" % seconds if seconds else "共享冷却 %d 秒" % int(snapshot.get("cooldownSec", 0))
	status.text = "Lv.%d     ·     持有 %d 金币     ·     快速旅行至出生点     ·     %s" % [GameApp.level, int(snapshot.get("gold", 0)), clock]

func _render() -> void:
	_clear()
	unlocked_count = 0
	queue_redraw()
	_summary()
	var msg := str(snapshot.get("msg", ""))
	if not msg.is_empty():
		status.text = {"dead":"死亡时无法旅行", "in event":"活动中无法旅行", "level too low":"等级不足", "not enough gold":"金币不足"}.get(msg, msg)
	if pending:
		status.text = "正在前往目的地…"
		return
	var points: Array = snapshot.get("points", []).duplicate()
	points.sort_custom(func(a, b): return int(a.minLevel) < int(b.minLevel))
	for point in points:
		_add_zone(point)
	_refresh_markers()

func _label(parent: Control, text: String, color: Color, px: int) -> Label:
	var label := Label.new()
	label.text = text
	label.clip_text = true
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_size_override("font_size", px)
	parent.add_child(label)
	return label

func _add_zone(point: Dictionary) -> void:
	var here: bool = point.current
	var minimum := maxi(1, int(point.minLevel))
	var high := maxi(minimum, int(HUNT_TO.get(point.mapId, minimum)))
	var suitable := GameApp.level >= minimum and GameApp.level <= high
	if point.unlocked:
		unlocked_count += 1
	var row := PanelContainer.new()
	row.set_meta("point", point)
	row.add_theme_stylebox_override("panel", PanelSkin.face(here))
	rows.add_child(row)
	var line := HBoxContainer.new()
	row.add_child(line)
	var zone := VBoxContainer.new()
	zone.size_flags_horizontal = SIZE_EXPAND_FILL
	zone.size_flags_stretch_ratio = 0.8
	zone.add_theme_constant_override("separation", 0)
	line.add_child(zone)
	_label(zone, point.name, MuTheme.TEXT_GOLD if here else MuTheme.TEXT_MAIN, 18)
	var band := "%d–%d" % [minimum, high] if high > minimum else "%d+" % minimum
	_label(zone, "推荐 Lv." + band + ("  ·  适合你" if suitable else ""), MINT if suitable else MuTheme.TEXT_SUB, 14)
	var markers := VBoxContainer.new()
	markers.name = "Markers"
	markers.size_flags_horizontal = SIZE_EXPAND_FILL
	markers.alignment = BoxContainer.ALIGNMENT_CENTER
	markers.add_theme_constant_override("separation", 0)
	line.add_child(markers)
	var action := Button.new()
	line.add_child(action)
	action.custom_minimum_size.x = 154
	action.add_theme_font_size_override("font_size", 16)
	var reason := ""
	if here:
		reason = "当前位置"
	elif GameApp.level < minimum:
		reason = "需 Lv.%d" % minimum if point.unlocked else "未访 · 需 Lv.%d" % minimum
	elif not point.unlocked:
		reason = "未到访"
	elif GameApp.hp <= 0:
		reason = "请先复活"
	elif seconds:
		reason = "冷却中"
	elif int(snapshot.get("gold", 0)) < int(point.fee):
		reason = "金币不足"
	action.disabled = not reason.is_empty()
	action.text = reason if action.disabled else "传送 · %d 金币" % int(point.fee)
	if reason in ["金币不足", "冷却中"]:
		action.text += " · %d 金" % int(point.fee)
	PanelSkin.chip(action, not action.disabled)
	if here or reason == "金币不足":
		action.add_theme_color_override("font_disabled_color", MuTheme.TEXT_GOLD if here else AMBER)
	action.pressed.connect(_go.bind(str(point.mapId)))

# Keep buttons in place when the boss or timed-event feed changes mid-scroll.
func _refresh_markers() -> void:
	if not expanded:
		return
	for row in rows.get_children():
		var point: Dictionary = row.get_meta("point")
		var markers := row.get_child(0).get_node("Markers")
		for old in markers.get_children():
			markers.remove_child(old)
			old.queue_free()
		for boss in GameApp.boss_schedule:
			if boss.map == point.mapId:
				_marker(markers, true, boss.name + (" · 已刷新" if boss.alive else " · 待刷新"), AMBER if boss.alive else MuTheme.TEXT_SUB)
				break
		# Potential sites from configs/events.yaml. Hunt selects just one;
		# only the actual site in the timed broadcast gets a live flag.
		var event := {"lorencia":"首领突袭", "devias":"黄金哥布林追猎", "noria":"黄金哥布林追猎"}.get(point.mapId, "") as String
		for timed in GameApp.timed_rows:
			if int(timed.endMs) > Time.get_ticks_msec() + GameApp.timed_offset_ms and str(timed.get("location", "")).contains(point.name + " ("):
				event = timed.name + " · 进行中"
				break
		if not event.is_empty():
			_marker(markers, false, event, MINT)
		if markers.get_child_count() == 0:
			_label(markers, "已解锁" if point.unlocked else "首次到访解锁", MuTheme.TEXT_SUB, 14)

func _marker(parent: Control, crown: bool, text: String, color: Color) -> void:
	var label := _label(parent, "      " + text, color, 14)
	label.draw.connect(func():
		var shape := [Vector2(1,6), Vector2(6,10), Vector2(9,4), Vector2(12,10), Vector2(17,6), Vector2(15,16), Vector2(3,16)] if crown else [Vector2(3,4), Vector2(17,4), Vector2(13,8), Vector2(17,12), Vector2(5,12), Vector2(5,18), Vector2(3,18)]
		label.draw_colored_polygon(PackedVector2Array(shape), color)
	)

func _go(id: String) -> void:
	if pending:
		return
	pending = GameApp.request_travel(id)
	if pending:
		set_process(false)
	status.text = "正在请求…" if pending else "请连接服务器"
