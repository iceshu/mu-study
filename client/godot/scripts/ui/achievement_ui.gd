extends Control

const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const GOLD := Color("f6cb77")
const PAPER := Color("f8edd8")
const DIM := Color("b7aa94")
const METRICS := {"codex":"图鉴收录", "pass":"领取通行证 30 阶奖励", "sevenday":"七日大奖", "rebirth":"转生次数", "level":"角色等级", "kills":"击杀怪物", "boss":"击杀首领", "enhance":"强化等级", "excellent":"穿戴卓越词条", "tower":"万魔塔层数", "wins":"竞技场获胜", "rank":"获胜后排名", "market":"交易行购买", "guild":"战盟贡献", "dungeon":"组队通关", "signin":"累计签到", "gold":"赚取金币", "wings":"穿戴翅膀阶数"}
var panel: Control
var scroll: ScrollContainer
var list: VBoxContainer
var tabs: Array[Button] = []
var selected := ""
var total := 0
var completed := 0

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	z_index = 22
	var shade := ColorRect.new()
	shade.color = MuTheme.PANEL_SHADE
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(shade)
	shade.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed: queue_free())
	panel = Control.new()
	add_child(panel)
	panel.size = Vector2(742, 368)
	panel.draw.connect(_paint)
	var close := _button(panel, "✕", Vector2(683,6), 44)
	MuTheme.apply_close_button(close)
	close.pressed.connect(queue_free)
	var closet := _button(panel, "时装衣柜", Vector2(467,6), 101)
	closet.name = "WardrobeButton"
	closet.pressed.connect(_open_wardrobe)
	var codex := _button(panel, "收集图鉴", Vector2(574,6), 101)
	codex.name = "CodexButton"
	codex.pressed.connect(_open_codex)
	scroll = ScrollContainer.new()
	panel.add_child(scroll)
	scroll.position = Vector2(147, 67)
	scroll.size = Vector2(579, 286)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list = VBoxContainer.new()
	scroll.add_child(list)
	list.size_flags_horizontal = SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	resized.connect(_fit)
	_fit()
	GameApp.achievements_changed.connect(_update)
	_update(GameApp.achievements)
	GameApp.achievement_action()

func _open_wardrobe() -> void:
	var closet := preload("res://scripts/ui/wardrobe.gd").new()
	closet.name = "Wardrobe"
	add_child(closet)
	panel.hide()
	closet.tree_exited.connect(panel.show)

func _open_codex() -> void:
	var book := preload("res://scripts/ui/codex_ui.gd").new()
	book.name = "CodexUI"
	add_child(book)
	panel.hide()
	book.tree_exited.connect(panel.show)

func _fit() -> void:
	var fit := minf(1.0, minf((size.x - 16) / panel.size.x, (size.y - 12) / panel.size.y))
	panel.scale = Vector2.ONE * fit
	panel.position = ((size - panel.size * fit) * 0.5).floor()

func _button(parent: Control, caption: String, pos: Vector2, width: int) -> Button:
	var b := Button.new()
	parent.add_child(b)
	PanelSkin.chip(b)
	b.text = caption
	b.position = pos
	b.size = Vector2(width,44)
	b.add_theme_font_override("font", MuTheme.body_font())
	b.add_theme_font_size_override("font_size", 16)
	return b

func _update(state: Dictionary) -> void:
	var rows: Array = state.get("rows", [])
	var groups: Array[String] = []
	total = rows.size()
	completed = 0
	for row in rows:
		if row.done: completed += 1
		if not groups.has(row.group): groups.append(row.group)
	groups.append("称号")
	if not groups.has(selected): selected = groups[0] if total else ""
	for tab in tabs: tab.queue_free()
	tabs.clear()
	for group in groups:
		var tab := _button(panel, group, Vector2(17,67 + tabs.size()*48), 115)
		tab.pressed.connect(_select.bind(group))
		tabs.append(tab)
	_select(selected, false)
	panel.queue_redraw()

func _select(group: String, reset := true) -> void:
	selected = group
	for tab in tabs: PanelSkin.chip(tab, tab.text == selected)
	for c in list.get_children():
		list.remove_child(c)
		c.queue_free()
	if reset: scroll.scroll_vertical = 0
	for row in GameApp.achievements.get("rows", []):
		if row.group != selected and not (selected == "称号" and row.title != ""): continue
		var card := Control.new()
		card.custom_minimum_size.y = 66
		card.mouse_filter = MOUSE_FILTER_PASS
		list.add_child(card)
		card.draw.connect(_paint_row.bind(card, row))
		if row.done and row.title != "":
			var worn := int(GameApp.achievements.equipped) == int(row.id)
			var equip := _button(card, "卸下" if worn else "佩戴", Vector2(474,11), 76)
			PanelSkin.chip(equip, not worn)
			equip.pressed.connect(GameApp.achievement_action.bind(0 if worn else int(row.id)))

func _text(c: Control, x: int, y: int, s: String, ink: Color, px := 15) -> void:
	c.draw_string(MuTheme.body_font(), Vector2(x,y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, ink)

func _paint() -> void:
	PanelSkin.draw_window(panel, Rect2(Vector2.ZERO,panel.size))
	MuTheme.draw_gold_corners(panel, Rect2(Vector2(5,5), panel.size - Vector2(10,10)))
	_text(panel, 22, 37, "成就殿堂", GOLD, 22)
	_text(panel, 150, 35, "已解锁   %d / %d" % [completed,total], PAPER, 16)
	panel.draw_rect(Rect2(274,26,66,6), Color("443729"))
	panel.draw_rect(Rect2(274,26,66.0 * completed / maxi(1,total),6), GOLD)
	var title := str(GameApp.achievements.get("title", ""))
	var pending := int(GameApp.achievements.get("pending", 0))
	_text(panel, 350, 35, "待发宝石 ×%d" % pending if pending else (title.left(8) if title else "未佩戴称号"), GOLD, 13)
	if not total: _text(panel, 326, 207, "等待服务器同步", DIM, 18)

func _paint_row(c: Control, r: Dictionary) -> void:
	var done: bool = r.done
	var ink := GOLD if done else DIM
	var edge := Color("96703b") if done else Color("453b30")
	var box := Rect2(Vector2.ZERO, c.size)
	c.draw_rect(box, Color("332818") if done else Color("231f1c"))
	c.draw_rect(box, edge, false, 1)
	var center := Vector2(31,33)
	for radius in [22,17]:
		var pts := PackedVector2Array()
		for i in 9: pts.append(center + Vector2.UP.rotated(i*PI/4)*radius)
		c.draw_polyline(pts, edge, 1.5, true)
	_text(c, 21, 40, "★" if done else "◇", ink, 20)
	_text(c, 63, 24, r.name, GOLD if done else PAPER, 17)
	var goal := int(r.goal)
	var count := int(r.count)
	var progress := "%d / %d" % [mini(count, goal),goal]
	if r.metric == "rank": progress = (str(count) if count else "—") + " · 前%d" % goal
	_text(c, 63, 45, str(METRICS.get(r.metric, r.metric)) + "   " + progress, DIM, 13)
	var ratio := minf(1.0, float(count) / goal)
	if r.metric == "rank": ratio = minf(1.0, float(goal)/count) if count else 0.0
	c.draw_rect(Rect2(63,53,195,4), Color("504537"))
	c.draw_rect(Rect2(63,53,195*ratio,4), GOLD if done else Color("c38b42"))
	var reward := "转生专属称号" if r.metric == "rebirth" else "金币 +%d" % int(r.gold)
	if r.metric == "codex": reward = "图鉴里程碑"
	if r.metric == "pass": reward = "赛季专属称号"
	if r.metric == "sevenday": reward = "七日专属称号"
	if r.gems: reward += "   祝福宝石 ×%d" % int(r.gems)
	_text(c, 278, 26 if r.title else 38, reward, PAPER, 14)
	if r.title:
		_text(c, 278, 49, "【%s】" % r.title + (" 防御 +%d" % int(r.defense) if r.defense else ""), GOLD, 14)
	if not done or not r.title: _text(c, 491, 38, "已解锁" if done else "未解锁", ink)
