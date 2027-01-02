extends Control

const MU = preload("res://scripts/ui/mu_theme.gd")
const STYLE = preload("res://scripts/ui/hud_panel_style.gd")
const SIZE := Vector2(748, 348)
const RIM := Color("987342")
const GOLD := Color("ffda88")
const DARK := Color("101011")
const TRAPS := ["暗箭回廊", "烈焰石门", "雷鸣密锁"]
const TIERS := ["青铜", "秘银", "黄金"]
var panel := Control.new()
var state := {}
var progress: Label
var trap: Label
var score: Label
var result: Label
var rewards: Array[Label] = []
var weekly: Array[Label] = []
var start: Button
var bypass: Button
var disarm: Button

func _ready() -> void:
	name = "HeistUI"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	panel.size = SIZE
	panel.draw.connect(_draw_vault)
	add_child(panel)
	resized.connect(_fit)
	_fit()
	_label("宝藏金库", Rect2(16,5,132,44), 24, GOLD)
	progress = _label("", Rect2(144,5,436,44), 15, MU.TEXT_MAIN)
	var season := Button.new()
	season.name = "VaultSeason"
	season.text = "赛季榜"
	STYLE.chip(season, false)
	season.position = Vector2(584, 6)
	season.size = Vector2(96, 44)
	season.pressed.connect(_open_season)
	panel.add_child(season)
	var close := Button.new()
	MU.apply_close_button(close)
	close.position = Vector2(692,6)
	close.size = Vector2(44,44)
	close.pressed.connect(queue_free)
	panel.add_child(close)
	score = _label("", Rect2(42,119,126,46), 21, GOLD)
	trap = _label("", Rect2(194,75,268,40), 22, GOLD)
	result = _label("", Rect2(178,121,300,81), 16, MU.TEXT_MAIN)
	_label("宝箱 / 分数", Rect2(495,67,94,32), 14, GOLD)
	_label("周奖", Rect2(589,67,66,32), 14, GOLD)
	_label("总金币", Rect2(655,67,68,32), 14, GOLD)
	for i in 3:
		var y := 102 + i*35
		_label(TIERS[i] + "  " + ["0–3","4–5","6"][i], Rect2(495,y,94,33), 15, MU.TEXT_MAIN)
		weekly.append(_label("", Rect2(589,y,66,33), 14, MU.TEXT_SUB))
		rewards.append(_label("", Rect2(655,y,68,33), 15, MU.TEXT_MAIN))
	start = _button("start", Rect2(183,232,382,52))
	bypass = _button("bypass", Rect2(24,232,343,52))
	disarm = _button("disarm", Rect2(381,232,343,52))
	_label("无需钥匙  ·  三关后自动结算  ·  总金币 = 宝箱金币 + 周奖（只补超出本周已奖的差额）\n北京时间每日零点重置次数并结束未完成的潜入，周一零点重置周奖", Rect2(16,291,716,50), 14, MU.TEXT_SUB)
	GameApp.heist_changed.connect(_refresh)
	_refresh({"msg":"等待服务器…"})
	GameApp.heist_action("info")

func _open_season() -> void:
	var board := preload("res://scripts/ui/countseason_ui.gd").new()
	board.kind = board.Kind.VAULT
	panel.hide()
	board.tree_exiting.connect(panel.show)
	add_child(board)

func _fit() -> void:
	var k := minf(1.42, minf((size.x-20)/SIZE.x, (size.y-20)/SIZE.y))
	panel.scale = Vector2.ONE*k
	panel.position = (size-SIZE*k)*0.5

func _label(text: String, rect: Rect2, px: int, color: Color) -> Label:
	var l := Label.new()
	l.position = rect.position
	l.size = rect.size
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", color)
	panel.add_child(l)
	return l

func _button(action: String, rect: Rect2) -> Button:
	var b := Button.new()
	STYLE.chip(b, action != "bypass")
	b.position = rect.position
	b.size = rect.size
	b.add_theme_font_size_override("font_size", 18)
	b.pressed.connect(_choose.bind(action))
	panel.add_child(b)
	return b

func _choose(action: String) -> void:
	for b in [start,bypass,disarm]: b.disabled = true
	GameApp.heist_action(action, state)

func _draw_vault() -> void:
	panel.draw_style_box(MU._flat_box(Color("181510"), RIM, 2, 12), Rect2(Vector2.ZERO,SIZE))
	panel.draw_line(Vector2(18,55),Vector2(730,55),RIM)
	for rect in [Rect2(22,66,458,151),Rect2(491,66,235,151)]:
		panel.draw_style_box(MU._flat_box(DARK,Color("644a29"),1,8),rect)
	var center := Vector2(105,142)
	panel.draw_circle(center,64,Color("2b2319"))
	for r in [42,54,64]: panel.draw_arc(center,r,0,TAU,80,RIM,1.5,true)
	for i in 36:
		var v := Vector2.UP.rotated(i*TAU/36)
		panel.draw_line(center+v*55,center+v*62,GOLD if i%3==0 else RIM,2,true)
	for i in 3:
		var a := i*TAU/3-PI/2
		panel.draw_arc(center,48,a+0.05,a+TAU/3-0.05,32,GOLD if i<int(state.get("step",0)) or state.has("tier") else Color("584021"),5,true)

func _tier(points: int) -> int:
	return 2 if points >= 6 else (1 if points >= 4 else 0)

func _refresh(data: Dictionary) -> void:
	state = data
	panel.queue_redraw()
	var valid := int(data.get("daily",0)) > 0
	var step := int(data.get("step",0))
	var active := valid and step > 0
	progress.text = "今日已用 %d / %d    本周已奖 %d    金币 %d" % [data.played,data.daily,data.best,data.gold] if valid else ""
	score.text = "%d 分" % data.get("score",0)
	trap.text = "第 %d 关   ·   %s" % [step,TRAPS[step-1]] if active else "金库入口"
	result.text = data.get("msg","")
	if data.has("tier"):
		trap.text = "%s宝箱   ·   +%d 金币" % [TIERS[int(data.tier)-1],data.gain]
		result.text += "\n宝箱 %d  +  周奖 %d\n已入账  ·  右侧为下次预览" % [int(data.gain)-int(data.bonus), data.bonus]
	elif active:
		var points := int(data.score)
		var ceiling := points + (4-step)*2
		var target := 4 if points < 4 else 6
		var goal := "最高可得青铜宝箱" if ceiling < 4 else "已保底秘银宝箱"
		if ceiling >= target:
			goal = "距%s还差 %d 分" % ["秘银" if target == 4 else "黄金", target-points]
		result.text = (result.text + "\n" + goal + "\n剩余 %d 关  ·  拆解失败得 0 分" % (4-step)).strip_edges()
	elif result.text.is_empty():
		result.text = "三关全绕行得 3 分，稳拿青铜\n三次拆解全成功得黄金\n中途退出可在当天继续"
	var points_now := int(data.get("score",0))
	var totals := []
	for i in 3:
		var base := int(data.loot[i]) if valid else 0
		var bonus := maxi(0, base-int(data.best)) if valid else 0
		totals.append(base + bonus)
		weekly[i].text = "+%d" % bonus if valid else "—"
		rewards[i].text = "+%d" % totals[i] if valid else "—"
		var reachable := not active or (i >= _tier(points_now) and i <= _tier(points_now + (4-step)*2))
		rewards[i].add_theme_color_override("font_color", GOLD if reachable else MU.TEXT_SUB)
	start.visible = not active
	start.disabled = not valid or active or data.played >= data.daily
	start.text = "暂不可用" if not valid else ("今日次数已用完" if start.disabled else "潜入金库  ·  消耗 1 次")
	for b in [bypass,disarm]:
		b.visible = active
		b.disabled = not active
	bypass.text = "绕行  ·  稳取 1 分"
	disarm.text = "拆解  ·  %d%% 获得 2 分" % data.chance[step-1] if active else ""
	if active and step == 3:
		bypass.text = "绕行 +1 分  ·  稳得 %d 金币" % totals[_tier(points_now+1)]
		disarm.text = "拆解 %d%%  ·  成功 %d" % [data.chance[2], totals[_tier(points_now+2)]]
		if data.chance[2] < 100:
			disarm.text += " / 失败 %d" % totals[_tier(points_now)]
