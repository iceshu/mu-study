extends Control

const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const GOLD := Color("f4cb77")
const IVORY := Color("ffefd0")
const MUTED := Color("c5ae87")
const TIERS := ["", "青铜", "白银", "黄金"]
const METAL := [GOLD, Color("efa16d"), Color("cbe6ff"), GOLD]
var state: Dictionary
var panel := Panel.new()
var strip := Panel.new()
var refresh := Button.new()
var accept := Button.new()
var title := Label.new()
var route := Label.new()
var rules := Label.new()
var reward := Label.new()
var note := Label.new()
var status := Label.new()
var guide := Label.new()
var health := ColorRect.new()
var bearing := Polygon2D.new()

func _label(parent: Panel, label: Label, pos: Vector2, width: float, font_size: int, color: Color) -> void:
	parent.add_child(label)
	label.position = pos
	label.size = Vector2(width, 28)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)

func _line(parent: Panel, bar: ColorRect, pos: Vector2, span: Vector2, color: Color) -> void:
	parent.add_child(bar)
	bar.position = pos
	bar.size = span
	bar.color = color
	bar.mouse_filter = MOUSE_FILTER_IGNORE

func _ready() -> void:
	name = "Escort"
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	z_index = 17
	for box in [panel, strip]:
		add_child(box)
		box.add_theme_stylebox_override("panel", PanelSkin.frame())
		box.hide()
	panel.size = Vector2(476, 286)
	_label(panel, title, Vector2(38, 14), 400, 22, GOLD)
	_line(panel, ColorRect.new(), Vector2(22, 52), Vector2(432, 1), Color("806334"))
	_label(panel, route, Vector2(8, 62), 460, 17, IVORY)
	_label(panel, rules, Vector2(8, 93), 460, 14, MUTED)
	_line(panel, ColorRect.new(), Vector2(22, 132), Vector2(432, 40), Color("392b1c"))
	_label(panel, reward, Vector2(8, 138), 460, 16, GOLD)
	_label(panel, note, Vector2(8, 182), 460, 14, IVORY)
	var close := Button.new()
	for b in [close, refresh, accept]:
		panel.add_child(b)
		PanelSkin.chip(b, b == accept)
	close.position = Vector2(426, 5)
	close.text = "×"
	close.pressed.connect(func(): panel.hide(); set_process(false))
	refresh.position = Vector2(22, 222)
	accept.position = Vector2(246, 222)
	refresh.size = Vector2(208, 46)
	accept.size = refresh.size
	refresh.pressed.connect(func(): GameApp.escort_action("refresh"))
	accept.pressed.connect(func(): GameApp.escort_action("accept"))
	strip.size = Vector2(300, 68)
	strip.mouse_filter = MOUSE_FILTER_IGNORE
	_label(strip, status, Vector2(6, 1), 288, 15, GOLD)
	_line(strip, ColorRect.new(), Vector2(14, 30), Vector2(272, 6), Color("4d2721"))
	_line(strip, health, Vector2(14, 30), Vector2(272, 6), Color("83d699"))
	_label(strip, guide, Vector2(35, 37), 256, 14, IVORY)
	strip.add_child(bearing)
	bearing.position = Vector2(24, 51)
	bearing.polygon = PackedVector2Array([Vector2(10, 0), Vector2(-8, -7), Vector2(-4, 0), Vector2(-8, 7)])
	bearing.color = GOLD
	GameApp.escort_changed.connect(_update)
	set_process(false)

func _update(data: Dictionary) -> void:
	state = data
	strip.visible = data.active
	panel.visible = not data.active
	set_process(true)
	var tier := int(data.tier)
	if data.active:
		status.text = "%s镖车  %d/%d    路程 %d%%    %ds" % [TIERS[tier], data.hp, data.maxHp, 100.0 * data.step / data.total, data.seconds]
		health.size.x = 272.0 * data.hp / data.maxHp
		health.color = Color("ff7354") if data.enemies > 0 else Color("83d699")
	elif data.get("settled", false):
		panel.size.y = 190
		title.text = "商队押镖   ·   结算"
		title.add_theme_color_override("font_color", GOLD)
		route.text = "今日剩余  %d  次" % data.left
		rules.text = "返回勇者酒馆可再次接镖"
		reward.text = data.msg
		note.text = ""
		refresh.hide()
		accept.hide()
	else:
		panel.size.y = 286
		refresh.show()
		accept.show()
		title.text = "商队押镖   ·   %s镖车" % TIERS[tier]
		title.add_theme_color_override("font_color", METAL[tier])
		route.text = "勇者酒馆     ———     南部驿站  (%d, %d)" % [data.destX, data.destY]
		rules.text = "跟车 %d 格内   /   劫匪 %d 波   /   限时 %d 秒   /   离图放弃" % [data.radius, data.waves, data.seconds]
		reward.text = "满血   ·   金币 %d     经验 %d     祝福宝石 ×%d" % [data.gold*tier, data.exp*tier, 2*tier]
		note.text = data.msg if data.msg != "" else "奖励随剩余耐久降低，同行全程的队友另得半奖"
		refresh.text = "已达最高品质" if tier == 3 else "刷新升品  ·  %d 金币" % data.fee
		refresh.disabled = tier == 3 or data.left == 0
		accept.text = "接镖出发  ·  今日余 %d 次" % data.left
		accept.disabled = data.left == 0
	_process(0)

func _process(_delta: float) -> void:
	panel.position = ((size - panel.size) / 2).round()
	if not strip.visible:
		return
	strip.position = Vector2(roundf((size.x - strip.size.x) / 2), 106 if GameApp.treasure.get("stage", 0) > 0 else 56)
	var world: Node = get_parent()._map_world()
	var here: Vector2i = world._me.tile if world and is_instance_valid(world._me) else GameApp.my_pos
	var delta := Vector2i(int(state.x), int(state.y)) - here
	var distance := maxi(absi(delta.x), absi(delta.y))
	var direction := Vector2(delta)
	var cam := get_viewport().get_camera_3d()
	if cam:
		var local := cam.global_basis.inverse() * Vector3(delta.x, 0, delta.y)
		direction = Vector2(local.x, -local.y)
	bearing.rotation = direction.angle()
	bearing.visible = distance > 0
	var action := "跟随" if distance <= state.radius else "离队停驶"
	if state.enemies > 0:
		action = "伏击 %d/%d 波 · 余 %d 人" % [state.wave, state.waves, state.enemies]
	guide.text = state.msg if state.msg != "" else "距车 %d 格    %s" % [distance, action]
