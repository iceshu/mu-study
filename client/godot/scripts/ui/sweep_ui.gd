extends Control

const MU = preload("res://scripts/ui/mu_theme.gd")
const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const DESIGN := Vector2(792, 368)
var panel := Control.new()
var claim: Button
var buttons: Array[Button] = []
var rows: Array = []
var summary := ""
var busy := false

func _ready() -> void:
	name = "SweepUI"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(panel)
	panel.size = DESIGN
	panel.draw.connect(_paint)
	resized.connect(_fit)
	_fit()
	var close := _button("✕", Vector2(734, 6), 44)
	MU.apply_close_button(close)
	close.pressed.connect(queue_free)
	var first := _button("首通奖励", Vector2(480, 6), 108)
	first.name = "First"
	first.pressed.connect(_open_first)
	var trust := _button("离线托管", Vector2(600, 6), 120)
	trust.name = "Trust"
	trust.pressed.connect(_open_trust)
	for i in 4:
		var b := _button("", Vector2(610, 66 + i * 55), 155)
		b.pressed.connect(_sweep.bind(i))
		buttons.append(b)
	claim = _button("一键领取", Vector2(610, 298), 155)
	claim.pressed.connect(_request.bind("claim"))
	GameApp.sweep_changed.connect(_reply)
	for source in [GameApp.daily_changed, GameApp.sevenday_changed, GameApp.pass_changed, GameApp.offline_rewards_changed]:
		source.connect(_refresh)
	_request("info")

func _open_first() -> void:
	_open_child(preload("res://scripts/ui/first_ui.gd").new())

func _open_trust() -> void:
	_open_child(preload("res://scripts/ui/trust_ui.gd").new())

func _open_child(ui: Control) -> void:
	panel.hide()
	ui.tree_exiting.connect(panel.show)
	add_child(ui)

func _fit() -> void:
	var factor := minf(1.5, minf((size.x - 16) / DESIGN.x, (size.y - 16) / DESIGN.y))
	panel.scale = Vector2.ONE * factor
	panel.position = (size - DESIGN * factor) * 0.5

func _button(caption: String, pos: Vector2, width: int) -> Button:
	var b := Button.new()
	panel.add_child(b)
	PanelSkin.chip(b, true)
	b.add_theme_font_override("font", MU.body_font())
	b.add_theme_font_size_override("font_size", 17)
	b.text = caption
	b.position = pos
	b.size = Vector2(width, 44)
	return b

func _sweep(i: int) -> void:
	_request("sweep", rows[i].kind, int(rows[i].fee))

func _request(action: String, kind := "", fee := 0) -> void:
	if busy: return
	busy = true
	_refresh()
	GameApp.sweep_action(action, kind, fee)

func _reply(data: Dictionary) -> void:
	busy = false
	rows = data.rows.slice(0, 4)
	summary = str(data.get("msg", ""))
	_refresh()

func _refresh() -> void:
	claim.disabled = busy or not GameApp.daily_ready()
	for i in buttons.size():
		var b := buttons[i]
		b.visible = i < rows.size()
		if not b.visible: continue
		var r: Dictionary = rows[i]
		b.disabled = busy or not r.clear or r.left <= 0
		b.text = "未解锁" if not r.clear else ("次数已用完" if r.left <= 0 else ("免费扫荡" if r.fee == 0 else "扫荡 · %d 金币" % r.fee))
	panel.queue_redraw()

func _text(x: int, y: int, text: String, px: int, ink: Color, title := false) -> void:
	panel.draw_string(MU.title_font() if title else MU.body_font(), Vector2(x, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, ink)

func _unlock_hint(kind: String) -> String:
	match kind:
		"bloodcastle": return "赢得一次血色城堡"
		"devilsquare": return "在恶魔广场取得正积分"
		"party": return "队伍 → 副本，组队通关一次"
		"tower": return "通关万魔塔第 1 层"
	return "完成一次挑战后开启"

func _paint() -> void:
	var rect := Rect2(Vector2.ZERO, DESIGN)
	PanelSkin.draw_window(panel, rect)
	MU.draw_gold_corners(panel, rect.grow(-4), 20)
	_text(25, 40, "副本扫荡", 26, MU.GOLD_HI, true)
	_text(158, 37, "按奖励比例结算   /   北京时间 00:00 刷新", 15, MU.TEXT_SUB)
	for i in rows.size():
		var r: Dictionary = rows[i]
		var y := 88 + i * 55
		panel.draw_rect(Rect2(17, y - 25, 758, 51), Color("30251a") if i % 2 == 0 else Color("211c16"))
		var gold := MU.GOLD_HI if r.clear else MU.TEXT_MUTED
		var center := Vector2(48, y)
		var diamond := PackedVector2Array([center + Vector2.UP * 18, center + Vector2.RIGHT * 18, center + Vector2.DOWN * 18, center + Vector2.LEFT * 18, center + Vector2.UP * 18])
		panel.draw_colored_polygon(diamond.slice(0, 4), Color("49301c") if r.clear else Color("292720"))
		panel.draw_polyline(diamond, MU.GOLD_DIM if r.clear else MU.TEXT_MUTED, 1.3, true)
		_text(43, y + 6, str(i + 1), 16, gold)
		_text(81, y + 7, r.name, 20, gold, true)
		_text(192, y + 6, "%d%%" % r.percent, 16, MU.GOLD_HI)
		if r.clear:
			_text(254, y - 3, "金币 +%d" % r.gold, 16, MU.TEXT_MAIN)
			_text(388, y - 3, "经验 +%d" % r.exp, 16, MU.TEXT_MAIN)
			var net := int(r.gold) - int(r.fee)
			var hint := "扣费后金币 %+d" % net if r.fee > 0 else "按历史最高通关层结算" if r.kind == "tower" else "本次免费"
			_text(254, y + 17, "明日 00:00 恢复次数" if r.left <= 0 else hint, 14, MU.TEXT_SUB if r.left <= 0 else (MU.TEXT_WARN if net < 0 else MU.TEXT_OK))
		else:
			_text(254, y + 6, _unlock_hint(r.kind), 16, MU.TEXT_MAIN)
		_text(535, y + 6, "余 %d 次" % r.left if r.clear else "—", 15, MU.TEXT_SUB)
	panel.draw_line(Vector2(18, 283), Vector2(774, 283), Color("806334"))
	_text(26, 317, "每日福利", 21, MU.GOLD_HI, true)
	var sources := [not GameApp.daily_state.get("signed", true), _task_ready(), GameApp.season_pass.get("claimable", false), GameApp.sevenday.get("claimable", false), not GameApp.offline_rewards.is_empty()]
	for i in 5:
		var x := 155 + i * 89
		panel.draw_circle(Vector2(x, 311), 4, Color("ef5140") if sources[i] else Color("61584b"))
		_text(x + 11, 317, ["签到", "日常", "通行证", "七日", "离线"][i], 16, MU.TEXT_MAIN if sources[i] else MU.TEXT_MUTED)
	_text(26, 346, "正在同步…" if busy else (summary if summary else "领取所有可用奖励，含任务解锁的活跃宝箱"), 15, MU.TEXT_SUB if summary.is_empty() else MU.GOLD_HI)

func _task_ready() -> bool:
	for t in GameApp.daily_state.get("tasks", []):
		if not t.claimed and t.count >= t.target: return true
	for c in GameApp.daily_state.get("chests", []):
		if not c.claimed and GameApp.daily_state.points >= c.points: return true
	return false
