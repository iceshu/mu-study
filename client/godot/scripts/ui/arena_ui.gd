extends Control

const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const MU = preload("res://scripts/ui/mu_theme.gd")
var banner := false
var panel: Control
var state: Dictionary = {}
var buttons: Array[Button] = []
var portraits: Array[Texture2D] = []
var targets := [0, 0, 0]
var leave: Button
var season_tab: Button
var season_open := false
var board: Dictionary = {}
var ladder_tab: Button
var refresh: Button
var mail: Button
var watch: Button
var trio: Button
var five: Button
var peak := false
var streak_tab: Button
var streak_open := false
var streak: Dictionary = {}
var honor_tab: Button
var shopping := false
var honor: Dictionary = {}
var purchases: Array[Button] = []
var jewels: Array[Texture2D] = []

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE if banner else MOUSE_FILTER_STOP
	z_index = 13 if banner else 22
	if not banner:
		var shade := ColorRect.new()
		shade.color = MU.PANEL_SHADE
		add_child(shade)
		shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	panel = Control.new()
	add_child(panel)
	panel.size = Vector2(352, 54) if banner else Vector2(720, 354)
	panel.draw.connect(_paint)
	if banner:
		leave = _button("认输", 266, 5, 74, false)
		leave.pressed.connect(func() -> void: GameApp.arena_action("leave"))
	else:
		var close := _button("✕", 662, 7, 44, false)
		MU.apply_close_button(close)
		close.pressed.connect(queue_free)
		season_tab = _button("赛季榜", 102, 7, 74, true)
		trio = _button("3v3", 487, 7, 59, true)
		trio.pressed.connect(_trio)
		season_tab.pressed.connect(_toggle_season)
		GameApp.arena_season_changed.connect(_season_update)
		watch = _button("实时观战", 584, 281, 112, true)
		watch.pressed.connect(_watch)
		mail = _button("查看邮件", 584, 325, 112, false)
		mail.pressed.connect(_open_mail)
		five = _button("5v5", 550, 7, 52, true)
		five.pressed.connect(_five)
		refresh = _button("换批", 606, 7, 52, false)
		refresh.pressed.connect(func() -> void: GameApp.arena_action("refresh"))
		ladder_tab = _button("巅峰天梯", 385, 7, 96, true)
		ladder_tab.pressed.connect(_toggle_peak)
		streak_tab = _button("首胜连胜", 181, 7, 96, true)
		streak_tab.pressed.connect(_toggle_streak)
		GameApp.streak_changed.connect(_streak_update)
		honor_tab = _button("荣誉商店", 283, 7, 96, true)
		honor_tab.pressed.connect(_toggle_shop)
		GameApp.honor_changed.connect(_honor_update)
		for i in 4:
			var buy := _button("兑换", 575, 68 + 60*i, 112, true)
			buy.hide()
			buy.pressed.connect(_buy.bind(i))
			purchases.append(buy)
		for i in 3:
			var b := _button("挑战", 41 + 230*i, 235, 178, true)
			b.pressed.connect(_challenge.bind(i))
			buttons.append(b)
	resized.connect(_fit)
	_fit()
	GameApp.arena_changed.connect(_update)
	_update(GameApp.arena_state)
	if not banner:
		GameApp.arena_action("info")
		GameApp.query_streak()

func _five() -> void:
	if not has_node("ArenaFive"):
		var view := preload("res://scripts/ui/arena_five.gd").new()
		view.name = "ArenaFive"
		add_child(view)

func _trio() -> void:
	if not has_node("ArenaTrio"):
		var view := preload("res://scripts/ui/arena_trio.gd").new()
		view.name = "ArenaTrio"
		add_child(view)

func _watch() -> void:
	if not has_node("ArenaLive"):
		var live := preload("res://scripts/ui/arena_live.gd").new()
		live.name = "ArenaLive"
		add_child(live)

func _open_mail() -> void:
	if get_parent().has_method("open_mail"):
		queue_free()
		get_parent().open_mail()

func _toggle_season() -> void:
	season_open = not season_open
	_update(state)
	if not season_open:
		return
	board = {"msg": "正在查询…"}
	if GameApp.offline or not GameApp.client.is_open():
		board.msg = "请连接服务器"
	else:
		GameApp.arena_action("season")

func _season_update(data: Dictionary) -> void:
	if season_open:
		board = data
		panel.queue_redraw()

func _paint_season() -> void:
	_text(25, 39, "竞技赛季", 26, MU.GOLD_HI)
	if not board.has("month"):
		_text(0, 182, str(board.get("msg", "暂无榜单")), 18, MU.TEXT_SUB, 720)
		return
	_text(164, 36, "%s   /   主动挑战净积分榜" % board.month, 17, MU.TEXT_MAIN)
	var me: Dictionary = board.me
	panel.draw_style_box(PanelSkin.face(false), Rect2(20, 62, 241, 235))
	_crest(Vector2(140, 124), -1, MU.GOLD_HI)
	_text(20, 204, "我的积分   %+d" % int(me.points), 21, MU.GOLD_HI, 241)
	_text(20, 242, "第 %d 名" % int(me.rank) if int(me.rank) > 0 else "暂未上榜", 19, MU.TEXT_MAIN, 241)
	_text(20, 276, "净积分大于 0 即可上榜", 16, MU.TEXT_SUB, 241)
	for i in 3:
		var y := 62 + i*80
		var tint: Color = [MU.GOLD_HI, Color("c6d8e5"), Color("e7a16a")][i]
		var row: Dictionary = board.top[i] if i < board.top.size() else {}
		panel.draw_style_box(PanelSkin.face(false), Rect2(277, y, 423, 74))
		panel.draw_rect(Rect2(278,y+8,3,58), tint)
		_text(282, y+46, "#%d" % (i+1), 23, tint, 65)
		_text(352, y+32, str(row.get("name", "虚位以待")).left(9), 19, MU.TEXT_MAIN)
		_text(352, y+57, "%d 积分" % int(row.points) if row else "—", 16, tint)
		_text(534, y+44, "%d 金币" % int(board.gold[i]), 17, MU.GOLD_HI, 158)
	_text(0, 332, "防守不计分  ·  同分按角色 ID 升序  ·  北京时间每月 1 日零点换季，前三名邮件领奖", 16, MU.TEXT_SUB, 720)

func _toggle_peak() -> void:
	peak = not peak
	_update(state)

func _challenge(i: int) -> void:
	GameApp.arena_action("challenge", targets[i])

func _button(text: String, x: int, y: int, width: int, active: bool) -> Button:
	var b := Button.new()
	panel.add_child(b)
	PanelSkin.chip(b, active)
	b.add_theme_font_override("font", MU.body_font())
	b.add_theme_font_size_override("font_size", 18)
	b.text = text
	b.position = Vector2(x, y)
	b.size = Vector2(width, 44)
	return b

func _fit() -> void:
	panel.position = ((size - panel.size) * 0.5).round()
	if banner:
		panel.position.y = 8

func _update(data: Dictionary) -> void:
	state = data
	var active := bool(data.get("active", false))
	if banner:
		visible = active
		leave.visible = str(data.get("result", "")).is_empty()
	elif active:
		queue_free()
	else:
		season_tab.visible = not peak and not shopping and not streak_open
		season_tab.position.x = 530 if season_open else 102
		season_tab.text = "返回挑战" if season_open else "赛季榜"
		season_tab.size.x = 118 if season_open else 74
		streak_tab.visible = not season_open and not peak and not shopping
		streak_tab.position.x = 540 if streak_open else 181
		streak_tab.text = "返回挑战" if streak_open else "首胜连胜"
		honor_tab.visible = not season_open and not peak and not streak_open
		honor_tab.position.x = 540 if shopping else 283
		honor_tab.text = "返回挑战" if shopping else "荣誉商店"
		ladder_tab.visible = not season_open and not streak_open and not shopping and data.has("ladder")
		peak = peak and ladder_tab.visible
		refresh.visible = not season_open and not peak and not shopping and not streak_open
		mail.visible = refresh.visible
		watch.visible = refresh.visible
		trio.visible = refresh.visible
		five.visible = refresh.visible
		panel.size.y = 374 if refresh.visible else 354
		_fit()
		ladder_tab.position.x = 530 if peak else 385
		ladder_tab.text = "返回挑战" if peak else "巅峰天梯"
		var choices: Array = data.get("choices", [])
		var fee := int(data.get("fee", 0))
		portraits.clear()
		for i in 3:
			var card: Dictionary = choices[i] if i < choices.size() else {}
			targets[i] = int(card.get("id", 0))
			buttons[i].visible = not season_open and not streak_open and not shopping and not peak and targets[i] > 0
			buttons[i].text = "免费挑战" if fee == 0 else "挑战 · %d 金币" % fee
			var path := ClassVisuals.portrait(int(card.get("class", 1)))
			portraits.append(load(path) if ResourceLoader.exists(path) else null)
	panel.queue_redraw()

func _text(x: int, y: int, s: String, px: int, ink: Color, width := 0) -> void:
	panel.draw_string(MU.title_font() if px >= 20 else MU.body_font(), Vector2(x,y), s, HORIZONTAL_ALIGNMENT_CENTER if width else HORIZONTAL_ALIGNMENT_LEFT, width if width else -1, px, ink)

func _crest(center: Vector2, tier: int, tint: Color) -> void:
	panel.draw_set_transform(center)
	for side in [-1, 1]:
		panel.draw_set_transform(center, 0, Vector2(side, 1))
		for i in 3:
			var wing := PackedVector2Array([Vector2(30,-18), Vector2(98-i*12,-36), Vector2(82-i*11,-17), Vector2(30,-5)])
			for j in wing.size():
				wing[j].y += i*15
			panel.draw_colored_polygon(wing, tint.darkened(i*0.2))
	panel.draw_set_transform(center)
	var shield := PackedVector2Array([Vector2(0,-43),Vector2(38,-27),Vector2(31,17),Vector2(0,46),Vector2(-31,17),Vector2(-38,-27)])
	for scale_factor in [1.0, 0.89, 0.76]:
		panel.draw_set_transform(center, 0, Vector2.ONE * scale_factor)
		panel.draw_colored_polygon(shield, tint if scale_factor == 1.0 else Color("141216"))
		panel.draw_polyline(shield + PackedVector2Array([shield[0]]), MU.GOLD_HI if scale_factor == 1.0 else tint, 1.5, true)
	panel.draw_set_transform(center)
	_text(-31, 10, "★" if tier < 0 else ["I","II","III","IV","V","VI"][tier], 30, tint, 62)
	panel.draw_set_transform(Vector2.ZERO)

func _paint_peak(d: Dictionary) -> void:
	var tiers: Array = d.divisions
	var tier := int(d.division)
	var best := int(d.peak)
	var colors := [Color("de9868"),Color("c6d8e5"),Color("ffcd63"),Color("82e0ca"),Color("91caff"),Color("ff9977")]
	var tint: Color = colors[tier]
	_text(25, 39, "巅峰天梯", 26, MU.GOLD_HI)
	_text(165, 36, "%s  赛季     /     剩余 %d 天" % [d.season, int(d.days)], 17, MU.TEXT_MAIN)
	panel.draw_style_box(PanelSkin.face(false), Rect2(20,60,277,248))
	_crest(Vector2(158,119), tier, tint)
	_text(20, 194, "%s   ·   %d 分" % [tiers[tier].name,int(d.score)], 23, tint, 277)
	var status := "已达最高段位"
	var progress := 1.0
	if d.promoting:
		status = "%s晋级赛   %d 胜 %d 负  /  先赢 %d 场" % [tiers[tier+1].name,int(d.wins),int(d.losses),int(d.series)]
		progress = float(d.wins)/float(d.series)
	elif tier+1 < tiers.size():
		var gap := int(tiers[tier+1].min)-int(d.score)
		status = "距%s晋级赛还差 %d 分" % [tiers[tier+1].name,gap]
		progress = 1.0 - float(gap)/(float(tiers[tier+1].min)-float(tiers[tier].min))
	_text(20, 223, status, 16, MU.TEXT_MAIN, 277)
	panel.draw_rect(Rect2(42,236,233,6), Color("473929"))
	panel.draw_rect(Rect2(42,236,233*progress,6), tint)
	if d.has("lastDay"):
		var active: String = "上次 %d 日" % d.lastDay if d.lastDay else "本季未战"
		var debit: String = "%d 日扣 %d 分" % [d.nextDecay, d.nextLoss] if d.nextDecay else "本季暂无扣分"
		_text(20, 263, active + "   ·   " + debit, 15, MU.TEXT_SUB, 277)
	_text(20, 291, "赛季最高   /   " + str(tiers[best].name), 17, MU.GOLD_HI, 277)
	_text(324, 82, "段位", 16, MU.TEXT_SUB)
	_text(424, 82, "晋级门槛", 16, MU.TEXT_SUB)
	_text(560, 82, "赛季奖励 · 金币", 16, MU.TEXT_SUB)
	for i in tiers.size():
		var y := 91 + (5-i)*36
		var row := Rect2(311,y,389,34)
		panel.draw_rect(row, Color("49351d") if i == best else Color("111015"))
		if i == best:
			panel.draw_rect(row, MU.GOLD_DIM, false)
		panel.draw_rect(Rect2(311,y+5,3,24), colors[i])
		_text(325,y+23,tiers[i].name,17,colors[i])
		_text(413,y+23,"%d 分" % int(tiers[i].min),16,MU.TEXT_MAIN,86)
		_text(550,y+23,"%d" % int(tiers[i].gold),17,MU.GOLD_HI,128)
	_text(0,335,"竞技场胜 +%d / 负 -%d   ·   超过 %d 天未战每天扣 %d 分   ·   月末按最高段位发邮件" % [int(d.win),int(d.loss),int(d.grace),int(d.decay)],16,MU.TEXT_MAIN,720)

func _toggle_streak() -> void:
	streak_open = not streak_open
	_update(state)
	if streak_open:
		_streak_update({"msg": "正在查询战绩…"})
		GameApp.query_streak()

func _streak_update(data: Dictionary) -> void:
	streak = data
	panel.queue_redraw()

func _reward_hint() -> String:
	if not streak.get("milestones"):
		return "每日按排名发奖 · 邮件领取"
	var count := int(streak.current)
	var bonus := 0 if streak.claimed else int(streak.first)
	var hint := "里程碑已全部达成"
	for m in streak.milestones:
		var gap := int(m.wins) - count
		if gap > 0:
			if gap == 1:
				bonus += int(m.gold)
			hint = "再胜 %d 场 +%d 金币" % [gap, int(m.gold)]
			break
	if bonus > 0:
		hint = "下场胜利 +%d 金币" % bonus
	return "%d 连胜  ·  %s" % [count, hint]

func _paint_streak() -> void:
	_text(25, 39, "首胜连胜", 26, MU.GOLD_HI)
	if not streak.get("milestones"):
		_text(0, 183, str(streak.get("msg", "暂无战绩")), 18, MU.TEXT_SUB, 720)
		return
	var count := int(streak.current)
	_text(155, 36, "竞技场  /  组队副本     ·     奖励自动到账", 16, MU.TEXT_MAIN)
	panel.draw_style_box(PanelSkin.face(false), Rect2(20, 60, 334, 246))
	_text(38, 94, "每日首胜", 20, MU.GOLD_HI)
	_text(141, 93, "+%d 金币" % int(streak.first), 17, MU.TEXT_MAIN)
	_text(265, 93, "已领取" if streak.claimed else "待首胜", 17, Color("91dbbd") if streak.claimed else MU.GOLD_HI)
	panel.draw_line(Vector2(38,108), Vector2(336,108), MU.GOLD_DIM)
	_text(38, 148, "%d 连胜" % count, 29, MU.GOLD_HI)
	_text(198, 146, "历史最佳   %d" % int(streak.best), 17, MU.TEXT_MAIN, 140)
	for i in range(streak.milestones.size()):
		var m: Dictionary = streak.milestones[i]
		var y := 162 + i * 45
		var earned := count >= int(m.wins)
		panel.draw_rect(Rect2(36,y,302,38), Color("48341d") if earned else Color("111015"))
		panel.draw_rect(Rect2(36,y+36,302*minf(1.0,float(count)/float(m.wins)),2), MU.GOLD_HI)
		_text(47,y+25,"%d 连胜" % int(m.wins),17,MU.TEXT_MAIN)
		_text(136,y+25,"+%d 金币" % int(m.gold),17,MU.GOLD_HI)
		_text(271,y+25,"已达成" if earned else "%d / %d" % [count,int(m.wins)],16,Color("91dbbd") if earned else MU.TEXT_SUB)
	_text(378, 88, "历史连胜榜", 21, MU.GOLD_HI)
	_text(553, 87, "每 5 分钟更新", 16, MU.TEXT_SUB, 142)
	var board: Array = streak.board if streak.get("board") is Array else []
	if board.is_empty():
		_text(370, 210, "暂无上榜勇士", 18, MU.TEXT_SUB, 330)
	for i in mini(board.size(), 5):
		var row: Dictionary = board[i]
		var y := 102 + i * 41
		var tint: Color = [MU.GOLD_HI, Color("cfdeea"), Color("e7a16a"), MU.TEXT_SUB, MU.TEXT_SUB][int(row.rank)-1]
		panel.draw_rect(Rect2(370,y,330,38), Color("392b1d") if int(row.rank) == 1 else Color("131116"))
		panel.draw_rect(Rect2(370,y+5,3,28), tint)
		_text(380,y+26,"#%d" % int(row.rank),18,tint,40)
		_text(431,y+26,str(row.name).left(8),17,MU.TEXT_MAIN)
		_text(586,y+26,"%d 连胜" % int(row.best),17,tint,108)
	_text(0,334,"每日 00:00 重置首胜   ·   连胜可跨日，战败或中途退出副本后重新累计",16,MU.TEXT_MAIN,720)

func _toggle_shop() -> void:
	shopping = not shopping
	_update(state)
	_honor_update({"msg": "正在查询荣誉…"})
	if shopping:
		GameApp.honor_action("view")

func _buy(i: int) -> void:
	if shopping and not purchases[i].disabled:
		for b in purchases:
			b.disabled = true
		GameApp.honor_action("buy", int(honor.offers[i].id))

func _honor_update(data: Dictionary) -> void:
	honor = data
	jewels.clear()
	var offers: Array = data.offers if data.get("offers") is Array else []
	for i in purchases.size():
		var b := purchases[i]
		b.visible = shopping and i < offers.size()
		if b.visible:
			var row: Dictionary = offers[i]
			var path := "res://assets/ui/icons/item_%d.png" % int(row.id)
			jewels.append(load(path) if ResourceLoader.exists(path) else null)
			b.disabled = int(row.left) <= 0 or int(data.balance) < int(row.cost)
			b.text = "已兑完" if int(row.left) <= 0 else ("荣誉不足" if b.disabled else "兑换")
			var required := int(row.get("tier", 0))
			if required > int(data.tier):
				b.disabled = true
				b.text = "%s解锁" % data.ranks[required].name
	panel.queue_redraw()

func _paint_shop() -> void:
	_text(25, 39, "荣誉商店", 26, MU.GOLD_HI)
	if not honor.get("ranks") or not honor.get("offers"):
		_text(0, 180, str(honor.get("msg", "暂无商品")), 18, MU.TEXT_SUB, 720)
		return
	var tier := int(honor.tier)
	var ranks: Array = honor.ranks
	var earned := int(honor.earned)
	_text(164, 36, "可用荣誉   %d" % int(honor.balance), 19, MU.GOLD_HI)
	_text(20, 317, "按组兑换 · 只扣可用荣誉，军衔不降 · 每周一 00:00 补货", 14, MU.TEXT_MAIN, 680)
	if not str(honor.get("msg", "")).is_empty():
		_text(320, 36, str(honor.get("msg", "")), 16, MU.TEXT_MAIN, 210)
	panel.draw_style_box(PanelSkin.face(false), Rect2(20, 60, 240, 240))
	_crest(Vector2(140, 118), tier, MU.GOLD_HI)
	_text(20, 193, str(ranks[tier].name), 24, MU.GOLD_HI, 240)
	_text(20, 220, "累计荣誉   %d" % earned, 17, MU.TEXT_MAIN, 240)
	var hint := "已达最高军衔"
	var progress := 1.0
	if tier + 1 < ranks.size():
		var goal := int(ranks[tier+1].min)
		hint = "距%s还差 %d 荣誉" % [ranks[tier+1].name, goal-earned]
		progress = 1.0 - float(goal-earned) / (goal-int(ranks[tier].min))
	panel.draw_rect(Rect2(46, 235, 188, 6), Color("53422f"))
	panel.draw_rect(Rect2(46, 235, 188*progress, 6), MU.GOLD_HI)
	_text(20, 273, hint, 16, MU.TEXT_SUB, 240)
	for i in jewels.size():
		var row: Dictionary = honor.offers[i]
		var y := 63 + 60*i
		panel.draw_style_box(PanelSkin.face(false), Rect2(274, y, 426, 54))
		if jewels[i]:
			panel.draw_texture_rect(jewels[i], Rect2(282, y+5, 44, 44), false)
		_text(332, y+23, "%s ×%d" % [row.name, int(row.get("count", 1))], 16, MU.TEXT_MAIN)
		_text(335, y+44, "本周剩余 %d / %d" % [int(row.left), int(row.limit)], 15, MU.TEXT_SUB)
		_text(462, y+34, "%d 荣誉" % int(row.cost), 18, MU.GOLD_HI, 100)
	_text(0, 340, "竞技场胜利 +%d    ·    盟战击杀 +%d    ·    攻城击杀 +%d    ·    战场轮换哨站首夺 +5" % [int(honor.arena), int(honor.war), int(honor.siege)], 15, MU.TEXT_MAIN, 720)

func _usage() -> String:
	if not state.has("free"):
		return ""
	var free := int(state.free)
	var left := "今日免费剩 %d" % free
	if state.has("daily"):
		left += "/%d" % int(state.daily)
	var fee := int(state.get("paidFee", state.get("fee", 0)))
	if fee <= 0:
		return left + " 次"
	var paid := "付费已用 %d 次" % int(state.get("paidUsed", 0)) if state.has("paidFee") else "付费挑战"
	return "%s 次   ·   %s   %d 金币/次" % [left, paid, fee]

func _daily_reward() -> String:
	var rank := int(state.get("rank", 0))
	var tiers: Array = state.get("rewards", [])
	if rank <= 0 or tiers.is_empty():
		return "每日排名奖励  ·  结算后通过邮件发放"
	var current := "暂无奖励"
	var goal := "已达最高档"
	for tier in tiers:
		var cutoff := int(tier.rank)
		var gold := int(tier.gold)
		if rank <= cutoff:
			current = "预计 %d 金币" % gold
			break
		goal = "再升 %d 名进前 %d：%d 金币" % [rank-cutoff, cutoff, gold]
	return "每日排名邮件  ·  %s  ·  %s" % [current, goal]

func _matchup(mine: int, opponent: int) -> String:
	if mine <= 0 or opponent <= 0:
		return "防守镜像 · 战力无法比较"
	var diff := opponent - mine
	if diff == 0:
		return "双方战力相同"
	var label := "对手战力更高" if diff > 0 else "对手战力更低"
	if absi(diff) <= mine * 0.1:
		label = "战力接近"
	return "%s  %+d" % [label, diff]

func _preview(p: Dictionary) -> Array[String]:
	var lines: Array[String] = []
	if not state.has("points") or not p.has("winDelta") or not p.has("lossDelta"):
		return lines
	# ArenaScore transfers points between players; neither balance can go below zero.
	var points := int(state.points)
	var gain := mini(int(p.winDelta), int(p.get("points", 0)))
	var loss := maxi(int(p.lossDelta), -points)
	lines.append("胜 %d (%+d)" % [points + gain, gain])
	lines.append("负 %d (%+d)" % [points + loss, loss])
	return lines

func _paint() -> void:
	var rect := Rect2(Vector2.ZERO, panel.size)
	var msg := str(state.get("msg", ""))
	if banner:
		panel.draw_style_box(PanelSkin.frame(), rect)
		var result := str(state.get("result", ""))
		var live: Dictionary = state.get("live", {})
		var score: String = "%d : %d" % live.score if live else ""
		if result.is_empty() and live:
			_text(12, 35, "%s   %s   %ds" % [score, "准备" if live.result else msg.left(6), int(live.seconds)], 18, MU.GOLD_HI, 246)
		elif result.is_empty():
			_text(18, 35, "竞技场   /   " + msg.left(9), 18, MU.GOLD_HI)
		else:
			_text(0, 36, score + "  " + result + "  ·  " + (msg if msg else "积分  %+d" % int(state.delta)), 24, MU.GOLD_HI if result == "胜利" else Color("ff9881"), 352)
		return
	PanelSkin.draw_window(panel, rect)
	MU.draw_gold_corners(panel, rect.grow(-4), 20)
	if season_open:
		_paint_season()
		return
	if streak_open:
		_paint_streak()
		return
	if shopping:
		_paint_shop()
		return
	if peak:
		_paint_peak(state.ladder)
		return
	_text(21, 38, "竞技场", 25, MU.GOLD_HI)
	if int(state.get("rank", 0)) > 0:
		var me := "我  #%d   %d 积分" % [int(state.rank), int(state.get("points", 0))]
		if int(state.get("power", 0)) > 0:
			me += "   战力 %d" % int(state.power)
		_text(22, 74, me, 16, MU.GOLD_HI)
	_text(293, 74, _usage(), 15, MU.TEXT_MAIN, 410)
	var choices: Array = state.get("choices", [])
	for i in 3:
		var x := 22 + 230*i
		var card := Rect2(x, 85, 216, 202)
		panel.draw_style_box(PanelSkin.face(false), card)
		if i >= choices.size():
			_text(x, 190, "暂无对手", 18, MU.TEXT_SUB, 216)
			continue
		var p: Dictionary = choices[i]
		var power := int(p.get("power", 0))
		var mine := int(state.get("power", 0))
		var comparable := mine > 0 and power > 0
		var diff := power - mine
		var accent := MU.GOLD_HI
		if comparable and absf(diff) > mine * 0.1:
			accent = Color("ff9881") if diff > 0 else Color("91dbbd")
		panel.draw_line(Vector2(x+12, 86), Vector2(x+204, 86), accent, 2)
		var face := Rect2(x+13, 99, 54, 54)
		var nick := str(p.name)
		_text(x+76, 114, nick if nick.length() <= 7 else nick.left(6)+"…", 18, MU.GOLD_HI, 133)
		_text(x+76, 135, "%s  Lv.%d" % [ServerRules.class_name_of(int(p["class"])), int(p.level)], 15, MU.TEXT_MAIN, 133)
		_text(x+76, 155, "%d 转   ·   #%d" % [int(p.get("rebirth", 0)), int(p.rank)], 15, MU.TEXT_SUB, 133)
		if portraits[i]:
			panel.draw_texture_rect(portraits[i], face, false)
		panel.draw_rect(face, accent, false, 1.5)
		MU.draw_gold_corners(panel, face.grow(3), 9)
		var strength := "战力 %d" % power if power else "战力未知"
		_text(x, 179, "%s   ·   %d 积分" % [strength, int(p.get("points", 0))], 16, MU.TEXT_MAIN, 216)
		_text(x, 201, _matchup(mine, power), 16, accent, 216)
		var preview := _preview(p)
		if not preview.is_empty():
			panel.draw_rect(Rect2(x+5,207,206,24), Color("101118"))
			_text(x+5, 225, preview[0], 15, Color("91dbbd"), 103)
			_text(x+108, 225, preview[1], 15, Color("ff9881"), 103)
		else:
			_text(x, 225, "积分以结算为准", 15, MU.TEXT_SUB, 216)
	var rules := "三局两胜 · 整场计费一次 · 00:00 重置"
	if state.get("band"):
		rules += "   ·   排名 ±%d 内匹配   ·   每局 %d 秒" % [int(state.band), int(state.seconds)]
	if choices.is_empty():
		rules = "附近排名暂无对手，请稍后免费刷新" if state.has("rank") else "正在匹配防守镜像…"
	_text(24, 308, _daily_reward(), 16, MU.GOLD_HI)
	if streak.get("milestones"):
		var first := "首胜已领取" if streak.claimed else "含首胜 %d 金币" % int(streak.first)
		_text(24, 332, _reward_hint() + "  ·  " + first + "  ·  自动到账", 16, Color("91dbbd"))
	else:
		_text(24, 332, "首胜与连胜奖励自动到账，可在「首胜连胜」查看", 15, MU.TEXT_MAIN)
	_text(24, 355, msg if msg else rules, 15, Color("ff9881") if msg else MU.TEXT_SUB, 550)
