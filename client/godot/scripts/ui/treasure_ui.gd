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
var preview := ""

func _ready() -> void:
	name = "Treasure"
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	z_index = 16
	GameApp.treasure = {}
	GameApp.treasure_changed.connect(_update)
	_request_route()
	add_child(hint)
	PanelSkin.chip(hint, true)
	for mode in ["normal", "hover", "pressed"]:
		var face := PanelSkin.face(true)
		face.bg_color = Color("251b14") if mode == "normal" else Color("533221")
		hint.add_theme_stylebox_override(mode, face)
	hint.add_theme_font_size_override("font_size", 15)
	hint.pressed.connect(_act)
	hint.hide()
	add_child(panel)
	panel.add_theme_stylebox_override("panel", PanelSkin.frame())
	panel.size = Vector2(420, 234)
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
	remaining.size = Vector2(400, 48)
	remaining.add_theme_font_size_override("font_size", 14)
	panel.add_child(confirm)
	PanelSkin.chip(confirm, true)
	confirm.position = Vector2(130, 170)
	confirm.size = Vector2(160, 44)
	confirm.pressed.connect(func():
		panel.hide()
		hint.visible = GameApp.treasure.stage > 0
		set_process(hint.visible)
		_process(0)
		if hint.visible and not near and GameApp.treasure.left > 0:
			_route())
	set_process(false)

# Map construction can finish before the login bootstrap unlocks commands.
func _request_route() -> void:
	if GameApp.offline: return
	if not GameApp.client.game_commands_enabled:
		get_tree().create_timer(0.5).timeout.connect(_request_route)
		return
	GameApp.treasure_action("info")

func _update(state: Dictionary) -> void:
	tile = Vector2i(int(state.x), int(state.y))
	var mult := int(state.stage) + 1 if state.stages == 3 else 1
	preview = "祝福宝石、药水各%d" % mult
	if state.has("baseGold"):
		preview = "%d 金币 · " % (int(state.baseGold) * mult) + preview
	if state.stages == 1 and state.get("advancedPct", 0) > 0:
		preview += " · %d%% 高级图" % state.advancedPct
	if state.get("ambushPct", 0) > 0:
		preview += " · %d%% 伏击" % state.ambushPct
	hint.visible = int(state.stage) > 0 and not state.get("field", {}).has("cave")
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
		if hint.visible:
			remaining.text += "   ·   待挖 %d/%d 段  (%d, %d)" % [state.stage, state.stages, tile.x, tile.y]
			remaining.text += "\n" + ("下段预览：" + preview if state.left > 0 else "进度保留，明日刷新续挖")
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
	if GameApp.treasure.left <= 0:
		GameApp.treasure_action("info")
	elif near:
		GameApp.treasure_action("dig")
	else:
		_route()

func _process(_delta: float) -> void:
	panel.position = ((size - panel.size) / 2).round()
	hint.modulate.a = 0.0 if get_parent()._panel == "map" else 1.0
	hint.mouse_filter = MOUSE_FILTER_IGNORE if get_parent()._panel == "map" else MOUSE_FILTER_STOP
	if not hint.visible:
		return
	var state := GameApp.treasure
	var world: Node = get_parent()._map_world()
	var here: Vector2i = world._me.tile if world and is_instance_valid(world._me) else GameApp.my_pos
	var offset := (tile - here).abs()
	var distance := maxi(offset.x, offset.y)
	var local: bool = state.mapId == GameApp.map_id
	near = local and distance <= 1
	if near and world and world.PVP_SAFE.has(GameApp.map_id) and world._in_pvp_safe(here):
		near = false
	var route := "挖宝" if near else ("寻路  %d 格" % distance if local else "返回 " + str(state.mapId))
	if near and distance == 0 and state.get("field", {}).has("exactGold"):
		route = "精准挖宝 +%d" % state.field.exactGold
	if state.left <= 0:
		route = "明日续挖 · 刷新"
	hint.text = "%s %d/%d (%d,%d) · 余%d次 | %s\n%s" % ["高级图" if state.stages == 3 else "藏宝图", state.stage, state.stages, tile.x, tile.y, state.left, route, preview]
	hint.size = Vector2(maxf(322, hint.get_combined_minimum_size().x), 54)
	hint.position = Vector2(roundf((size.x - hint.size.x) / 2), 60)
