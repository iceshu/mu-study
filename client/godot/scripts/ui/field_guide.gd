extends Control

const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const TEAL := Color("85e6cf")
const GOLD := Color("ffda8c")
var hud
var state := {}
var deadline := 0
var tab := Button.new()
var action := Button.new()
var chart := Button.new()
var leave := Button.new()
var prompt := Button.new()
var opened := false:
	set(value):
		if opened != value:
			opened = value
			queue_redraw()
var near := false
var seconds := 0
var here := Vector2i.ZERO

func _ready() -> void:
	name = "FieldGuide"
	hud = get_parent()
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	z_index = 18
	for b in [tab, action, chart, prompt, leave]:
		add_child(b)
		PanelSkin.chip(b, b != chart)
		b.add_theme_font_size_override("font_size", 16)
		b.hide()
	tab.pressed.connect(func(): opened = not opened)
	action.pressed.connect(_cave)
	prompt.pressed.connect(_cave)
	leave.text = "离开"
	leave.pressed.connect(func(): GameApp.treasure_action("leaveCave"))
	chart.pressed.connect(func():
		_close()
		hud.get_node("Treasure")._act())
	GameApp.field_changed.connect(_receive)
	set_process(false)

func _receive(data: Dictionary) -> void:
	state = data
	deadline = Time.get_ticks_msec() + int(data.get("seconds", 0)) * 1000
	set_process(true)
	_process(0)
	hud._refresh_map_title()
	hud.queue_redraw()
	queue_redraw()

func _close() -> void:
	opened = false
	if hud._panel == "map": hud.close_panel()

func _cave() -> void:
	_close()
	if state.has("cave"):
		if state.guards == 0 and not state.paid:
			GameApp.treasure_action("claimCave")
	elif near:
		GameApp.treasure_action("cave")
	else:
		var world: Node = hud._map_world()
		if world:
			world._adventure.navigate_to({"map": GameApp.map_id, "tile": Vector2i(state.x, state.y), "map_click": true, "treasure": true})

func _process(_delta: float) -> void:
	var world: Node = hud._map_world()
	var pos: Vector2i = world._me.tile if world and is_instance_valid(world._me) else GameApp.my_pos
	var left := maxi(0, ceili((deadline - Time.get_ticks_msec()) / 1000.0))
	if here != pos or seconds != left:
		here = pos
		seconds = left
		queue_redraw()
	var local: bool = state.get("map") == GameApp.map_id
	var field: bool = local and state.has("site")
	var inside: bool = local and state.has("cave")
	var rect: Rect2 = hud._panel_rect(size)
	tab.visible = field and hud._panel == "map" and not hud._travel.expanded and not hud._panel_closing
	if not tab.visible:
		opened = false
	elif get_index() < hud._panel_host.get_index():
		# GUI hit testing uses sibling order, not z_index. Stay above the map shield.
		move_to_front()
	mouse_filter = MOUSE_FILTER_STOP if opened else MOUSE_FILTER_IGNORE
	if field:
		var offset: Vector2i = (Vector2i(state.x, state.y) - here).abs()
		near = maxi(offset.x, offset.y) <= 1
		tab.position = rect.position + Vector2(20, 8)
		tab.size = Vector2(174, 44)
		tab.text = "返回本地地图" if opened else "%s  ·  探洞寻宝" % state.weather
		action.text = "今日已领取" if state.done else ("进入洞穴" if near else "寻路至洞口")
		action.disabled = state.done
		chart.disabled = not _chart_here()
		chart.text = "未定位" if chart.disabled else ("刷新次数" if GameApp.treasure.left == 0 else "追踪宝藏")
		if not chart.disabled and GameApp.treasure.left > 0:
			var delta_tile := (Vector2i(GameApp.treasure.x, GameApp.treasure.y) - here).abs()
			if maxi(delta_tile.x, delta_tile.y) <= 1:
				chart.text = "精准挖宝" if delta_tile == Vector2i.ZERO else "挖宝"
		for b in [action, chart]:
			b.position = rect.position + Vector2(rect.size.x - 189, rect.size.y * (0.50 if b == action else 0.80) - 22)
			b.size = Vector2(150, 44)
	action.visible = opened
	chart.visible = opened
	prompt.visible = hud._panel == "" and (inside or (field and near and not state.done))
	leave.visible = inside and prompt.visible and not state.paid
	if prompt.visible:
		if inside:
			prompt.disabled = state.guards > 0 or state.paid
			var task: String = "剩余 %d 名守藏者" % state.guards if state.guards else ("已领取 · 回城" if state.paid else "领取藏宝图")
			prompt.text = "%s  ·  %s  |  %ds" % [state.cave, task, seconds]
		else:
			prompt.disabled = false
			prompt.text = "进入隐藏洞穴  ·  " + state.site
		prompt.size = Vector2(320, 44)
		prompt.position = Vector2((size.x - prompt.size.x) / 2, 120 if field and GameApp.treasure.get("stage",0) else 65)
		leave.position = prompt.position + Vector2(prompt.size.x + 5, 0)

func _chart_here() -> bool:
	return GameApp.treasure.get("stage", 0) > 0 and GameApp.treasure.mapId == GameApp.map_id

func _line(p: Vector2, text: String, px: int, tint: Color) -> void:
	draw_string(MuTheme.body_font(), p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, tint)

func _draw() -> void:
	if not opened: return
	var r: Rect2 = hud._panel_rect(size)
	draw_rect(Rect2(Vector2.ZERO, size), Color("09070795"))
	MuTheme.draw_panel(self, r)
	var origin := r.position
	var h := r.size.y
	var x := origin.x + 36
	var inner := Rect2(origin + Vector2(19, h * 0.15), Vector2(r.size.x - 38, h * 0.80))
	draw_rect(inner, Color("1e1510f5"))
	draw_rect(Rect2(inner.position, Vector2(inner.size.x, h * 0.20)), Color("162626"))
	draw_rect(inner, Color("99703c"), false, 1.5)
	MuTheme.draw_gold_corners(self, inner, 12)
	_line(origin + Vector2(292, 38), "野外手札", 24, GOLD)
	_line(origin + Vector2(508, 37), "当前位置  %d, %d" % [here.x, here.y], 15, TEAL)
	for pct in [0.15, 0.35, 0.65]:
		draw_line(Vector2(x-10, origin.y+h*pct), Vector2(r.end.x-26, origin.y+h*pct), Color("89673e"))
	var y := origin.y + h * 0.25
	_line(Vector2(x+6,y+7), state.weather, 23, TEAL)
	_line(Vector2(x+95,y+6), "对怪直击   ·   物理 +%d%%     魔法 +%d%%" % [state.physical, state.magic], 18, GOLD)
	_line(Vector2(x+464,y+6), "%02d:%02d 后变天" % [seconds / 60, seconds % 60], 16, TEAL)
	y = origin.y + h * 0.50
	draw_line(Vector2(x-4,y-23), Vector2(x-4,y+23), TEAL, 3)
	_line(Vector2(x+10,y-13), "隐藏洞穴   /   %s    (%d, %d)" % [state.site, state.x, state.y], 21, TEAL)
	_line(Vector2(x+10,y+21), "120 秒内击败 3 只%s  ·  每图每日领藏宝图 ×1" % state.monster, 16, MuTheme.TEXT_MAIN)
	y = origin.y + h * 0.80
	var title := "藏宝图   /   暂无本地线索"
	var note := "背包使用藏宝图，按坐标前往挖掘"
	if _chart_here():
		var t := GameApp.treasure
		title = "藏宝图   /   第 %d/%d 段    (%d, %d)" % [t.stage, t.stages, t.x, t.y]
		note = "一格内可挖  ·  正中坐标额外 +%d 金币" % state.exactGold
	draw_line(Vector2(x-4,y-23), Vector2(x-4,y+23), GOLD, 3)
	_line(Vector2(x+10,y-13), title, 21, GOLD)
	_line(Vector2(x+10,y+21), note, 16, MuTheme.TEXT_MAIN)
