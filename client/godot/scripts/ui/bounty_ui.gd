extends Control

const BoardSkin = preload("res://scripts/ui/hud_panel_style.gd")
const MU = preload("res://scripts/ui/mu_theme.gd")
const DESIGN := Vector2(800, 364)
const TIERS := ["", "精良", "史诗", "传说"]
const INKS := [Color.WHITE, Color("75d5c0"), Color("c5a0ff"), Color("ffc16d")]
const KINDS := {"elite":"精英", "boss":"首领", "collect":"收集"}
const SOFT := Color("cfbea3")
var panel := Control.new()

func _ready() -> void:
	name = "BountyUI"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	panel.size = DESIGN
	panel.draw.connect(_draw_board)
	add_child(panel)
	resized.connect(_fit)
	_fit()
	GameApp.bounty_changed.connect(refresh)
	refresh()
	GameApp.request_bounty()

func _fit() -> void:
	var factor := minf(1.45, minf((size.x - 16) / DESIGN.x, (size.y - 16) / DESIGN.y))
	panel.scale = Vector2.ONE * factor
	panel.position = (size - DESIGN * factor) / 2

func _draw_board() -> void:
	BoardSkin.draw_window(panel, Rect2(Vector2.ZERO, DESIGN))
	var i := 0
	for row in GameApp.bounty.get("rows", []):
		var y := 68 + 78 * i
		var ink: Color = INKS[int(row.tier)]
		panel.draw_style_box(MU._flat_box(Color("26211c"), Color("55452f"), 1, 4), Rect2(18, y, 764, 70))
		panel.draw_rect(Rect2(19, y + 4, 3, 62), ink)
		panel.draw_line(Vector2(99, y + 12), Vector2(99, y + 58), Color("594933"))
		panel.draw_rect(Rect2(367, y + 47, 94, 4), Color("514536"))
		panel.draw_rect(Rect2(367, y + 47, 94 * float(row.count) / row.goal, 4), ink)
		i += 1

func _label(value: String, x: int, y: int, px: int, ink: Color) -> void:
	var l := Label.new()
	l.text = value
	l.position = Vector2(x, y)
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", ink)
	panel.add_child(l)

func _button(title: String, x: int, y: int, width: int, action: String, id: int, enabled: bool) -> void:
	var b := Button.new()
	b.name = "%s_%d" % [action, id]
	b.text = title
	BoardSkin.chip(b, enabled)
	b.add_theme_font_size_override("font_size", 16)
	b.position = Vector2(x, y)
	b.size = Vector2(width, 44)
	b.disabled = not enabled
	if action == "close":
		b.pressed.connect(queue_free)
	elif action == "season":
		b.pressed.connect(_open_season)
	elif action == "hunter":
		b.pressed.connect(_open_hunter)
	elif action == "wanted":
		b.pressed.connect(_open_wanted)
	else:
		b.pressed.connect(GameApp.request_bounty.bind(action, id))
	panel.add_child(b)

func _open_season() -> void:
	var ui := preload("res://scripts/ui/countseason_ui.gd").new()
	ui.kind = ui.Kind.BOUNTY
	panel.hide()
	ui.tree_exiting.connect(panel.show)
	add_child(ui)

func _open_hunter() -> void:
	var ui := preload("res://scripts/ui/hunter_ui.gd").new()
	panel.hide()
	ui.tree_exiting.connect(panel.show)
	add_child(ui)

func _open_wanted() -> void:
	var ui := preload("res://scripts/ui/wanted_ui.gd").new()
	panel.hide()
	ui.tree_exiting.connect(panel.show)
	add_child(ui)

func refresh() -> void:
	for child in panel.get_children():
		panel.remove_child(child)
		child.queue_free()
	panel.queue_redraw()
	_label("悬赏任务板", 25, 12, 23, MU.TEXT_GOLD)
	_button("通缉令", 157, 9, 90, "wanted", 0, true)
	_button("×", 738, 9, 44, "close", 0, true)
	var s: Dictionary = GameApp.bounty
	if s.is_empty():
		_label("连接服务器后查看悬赏", 308, 164, 18, SOFT)
		return
	_label("◆  %s    声望 %d" % [s.rank, s.points], 264, 18, 15, MU.TEXT_GOLD)
	_label("今日接取   %d / %d" % [s.accepted, s.limit], 436, 18, 16, SOFT)
	_button("刷新  ·  %d 次" % s.remaining, 590, 9, 130, "refresh", 0, s.remaining > 0 and s.accepted < s.limit)
	for i in range(s.rows.size()):
		var r: Dictionary = s.rows[i]
		var y := 68 + 78 * i
		var ink: Color = INKS[int(r.tier)]
		_label(TIERS[int(r.tier)], 41, y + 10, 17, ink)
		_label(KINDS[r.kind], 44, y + 36, 14, SOFT)
		_label(r.title, 119, y + 7, 19, MU.TEXT_MAIN)
		_label(r.objective, 119, y + 36, 15, SOFT)
		_label("%d  /  %d" % [r.count, r.goal], 389, y + 12, 16, ink)
		_label("金币  +%d" % r.gold, 506, y + 10, 16, MU.TEXT_GOLD)
		_label("声望  +%d" % r.points, 506, y + 36, 14, SOFT)
		var ready_now: bool = r.count >= r.goal and not r.claimed
		var title := "已领取" if r.claimed else ("领取奖励" if ready_now else "进行中")
		if not r.accepted:
			title = "接取" if s.accepted < s.limit else "已达上限"
		_button(title, 647, y + 13, 118, "claim" if r.accepted else "accept", r.id, ready_now if r.accepted else s.accepted < s.limit)
	_button("猎人公会", 20, 305, 110, "hunter", 0, true)
	_label(s.msg if s.msg != "" else "仅统计接取后的进度，刷新保留已接悬赏", 145, 313, 15, MU.TEXT_GOLD)
	_label("北京时间 0 点重置", 521, 314, 14, SOFT)
	_button("赛季榜", 660, 305, 110, "season", 0, true)
