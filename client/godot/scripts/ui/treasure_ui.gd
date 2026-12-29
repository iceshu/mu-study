extends Control

const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
var hint := Button.new()
var panel := Panel.new()
var title := Label.new()
var loot := Label.new()
var remaining := Label.new()
var confirm := Button.new()
var tile := Vector2i.ZERO
var near := false

func _ready() -> void:
	name = "Treasure"
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	z_index = 16
	GameApp.treasure = {}
	GameApp.treasure_changed.connect(_update)
	GameApp.treasure_action("info")
	add_child(hint)
	PanelSkin.chip(hint, true)
	hint.add_theme_font_size_override("font_size", 15)
	hint.pressed.connect(_act)
	hint.hide()
	add_child(panel)
	panel.add_theme_stylebox_override("panel", PanelSkin.frame())
	panel.size = Vector2(420, 210)
	panel.hide()
	for label in [title, loot, remaining]:
		panel.add_child(label)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.add_theme_color_override("font_color", Color("ffdb8c"))
	title.add_theme_font_size_override("font_size", 21)
	title.position = Vector2(10, 8)
	title.size = Vector2(400, 38)
	loot.position = Vector2(20, 48)
	loot.size = Vector2(380, 60)
	loot.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	loot.add_theme_color_override("font_color", Color("fff2d9"))
	remaining.position = Vector2(10, 110)
	remaining.size = Vector2(400, 28)
	remaining.add_theme_font_size_override("font_size", 14)
	panel.add_child(confirm)
	PanelSkin.chip(confirm, true)
	confirm.position = Vector2(130, 150)
	confirm.size = Vector2(160, 44)
	confirm.pressed.connect(func():
		panel.hide()
		hint.visible = GameApp.treasure.stage > 0
		set_process(hint.visible)
		_process(0)
		if hint.visible and not near and GameApp.treasure.left > 0:
			_route())
	set_process(false)

func _update(state: Dictionary) -> void:
	tile = Vector2i(int(state.x), int(state.y))
	hint.visible = int(state.stage) > 0
	panel.visible = not str(state.get("msg", "")).is_empty()
	if hint.visible or panel.visible:
		move_to_front()
	set_process(hint.visible or panel.visible)
	if panel.visible:
		var attack := bool(state.get("ambush", false))
		title.text = "守卫伏击！" if attack else "寻宝结果"
		title.add_theme_color_override("font_color", Color("ff9066") if attack else Color("ffdb8c"))
		loot.text = state.msg
		remaining.text = "今日剩余  %d  次" % state.left
		confirm.text = "继续寻宝" if hint.visible and state.left > 0 else "知道了"
		hint.hide()
	elif hint.visible and state.left > 0 and state.mapId == GameApp.map_id and state.get("revealed", false):
		if get_parent()._panel == "bag":
			get_parent().close_panel()
		_route()
	_process(0)
	get_parent().queue_redraw()

func _route() -> void:
	var world: Node = get_parent()._map_world()
	if world:
		world._adventure.navigate_to({"map": GameApp.treasure.mapId, "tile": tile, "map_click": true, "treasure": true})

func _act() -> void:
	if near:
		GameApp.treasure_action("dig")
	else:
		_route()

func _process(_delta: float) -> void:
	panel.position = ((size - panel.size) / 2).round()
	if not hint.visible:
		return
	var state := GameApp.treasure
	var world: Node = get_parent()._map_world()
	var here: Vector2i = world._me.tile if world and is_instance_valid(world._me) else GameApp.my_pos
	var offset := (tile - here).abs()
	var distance := maxi(offset.x, offset.y)
	var local: bool = state.mapId == GameApp.map_id
	near = local and distance <= 1
	var route := "挖宝" if near else ("寻路  %d 格" % distance if local else "返回 " + str(state.mapId))
	hint.text = "藏宝图  %d/%d   |   %s" % [state.stage, state.stages, route]
	hint.size = Vector2(206, 44)
	hint.position = Vector2(roundf((size.x - hint.size.x) / 2), 60)
