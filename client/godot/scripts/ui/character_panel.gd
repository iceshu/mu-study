extends Control
## Character sheet. Only display synchronized stats; a dash is not a zero.
const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const KEYS := ["str", "agi", "vit", "ene"]
const GOLD := Color("f5ca78")
const IVORY := Color("fff2d6")
const SUB := Color("c9bda9")
const LINE := Color("534125")
const SHEET := Vector2(508, 354)
var hud: Control
var plus: Array[Button] = []

func _ready() -> void:
	name = "CharacterPanel"
	hud = get_parent()
	z_index = 22
	size = SHEET
	hide()
	var close := _button("Close", "×", Vector2(454, 8))
	close.pressed.connect(_close)
	for i in KEYS.size():
		var b := _button(KEYS[i], "+", Vector2(197, 104 + 46 * i))
		b.pressed.connect(_allocate.bind(KEYS[i]))
		plus.append(b)
	hud.resized.connect(_layout)
	GameApp.stat_points_changed.connect(_refresh)
	GameApp.attr_sync.connect(_refresh)
	GameApp.achievements_changed.connect(_refresh)
	GameApp.exp_gain.connect(_refresh)
	GameApp.damage_event.connect(_refresh)

func _button(id: String, caption: String, pos: Vector2) -> Button:
	var b := Button.new()
	b.name = id
	b.text = caption
	b.position = pos
	PanelSkin.chip(b, caption == "+")
	b.add_theme_font_size_override("font_size", 22)
	add_child(b)
	return b

func open() -> void:
	if hud._panel != "" or hud._has_blocking_overlay(): return
	move_to_front()
	show()
	_layout()
	_refresh()
	hud._sync_panel_chrome_visibility()

func _close() -> void:
	hide()
	hud._sync_panel_chrome_visibility()

func _layout() -> void:
	if not visible: return
	var area: Rect2 = hud._safe_rect().grow(-10)
	var right: float = hud._skill_cluster_rect(hud._vp()).position.x - 10
	var fit := minf(1.0, minf(area.size.x / SHEET.x, area.size.y / SHEET.y))
	scale = Vector2.ONE * fit
	position = (area.get_center() - SHEET * fit * 0.5).floor()
	position.x = maxf(area.position.x, minf(position.x, right - SHEET.x * fit))

func _input(event: InputEvent) -> void:
	if not visible: return
	if PanelSkin.outside_press(self, event) or (event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE):
		_close()
		get_viewport().set_input_as_handled()

func _process(_delta: float) -> void:
	if visible and hud._panel != "": _close()

func _allocate(key: String) -> void:
	if visible and GameApp.free_points > 0: GameApp.request_add_stat(key)

func _refresh(_payload = null) -> void:
	if not visible: return
	for b in plus: b.disabled = GameApp.free_points <= 0
	queue_redraw()

func _text(x: int, baseline: int, width: int, value: String, color := SUB, px := 15, right := false) -> void:
	var font := MuTheme.body_font()
	if not font: font = ThemeDB.fallback_font
	draw_string(font, Vector2(x, baseline), value, HORIZONTAL_ALIGNMENT_RIGHT if right else HORIZONTAL_ALIGNMENT_LEFT, width, px, color)

# JSON numbers can arrive as floats. Missing keys mean an older server, not 0%.
func _combat_value(key: String) -> String:
	var attrs := GameApp.latest_attrs
	if not attrs.has(key): return "—"
	return str(int(attrs[key])) + ("%" if key.ends_with("Pct") else "")

func _draw() -> void:
	PanelSkin.draw_window(self, Rect2(Vector2.ZERO, size))
	_text(20, 37, 110, "角色属性", GOLD, 22)
	_text(140, 36, 208, "%s   Lv.%d" % [ServerRules.class_name_of(GameApp.my_class), GameApp.level], IVORY, 17)
	_text(308, 36, 130, "战力  " + _combat_value("power"), GOLD, 17, true)
	draw_rect(Rect2(252, 70, 1, 264), LINE)
	_text(22, 90, 88, "基础属性", GOLD, 17)
	var points := GameApp.free_points
	draw_style_box(PanelSkin.face(points > 0), Rect2(112, 68, 129, 30))
	_text(122, 89, 110, "剩余点数  %d" % points, GOLD if points > 0 else SUB, 15, true)
	var title := str(GameApp.achievements.get("title", ""))
	var values := [GameApp.stat_str, GameApp.stat_agi, GameApp.stat_vit, GameApp.stat_ene, "—"]
	for i in values.size():
		var y := 132 + i * 46
		draw_rect(Rect2(20, y + 15, 164, 1), LINE)
		_text(25, y, 60, ["力量", "敏捷", "体力", "智力", "统率"][i], SUB, 16)
		_text(84, y, 94, str(values[i]), IVORY, 20, true)
	var vitals := [["生命", GameApp.hp, GameApp.max_hp, Color("e36a59")],
		["魔力", GameApp.mp, GameApp.max_mp, Color("65a6ed")],
		["经验", GameApp.exp, ServerRules.exp_to_next(GameApp.level), GOLD]]
	for i in vitals.size():
		var row: Array = vitals[i]
		var y := 86 + 34 * i
		_text(269, y, 45, row[0], row[3])
		_text(312, y, 175, "%d / %d" % [row[1], row[2]], IVORY, 15, true)
		draw_rect(Rect2(269, y + 6, 218, 4), Color("393128"))
		draw_rect(Rect2(269, y + 6, 218 * clampf(float(row[1]) / maxi(1, row[2]), 0, 1), 4), row[3])
	_text(269, 193, 210, "战斗属性", GOLD, 17)
	_text(352, 193, 135, "称号 · " + (title if title else "未佩戴"), GOLD, 14, true)
	var combat := ["atk", "def", "matk", "mdef", "attackRate", "defenseRate", "critRatePct", "excRatePct"]
	for i in combat.size():
		var x := 269 + 116 * (i % 2)
		var y := 222 + 29 * (i / 2)
		_text(x, y, 36, ["攻击", "防御", "魔攻", "魔防", "命中", "闪避", "暴击", "卓越"][i])
		var value := _combat_value(combat[i])
		_text(x + 36, y, 65, value, SUB if value == "—" else IVORY, 18, true)
	_text(269, 336, 220, "命中/闪避为对怪数值  ·  — 暂无数据", SUB, 13)
