extends Control

const BoardSkin = preload("res://scripts/ui/hud_panel_style.gd")
const MU = preload("res://scripts/ui/mu_theme.gd")
const DESIGN := Vector2(800, 364)
const TIERS := ["", "精良", "史诗", "传说"]
const INKS := [Color.WHITE, Color("75d5c0"), Color("c5a0ff"), Color("ffc16d")]
const BANDS := {"elite":"进阶", "boss":"困难", "collect":"入门"}
const KINDS := {"elite":"精英", "boss":"首领", "collect":"收集"}
var preview := false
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
		var ink: Color = INKS[int(_offer(row).tier)]
		var ready_now := _claimable(row)
		var fill := Color("20312b") if ready_now else Color("26211c")
		var edge := Color("6bbda1") if ready_now else Color("55452f")
		panel.draw_style_box(MU._flat_box(fill, edge, 1, 4), Rect2(18, y, 764, 70))
		panel.draw_rect(Rect2(19, y + 4, 3, 62), ink)
		panel.draw_line(Vector2(99, y + 12), Vector2(99, y + 58), Color("594933"))
		if row.accepted:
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
	elif action == "refresh":
		b.pressed.connect(_toggle_preview)
	elif action == "confirm":
		b.pressed.connect(_confirm_refresh)
	elif action == "season":
		b.pressed.connect(_open_season)
	elif action == "hunter":
		b.pressed.connect(_open_hunter)
	elif action == "contracts":
		b.pressed.connect(func():
			var ui := preload("res://scripts/ui/pvp_board.gd").new()
			panel.hide()
			ui.tree_exiting.connect(panel.show)
			add_child(ui))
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

func _claimable(row: Dictionary) -> bool:
	return row.accepted and not row.claimed and row.count >= row.goal

func _offer(row: Dictionary) -> Dictionary:
	return row.get("next", row) if preview else row

func _toggle_preview() -> void:
	preview = not preview
	_render()

func _confirm_refresh() -> void:
	if preview:
		refresh()
		GameApp.request_bounty("refresh")

func refresh() -> void:
	# A new snapshot invalidates any pending confirmation.
	preview = false
	_render()

func _render() -> void:
	for child in panel.get_children():
		panel.remove_child(child)
		child.queue_free()
	panel.queue_redraw()
	_label("刷新预览" if preview else "悬赏任务板", 25, 12, 23, MU.TEXT_GOLD)
	_button("通缉令", 157, 9, 90, "wanted", 0, true)
	_button("×", 738, 9, 44, "close", 0, true)
	var s: Dictionary = GameApp.bounty
	if s.is_empty():
		_label("连接服务器后查看悬赏", 308, 164, 18, SOFT)
		return
	_label("◆  %s    声望 %d" % [s.rank, s.points], 264, 18, 15, MU.TEXT_GOLD)
	_label("今日接取   %d / %d" % [s.accepted, s.limit], 436, 18, 16, SOFT)
	var capped: bool = s.accepted >= s.limit
	var can_refresh: bool = s.remaining > 0 and not capped
	var refresh_text: String = "预览刷新 ×%d" % s.remaining
	if capped:
		refresh_text = "接取已满"
	elif not can_refresh:
		refresh_text = "刷新已用完"
	_button("取消预览" if preview else refresh_text, 590, 9, 130, "refresh", 0, can_refresh)
	var ready_count := 0
	var gold := 0
	var points := 0
	for i in range(s.rows.size()):
		var r: Dictionary = s.rows[i]
		var y := 68 + 78 * i
		if preview and not r.accepted and not r.has("next"):
			_label("将更换 · 服务器未提供新悬赏详情", 119, y + 21, 16, SOFT)
			continue
		var offer := _offer(r)
		var tier := int(offer.tier)
		var ink: Color = INKS[tier]
		_label(BANDS[offer.kind], 41, y + 10, 17, ink)
		_label(KINDS[offer.kind], 44, y + 36, 14, SOFT)
		_label(offer.title, 119, y + 7, 19, MU.TEXT_MAIN)
		_label(TIERS[tier], 222, y + 11, 14, ink)
		_label(offer.objective, 119, y + 36, 15, SOFT)
		if r.accepted:
			_label("%d  /  %d" % [r.count, offer.goal], 389, y + 12, 16, ink)
		else:
			_label("目标 ×%d" % offer.goal, 383, y + 22, 16, ink)
		_label("金币  +%d" % offer.gold, 483, y + 10, 16, MU.TEXT_GOLD)
		var rep: String = "声望  +%d" % offer.points
		if not r.claimed:
			rep += "  →  %d" % (s.points + offer.points)
		_label(rep, 483, y + 36, 14, SOFT)
		if preview:
			if r.accepted:
				_label("已接保留", 672, y + 22, 16, SOFT)
			else:
				_label("换入 · 金币 %+d" % (offer.gold - r.gold), 637, y + 10, 14, ink)
				_label("声望 %+d" % (offer.points - r.points), 682, y + 36, 14, SOFT)
			continue
		var ready_now := _claimable(r)
		if ready_now:
			ready_count += 1
			gold += int(r.gold)
			points += int(r.points)
		var title: String = "已领取" if r.claimed else ("领取奖励" if ready_now else "还差 %d" % (r.goal - r.count))
		if not r.accepted:
			title = "接取" if s.accepted < s.limit else "已达上限"
		_button(title, 647, y + 13, 118, "claim" if r.accepted else "accept", r.id, ready_now if r.accepted else s.accepted < s.limit)
	_label("北京时间 0 点重置任务与次数 · 未领奖励失效，声望保留", 145, 327, 14, SOFT)
	if preview:
		_label("确认消耗 1 次刷新（剩 %d 次） · 仅换未接单，右侧为奖励差额" % (s.remaining - 1), 145, 303, 15, MU.TEXT_GOLD)
		_button("确认刷新", 647, 305, 118, "confirm", 0, can_refresh)
		return
	_button("猎人公会", 20, 305, 110, "hunter", 0, true)
	var hint := "接取后计数 · 刷新只换未接单 · 箭头为单笔领奖后声望"
	if ready_count > 0:
		hint = "可领 %d 单合计 · 金币 +%d  声望 +%d" % [ready_count, gold, points]
	elif capped:
		hint = "今日接取已满 · 领奖后不返还名额"
	elif not can_refresh:
		hint = "今日刷新已用完 · 接取后开始计数"
	_label(s.msg if s.msg != "" else hint, 145, 303, 15, MU.TEXT_GOLD)
	_button("野外悬赏", 552, 305, 112, "contracts", 0, true)
	_button("赛季榜", 672, 305, 104, "season", 0, true)
