extends Control

const BoardSkin = preload("res://scripts/ui/hud_panel_style.gd")
const MU = preload("res://scripts/ui/mu_theme.gd")
const DESIGN := Vector2(800, 400)
const JADE := Color("80e1c4")
const SKY := Color("91ceef")
const STATES := {"available":"可接取", "accepted":"追猎中", "completed":"已完成", "claimed":"已领取"}
var board := "contracts"
var panel := Control.new()
var state := {}
var page := 0
var target := ""
var amount := "2000"
var wait := 0.0
var replay := -1
var countdown: Label

func _ready() -> void:
	name = "PvPBoard"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	panel.size = DESIGN
	panel.draw.connect(func(): BoardSkin.draw_window(panel, Rect2(Vector2.ZERO, DESIGN)))
	add_child(panel)
	resized.connect(_fit)
	_fit()
	GameApp.pvp_changed.connect(_update)
	_render()
	GameApp.request_pvp(board)

func _fit() -> void:
	panel.scale = Vector2.ONE * minf(1.4, minf((size.x - 12) / DESIGN.x, (size.y - 12) / DESIGN.y))
	panel.position = (size - DESIGN * panel.scale) / 2

func _process(delta: float) -> void:
	if wait > 0:
		wait -= delta
		if is_instance_valid(countdown):
			countdown.text = "%s   ·   %s   ·   %d 秒后更新" % [state.phase, state.status, maxi(0, ceili(wait - 0.5))]
		if wait <= 0:
			GameApp.request_pvp(board)

func _update(data: Dictionary) -> void:
	if data.get("board") != board:
		return
	state = data
	replay = -1
	if board == "cup" and data.has("seconds"):
		wait = float(data.seconds) + 0.5
	_render()

func _label(x: int, y: int, width: int, value: String, px := 16, color := MU.TEXT_MAIN) -> Label:
	var l := Label.new()
	l.position = Vector2(x, y)
	l.size = Vector2(width, 30)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.text = value
	l.tooltip_text = value
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", color)
	panel.add_child(l)
	return l

func _button(x: int, y: int, width: int, text: String, fn: Callable, active := false) -> Button:
	var b := Button.new()
	b.position = Vector2(x, y)
	b.size = Vector2(width, 44)
	b.text = text
	b.name = text
	BoardSkin.chip(b, active)
	b.pressed.connect(fn)
	panel.add_child(b)
	return b

func _field(x: int, width: int, hint: String, value: String, length: int) -> LineEdit:
	var field := LineEdit.new()
	field.position = Vector2(x, 67)
	field.size = Vector2(width, 44)
	field.placeholder_text = hint
	field.max_length = length
	field.text = value
	panel.add_child(field)
	return field

func _clear() -> void:
	for c in panel.get_children():
		panel.remove_child(c)
		c.queue_free()

func _render() -> void:
	_clear()
	_label(26, 14, 176, "野外悬赏" if board == "contracts" else "切磋锦标赛", 24, MU.GOLD_HI)
	_label(208, 14, 350, state.get("msg", "正在查询…"), 16, JADE)
	_button(562, 8, 100, "刷新", GameApp.request_pvp.bind(board))
	_button(672, 8, 104, "返回", queue_free)
	if board == "contracts" and state.get("rows") is Array:
		_contracts()
	elif board == "cup" and state.has("phase"):
		_cup()

func _confirm(prompt: String, send: Callable) -> void:
	_clear()
	_label(32, 14, 710, "确认悬赏", 23, MU.GOLD_HI)
	_label(52, 110, 696, prompt, 20, MU.GOLD_HI)
	_label(52, 165, 696, "有效期 24 小时 · 未完成退回发布者，已完成自动寄给猎人。", 17)
	_button(172, 254, 210, "取消", _render)
	_button(418, 254, 210, "确认", func():
		_render()
		send.call(), true)

func _page(by: int) -> void:
	page += by
	_render()

func _contracts() -> void:
	_field(24, 202, "目标角色名", target, 16).text_changed.connect(func(s): target = s)
	_field(238, 126, "赏金", amount, 6).text_changed.connect(func(s): amount = s)
	_button(376, 67, 112, "发布悬赏", func():
		if target.strip_edges().is_empty() or not amount.is_valid_int() or int(amount) < 1000 or int(amount) > 100000:
			state.msg = "填写目标与 1000–100000 金币"
			_render()
			return
		_confirm("追猎「%s」 · 立即扣除并托管 %d 金币？" % [target, int(amount)], GameApp.request_pvp.bind(board, "post", 0, target, int(amount))), true)
	_label(510, 74, 264, "余额  %d 金币" % state.gold, 17, MU.GOLD_HI)
	_label(26, 116, 750, "赏金 1000–100000   ·   限发、接各一单   ·   野外击败目标 1 次   ·   24 小时到期自动结算", 15, MU.TEXT_SUB)
	var pages := maxi(1, ceili(state.rows.size() / 3.0))
	page = clampi(page, 0, pages - 1)
	if state.rows.is_empty():
		_label(262, 218, 440, "暂无委托，发布第一份悬赏吧", 19, MU.GOLD)
	for i in range(3 * page, mini(3 * page + 3, state.rows.size())):
		var row: Dictionary = state.rows[i]
		var y := 150 + (i % 3) * 62
		var done: bool = row.state in ["completed", "claimed"]
		_band(y, done)
		_label(36, y + 1, 208, row.target, 18, SKY)
		_label(36, y + 25, 208, "委托人  " + row.poster, 14, MU.TEXT_SUB)
		_label(250, y + 12, 148, "%d 金币" % row.gold, 17, MU.GOLD_HI)
		_label(400, y + 12, 132, "%s   %d/1" % [STATES[row.state], int(done)], 16, JADE if done else MU.TEXT_MAIN)
		_label(534, y + 12, 116, "%02d:%02d:%02d" % [int(row.seconds)/3600, int(row.seconds)/60%60, int(row.seconds)%60], 16, MU.TEXT_SUB)
		if row.action == "accept":
			_button(652, y + 6, 110, "接取", GameApp.request_pvp.bind(board, "accept", int(row.id)), true)
		elif row.action == "claim":
			_button(652, y + 6, 110, "领奖", _confirm.bind("领取 %d 金币至邮箱？" % row.gold, GameApp.request_pvp.bind(board, "claim", int(row.id))), true)
		else:
			_label(652, y + 12, 112, row.hunter if row.hunter else "不可接取", 15, MU.TEXT_SUB)
	_label(28, 350, 480, "剩余时间以刷新时为准    ·    第 %d / %d 页" % [page + 1, pages], 15, MU.TEXT_SUB)
	_button(548, 340, 108, "上一页", _page.bind(-1)).disabled = page == 0
	_button(666, 340, 108, "下一页", _page.bind(1)).disabled = page + 1 == pages

func _band(y: int, active: bool) -> void:
	var band := Panel.new()
	band.position = Vector2(24, y)
	band.size = Vector2(752, 56)
	band.add_theme_stylebox_override("panel", MU._flat_box(Color("18302b") if active else Color("252121"), Color("447d70") if active else Color("604e35"), 1, 5))
	panel.add_child(band)

func _cup() -> void:
	countdown = _label(26, 65, 540, "%s   ·   %s   ·   %d 秒后更新" % [state.phase, state.status, state.seconds], 20, SKY)
	if state.phase == "报名中":
		var joined: bool = state.status == "已报名"
		_button(610, 64, 164, "取消报名" if joined else "报名参赛", GameApp.request_pvp.bind(board, "leave" if joined else "join", int(state.id)), true).disabled = not joined and state.names.size() >= 4
	_label(26, 100, 750, "每 5 分钟开赛  ·  每账号每日一次  ·  锁定报名属性，离线自动战斗  ·  不足两人退次数", 15, MU.TEXT_SUB)
	if replay >= 0:
		var m: Dictionary = state.matches[replay]
		_label(26, 144, 740, "%s    对阵    %s   ·   每回合剩余生命" % [m.a, m.b], 18, MU.GOLD_HI)
		for i in m.rounds.size():
			_label(28 + i % 4 * 188, 190 + i / 4 * 34, 184, "%02d    %d : %d" % [i, m.rounds[i][0], m.rounds[i][1]], 16, SKY)
		_button(610, 332, 160, "返回对阵", _watch.bind(-1))
		return
	if state.matches.is_empty():
		for i in 4:
			var x := 34 + i % 2 * 382
			var y := 156 + i / 2 * 80
			_label(x, y, 340, "第 %d 组    /    席位 %d" % [1 + i / 2, 1 + i], 15, MU.TEXT_SUB)
			_label(x, y + 29, 340, state.names[i] if i < state.names.size() else "等待勇者…", 20, JADE if i < state.names.size() else MU.GOLD_DIM)
	else:
		for i in state.matches.size():
			var m: Dictionary = state.matches[i]
			var y: int = 134 + i * 62
			_band(y, i == 2 or state.names.size() == 2)
			_label(36, y + 12, 94, "第 %d 轮" % m.round, 16, MU.GOLD_HI)
			_label(136, y + 12, 304, "%s  ×  %s" % [m.a, m.b], 17)
			_label(448, y + 12, 200, "胜  ·  " + m.winner, 17, JADE)
			_button(656, y + 6, 106, "战报", _watch.bind(i))
	var result := "按报名顺序配对，奇数末位轮空"
	if state.alive.size() == 1:
		result = "冠军   /   " + state.alive[0]
	elif state.alive.size() == 2:
		result = "决赛   /   " + "  ×  ".join(state.alive)
	_label(28, 324, 746, result, 18, JADE)
	_label(28, 354, 740, "单败淘汰    ·    每胜一场计入切磋赛季榜    ·    冠军邮件奖励 3000 金币", 16, MU.GOLD_HI)

func _watch(index: int) -> void:
	replay = index
	_render()
