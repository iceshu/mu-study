extends Panel

const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const GOLD := Color("ffda87")
const IVORY := Color("fff1d5")
enum Kind { TREASURE, BOUNTY, DUEL, VAULT, TRIAL, REALM, WHEEL, QUIZ, DICE, SPRITE, BEAST, FASHION, WALL, PACKET, RAID, SIEGE, EXPEDITION, CHAIN, TRUST }
var kind := Kind.TREASURE
var month: Label
var personal: Label
var rows: Array[Label] = []
var reload_board := Button.new()
var hunt_guide: Label

func _label(x: int, y: int, width: int, text: String, px: int, tint: Color) -> Label:
	var l := Label.new()
	l.position = Vector2(x, y)
	l.size = Vector2(width, 32)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.clip_text = true
	l.text = text
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", tint)
	add_child(l)
	return l

var daily_war := false

func _ready() -> void:
	daily_war = kind == Kind.SIEGE and int(GameApp.war_state.get("slots", 0)) == 0
	name = ["TreasureBoard", "BountyBoard", "DuelBoard", "VaultBoard", "TrialBoard", "RealmBoard", "WheelBoard", "QuizBoard", "DiceBoard", "SpriteBoard", "BeastBoard", "FashionBoard", "WallBoard", "PacketBoard", "RaidBoard", "WarBoard" if daily_war else "SiegeBoard", "ExpeditionBoard", "ChainSeasonBoard", "TrustSeasonBoard"][kind]
	size = Vector2(536, 380 if kind == Kind.TREASURE else 348)
	set_anchors_and_offsets_preset(PRESET_CENTER, PRESET_MODE_KEEP_SIZE)
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	draw.connect(func(): MuTheme.draw_panel(self, Rect2(Vector2.ZERO, size)))
	month = _label(8, 12, 520, "", 22, GOLD)
	MuTheme.style_title(month)
	_label(8, 44, 520, "北京时间每月结算   ·   %s   ·   前三名邮件发奖" % ["每次挖宝计 1 次", "每单领奖计 1 次", "免费和押金切磋均计胜场", "三关全过计 1 次", "按最高通关波数排名", "按最高通关层数排名", "免费和金币转盘均计次", "按答题累计积分排名", "每胜一局计 1 场", "仅计精灵镜像挑战胜场", "仅计神兽挑战胜场", "按时装秀累计获票排名", "按留言累计获赞排名", "按发出金币排名，退款不扣减", "每周首次团本通关计 1 次", "仅计盟战击杀敌盟勇者" if daily_war else "仅计攻城战击杀敌盟勇者", "每次领取战利品计 1 次", "每日十环全部领取计 1 次", "离线托管仅计成功项目"][kind], 14, Color("d2b991"))
	var columns := [20, 96, 278, 380]
	var widths := [76, 182, 102, 136]
	for j in 4:
		_label(columns[j], 76, widths[j], ["名次", "勇者", ["挖宝次数", "完成单数", "切磋胜场", "通关次数", "最高波数", "最高层数", "转盘次数", "答题积分", "骰局胜场", "竞技胜场", "神兽胜场", "获票数", "获赞数", "发出金币", "通关次数", "击杀次数", "领奖次数", "完成次数", "完成项目"][kind], "奖励金币"][j], 15, GOLD)
	for i in 3:
		var band := ColorRect.new()
		band.position = Vector2(20, 110 + i * 39)
		band.size = Vector2(496, 36)
		band.color = [Color("48331c"), Color("2a2420"), Color("251e19")][i]
		add_child(band)
		for j in 4:
			rows.append(_label(columns[j], int(band.position.y) + 2, widths[j], "", 16, GOLD if i == 0 or j == 3 else IVORY))
	personal = _label(8, 235, 520, "", 17, GOLD)
	var back := Button.new()
	for b in [back, reload_board]:
		add_child(b)
		PanelSkin.chip(b, b == reload_board)
		b.size = Vector2(158, 44)
	back.text = ["返回日常", "返回悬赏", "返回日常", "返回金库", "返回试炼", "返回秘境", "返回转盘", "返回答题", "返回骰局", "返回竞技", "返回神兽", "返回时装秀", "返回留言墙", "返回红包", "返回团本", "返回盟战" if daily_war else "返回攻城", "返回远征", "返回任务链", "返回托管"][kind]
	back.position = Vector2(100, 282)
	back.pressed.connect(queue_free)
	reload_board.text = "刷新榜单"
	reload_board.position = Vector2(278, 282)
	if kind == Kind.TREASURE:
		back.position.y = 319
		reload_board.position.y = 319
		personal.position.y = 226
		hunt_guide = _label(12, 255, 512, "", 14, IVORY)
		hunt_guide.size.y = 64
		hunt_guide.add_theme_constant_override("line_spacing", 1)
	if kind == Kind.SIEGE:
		reload_board.pressed.connect(GameApp.send_war.bind("season"))
		GameApp.siege_season_changed.connect(_update)
		_update({})
		GameApp.send_war("season")
	elif kind == Kind.RAID:
		reload_board.pressed.connect(GameApp.request_raid_season)
		GameApp.raid_season_changed.connect(_update)
		_update({})
		GameApp.request_raid_season()
	elif kind == Kind.PACKET:
		reload_board.pressed.connect(GameApp.request_packet_season)
		GameApp.packet_season_changed.connect(_update)
		_update({})
		GameApp.request_packet_season()
	elif kind == Kind.WALL:
		reload_board.pressed.connect(GameApp.wall_action.bind("season"))
		GameApp.wall_season_changed.connect(_update)
		_update({})
		GameApp.wall_action("season")
	elif kind == Kind.FASHION:
		reload_board.pressed.connect(GameApp.fashion_action.bind("season"))
		GameApp.fashion_season_changed.connect(_update)
		_update({})
		GameApp.fashion_action("season")
	elif kind == Kind.EXPEDITION:
		reload_board.pressed.connect(GameApp.sprite_action.bind("expedition_season"))
		GameApp.expedition_season_changed.connect(_update)
		_update({})
		GameApp.sprite_action("expedition_season")
	elif kind == Kind.TRUST:
		reload_board.pressed.connect(GameApp.trust_action.bind("season"))
		GameApp.trust_season_changed.connect(_update)
		_update({})
		GameApp.trust_action("season")
	elif kind == Kind.CHAIN:
		reload_board.pressed.connect(GameApp.request_chain.bind("season"))
		GameApp.chain_changed.connect(_update)
		_update({})
		GameApp.request_chain("season")
	elif kind == Kind.BEAST:
		reload_board.pressed.connect(GameApp.sprite_action.bind("beast_season"))
		GameApp.beast_season_changed.connect(_update)
		_update({})
		GameApp.sprite_action("beast_season")
	elif kind == Kind.SPRITE:
		reload_board.pressed.connect(GameApp.sprite_action.bind("season"))
		GameApp.sprite_season_changed.connect(_update)
		_update({})
		GameApp.sprite_action("season")
	elif kind == Kind.DICE:
		reload_board.pressed.connect(GameApp.dice_action.bind("season"))
		GameApp.dice_season_changed.connect(_update)
		_update({})
		GameApp.dice_action("season")
	elif kind == Kind.QUIZ:
		reload_board.pressed.connect(GameApp.quiz_action.bind("season", "", 0, 0))
		GameApp.quiz_season_changed.connect(_update)
		_update({})
		GameApp.quiz_action("season", "", 0, 0)
	elif kind == Kind.WHEEL:
		reload_board.pressed.connect(func(): GameApp.wheel_action("season"))
		GameApp.wheel_season_changed.connect(_update)
		_update({})
		GameApp.wheel_action("season")
	elif kind == Kind.REALM:
		reload_board.pressed.connect(GameApp.secret_action.bind("season", 0))
		GameApp.realm_season_changed.connect(_update)
		_update({})
		GameApp.secret_action("season")
	elif kind == Kind.TRIAL:
		reload_board.pressed.connect(GameApp.trial_action.bind("season"))
		GameApp.trial_season_changed.connect(_update)
		_update({})
		GameApp.trial_action("season")
	elif kind == Kind.VAULT:
		reload_board.pressed.connect(func(): GameApp.heist_action("season"))
		GameApp.vault_season_changed.connect(_update)
		_update({})
		GameApp.heist_action("season")
	elif kind == Kind.DUEL:
		back.position.x = 20
		reload_board.position.x = 358
		var cup := Button.new()
		cup.name = "Cup"
		cup.text = "切磋锦标赛"
		cup.position = Vector2(189, 282)
		cup.size = back.size
		PanelSkin.chip(cup, true)
		add_child(cup)
		cup.pressed.connect(func():
			var ui := preload("res://scripts/ui/pvp_board.gd").new()
			ui.board = "cup"
			hide()
			ui.tree_exiting.connect(show)
			add_sibling(ui))
		reload_board.pressed.connect(GameApp.duel_action.bind("season", 0))
		GameApp.duel_season_changed.connect(_update)
		_update({})
		GameApp.duel_action("season", 0)
	elif kind == Kind.BOUNTY:
		reload_board.pressed.connect(func(): GameApp.request_bounty())
		GameApp.bounty_changed.connect(_refresh_bounty)
		_refresh_bounty()
		GameApp.request_bounty()
	else:
		reload_board.pressed.connect(func(): GameApp.treasure_action("info"))
		GameApp.treasure_changed.connect(_update)
		_update(GameApp.treasure)
		GameApp.treasure_action("info")

func _refresh_bounty() -> void:
	_update(GameApp.bounty)

func _update(state: Dictionary) -> void:
	var title: String = ["寻宝赛季", "悬赏赛季", "切磋赛季", "金库赛季", "试炼赛季", "秘境赛季", "转盘赛季", "答题赛季", "骰子赛季", "精灵赛季", "神兽赛季", "时装赛季", "留言赛季", "红包赛季", "团本赛季", "盟战赛季" if daily_war else "攻城赛季", "远征赛季", "任务链赛季", "托管赛季"][kind]
	if kind == Kind.TREASURE:
		var route := "精英 / 首领掉图 → 背包用图 → 自动寻路 → 1 格内点挖宝"
		var cost := "无需钥匙  ·  每段扣 1 次  ·  高级图三段奖励 ×2 / ×3 / ×4"
		var loot := "普通图 1 段：金币、祝福宝石和治疗药水"
		if state.has("baseGold"):
			loot = "普通图：%d 金币、祝福宝石和治疗药水各 1" % state.baseGold
		if state.get("advancedPct", 0) > 0:
			loot += "  ·  %d%% 得高级图" % state.advancedPct
		var stage := int(state.get("stage", 0))
		if stage > 0:
			var pending := int(state.stages) - stage + 1
			var action := "点顶部提示寻路，1 格内挖宝" if state.left > 0 else "明日刷新续挖"
			route = "第 %d/%d 段  (%d, %d)  ·  %s" % [stage, state.stages, state.x, state.y, action]
			cost = "无需钥匙  ·  每段扣 1 次  ·  本图还需 %d 次，今日可挖 %d 段" % [pending, mini(pending, int(state.left))]
			if state.stages == 3 and state.has("baseGold"):
				loot = "本段：%d 金币、祝福宝石和治疗药水各 %d" % [int(state.baseGold) * (stage + 1), stage + 1]
		hunt_guide.text = route + "\n" + cost + "\n" + loot
	var s: Dictionary = state.season if state.get("season") is Dictionary else {"msg": "正在查询…" if state.is_empty() else title + "暂未开放"}
	month.text = title + ("    ·    " + s.month if s.has("month") else "")
	if kind == Kind.TREASURE and state.has("left"):
		month.text += "    ·    今日余 %d 次" % state.left
	var me: Dictionary = s.get("me", {})
	var score: String = {Kind.TRIAL: "wave", Kind.REALM: "tier"}.get(kind, "count")
	var unit: String = {Kind.TRIAL: "波", Kind.REALM: "层", Kind.QUIZ: "分", Kind.DICE: "场", Kind.SPRITE: "场", Kind.BEAST: "场", Kind.FASHION: "票", Kind.WALL: "赞", Kind.PACKET: "金币", Kind.TRUST: "项"}.get(kind, "次")
	var caption: String = ["我的挖宝", "我的悬赏", "我的胜场", "我的通关", "本月最高", "本月最高", "我的转盘", "我的积分", "我的胜场", "我的胜场", "我的胜场", "我的获票", "我的获赞", "我已发出", "我的通关", "我的击杀", "我的领奖", "我的完成", "我的托管"][kind]
	personal.text = s.get("msg", "%s  %d %s     ·     %s" % [caption, me.get(score, 0), unit, "第 %d 名" % me.rank if me.get("rank", 0) else "未上榜"])
	for i in 3:
		var row: Dictionary = s.top[i] if i < s.get("top", []).size() else {}
		rows[i*4].text = str(i+1)
		rows[i*4+1].text = row.get("name", "—" if s.has("msg") else "虚位以待")
		rows[i*4+2].text = "%d" % row[score] if row else "—"
		rows[i*4+3].text = "%d" % s.gold[i] if s.has("gold") else "—"
