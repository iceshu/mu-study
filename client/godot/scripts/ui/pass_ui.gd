extends Control

const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const GOLD := Color("ffcf73")
const DIM := Color("b7a78f")
const PAPER := Color("f6ebd5")
const GREEN := Color("99ddba")
const ROW := 54
const REWARDS := {"gold":"金币", "potions":"治疗药水", "horn":"小喇叭", "gems":"祝福宝石"}
var panel := Control.new()
var scroll := ScrollContainer.new()
var list := Control.new()
var unlock: Button
var collect: Button
var jump_ready: Button
var jump_next: Button
var jump_final: Button
var first_ready := -1
var claims: Array[Button] = []
var rows: Array = []
var season := 0
var ready_counts := [0, 0]
var preview := ""
var preview_title := ""

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	z_index = 22
	var shade := ColorRect.new()
	shade.color = MuTheme.PANEL_SHADE
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(shade)
	shade.gui_input.connect(func(event: InputEvent):
		if PanelSkin.outside_press(panel, event): queue_free())
	add_child(panel)
	panel.size = Vector2(792,370)
	panel.draw.connect(_paint)
	var clock := Timer.new()
	add_child(clock)
	clock.timeout.connect(panel.queue_redraw)
	clock.start(30.0)
	var close := _button(panel, 734, 6, 44)
	MuTheme.apply_close_button(close)
	close.text = "✕"
	close.pressed.connect(queue_free)
	jump_ready = _button(panel, 20, 260, 112)
	jump_ready.text = "定位可领"
	jump_ready.pressed.connect(func(): _show_tier(first_ready))
	jump_next = _button(panel, 140, 260, 112)
	jump_next.pressed.connect(func(): _show_tier(int(GameApp.season_pass.tier)))
	jump_final = _button(panel, 260, 260, 112)
	jump_final.text = "满阶预览"
	jump_final.pressed.connect(_show_tier.bind(29))
	unlock = _button(panel, 386, 312, 226)
	unlock.pressed.connect(GameApp.pass_action.bind("unlock"))
	collect = _button(panel, 620, 312, 152)
	collect.pressed.connect(GameApp.pass_action.bind("all"))
	panel.add_child(scroll)
	scroll.position = Vector2(18,88)
	scroll.size = Vector2(756,ROW*3)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.add_child(list)
	list.custom_minimum_size = Vector2(738,ROW*30)
	list.draw.connect(_draw_rows)
	for i in 30:
		for track in ["free", "elite"]:
			var b := _button(list, 300 if track == "free" else 642, ROW*i+4, 88)
			b.pressed.connect(GameApp.pass_action.bind("claim", i+1, track))
			claims.append(b)
	resized.connect(_fit)
	_fit()
	GameApp.pass_changed.connect(_refresh)
	_refresh()
	GameApp.pass_action()

func _fit() -> void:
	var fit := minf(1.0, minf((size.x-16)/panel.size.x, (size.y-12)/panel.size.y))
	panel.scale = Vector2.ONE * fit
	panel.position = ((size-panel.size*fit)*0.5).floor()

func _button(parent: Control, x: int, y: int, width: int) -> Button:
	var b := Button.new()
	parent.add_child(b)
	PanelSkin.chip(b)
	b.position = Vector2(x,y)
	b.size = Vector2(width,44)
	b.add_theme_font_override("font", MuTheme.body_font())
	b.add_theme_font_size_override("font_size",16)
	return b

func _show_tier(index: int) -> void:
	scroll.scroll_vertical = maxi(0,index)*ROW

func _refresh() -> void:
	var s := GameApp.season_pass
	rows = s.get("rows", [])
	scroll.visible = rows.size() == 30
	for b in [unlock, collect, jump_ready, jump_next, jump_final]:
		b.visible = scroll.visible
	panel.queue_redraw()
	list.queue_redraw()
	if not scroll.visible:
		season = 0
		return
	unlock.disabled = s.elite
	unlock.text = "精英已解锁" if s.elite else "解锁精英  ·  %d 金币" % s.cost
	jump_next.disabled = s.tier >= 30
	jump_next.text = "已满阶" if jump_next.disabled else "预览 %d 阶" % (int(s.tier)+1)
	var totals := {}
	ready_counts = [0, 0]
	preview_title = ""
	first_ready = -1
	for i in rows.size():
		for j in 2:
			var cell: Dictionary = rows[i].free if j == 0 else rows[i].elite
			var b := claims[2*i+j]
			PanelSkin.chip(b, cell.ready)
			b.disabled = not cell.ready
			b.text = "已领取" if cell.claimed else ("领取" if cell.ready else ("未解锁" if j and not s.elite else "未达成"))
			if cell.claimed: b.add_theme_color_override("font_disabled_color", GREEN)
			if cell.ready:
				if first_ready < 0: first_ready = i
				ready_counts[j] += 1
				for key in REWARDS:
					if cell.has(key): totals[key] = totals.get(key, 0) + int(cell[key])
				if cell.has("title"): preview_title = cell.title
	preview = _reward_text(totals, "×")
	var count := int(ready_counts[0]) + int(ready_counts[1])
	jump_ready.disabled = count == 0
	collect.disabled = count == 0
	collect.text = "一键领取（%d）" % count if count else "暂无可领"
	PanelSkin.chip(collect, count > 0)
	if season != int(s.season):
		season = int(s.season)
		_show_tier.call_deferred(first_ready if count else int(s.tier))

func _reward_text(reward: Dictionary, separator := " ×") -> String:
	var parts := PackedStringArray()
	for key in REWARDS:
		if reward.has(key): parts.append("%s%s%d" % [REWARDS[key],separator,reward[key]])
	return "  ".join(parts)

func _expiry_hint(seconds: int) -> String:
	if seconds <= 0: return "已到期，请刷新"
	if seconds >= 86400: return "剩余 %d 天" % (seconds / 86400)
	if seconds >= 3600: return "剩余 %d 小时" % (seconds / 3600)
	return "剩余 %d 分钟" % ceili(seconds / 60.0)

func _text(c: Control, x: int, y: int, text: String, color := PAPER, px := 16) -> void:
	c.draw_string(MuTheme.body_font(),Vector2(x,y),text,HORIZONTAL_ALIGNMENT_LEFT,-1,px,color)

func _paint() -> void:
	PanelSkin.draw_window(panel, Rect2(Vector2.ZERO,panel.size))
	MuTheme.draw_gold_corners(panel, Rect2(Vector2(5,5),panel.size-Vector2(10,10)))
	_text(panel,22,36,"赛季通行证",GOLD,22)
	var s := GameApp.season_pass
	if rows.size() != 30:
		_text(panel,320,192,s.get("msg","等待服务器同步"),DIM)
		return
	_text(panel,150,35,"S%d" % s.season,GOLD,18)
	_text(panel,202,35,"%d / 30 阶" % s.tier,PAPER,18)
	var progress := int(s.xp)%int(s.step) if s.tier < 30 else int(s.step)
	panel.draw_rect(Rect2(296,24,100,8),Color("514432"))
	panel.draw_rect(Rect2(296,24,100.0*progress/s.step,8),GOLD)
	_text(panel,406,34,"%d / %d" % [progress,s.step],PAPER,14)
	var cutoff := Time.get_unix_time_from_datetime_string(s.end + "T00:00:00") - 8*3600
	var left := cutoff - int(Time.get_unix_time_from_system())
	_text(panel,494,24,"北京时间 %s 00:00 结束" % s.end,GOLD,15)
	_text(panel,494,44,_expiry_hint(left),Color("ffad88") if left < 86400 else DIM,14)
	_text(panel,30,77,"阶位",DIM)
	_text(panel,94,77,"免费  ·  %d 项可领" % ready_counts[0],PAPER,17)
	_text(panel,280,76,"到期未领作废",Color("ffad88"),14)
	_text(panel,432,77,"精英  ·  %d 项可领" % ready_counts[1] if s.elite else "精英  ·  未解锁",GOLD,17)
	var elite_hint: String = "本季可补领 %d 阶" % s.tier if s.tier else "仅本季有效"
	_text(panel,585,76,"到期可领项补发至邮箱" if s.elite else elite_hint,DIM,14)
	var goal: String = "已达满阶" if s.tier >= 30 else "再获 %d 经验升至 %d 阶" % [s.step-progress,s.tier+1]
	_text(panel,23,327,goal,GOLD)
	_text(panel,23,350,"经验来源：每日活跃、万魔塔、竞技场、组队副本及活动",DIM,13)
	panel.draw_rect(Rect2(386,258,386,48),Color("211e1a"))
	if preview.is_empty():
		_text(panel,398,278,"暂无可领奖励" if not s.tier else "已解锁轨道的达阶奖励均已领取",DIM,15)
		_text(panel,398,299,"30 阶免费称号  ·  %s" % rows[29].free.title,GOLD,14)
	else:
		_text(panel,398,278,"一键领取预览" + ("  ·  称号「%s」" % preview_title if preview_title else ""),GREEN,15)
		_text(panel,398,299,preview,PAPER,14)

func _draw_rows() -> void:
	if rows.size() != 30: return
	for i in 30:
		var y := i*ROW
		var reached: bool = i < GameApp.season_pass.tier
		list.draw_rect(Rect2(0,y,62,52),Color("49351b") if reached else Color("211e1a"))
		var current := i+1 == int(GameApp.season_pass.tier)
		var upcoming := i == int(GameApp.season_pass.tier)
		_text(list,18,y+(23 if current or upcoming else 33),"%02d" % (i+1),GOLD if reached or upcoming else DIM,19)
		if current or upcoming:
			list.draw_rect(Rect2(0,y,4,52),GREEN if current else GOLD)
			_text(list,11,y+43,"当前" if current else "下一阶",GREEN if current else GOLD,13)
		for j in 2:
			var cell: Dictionary = rows[i].free if j == 0 else rows[i].elite
			var x := 66+j*338
			var rect := Rect2(x,y,330,52)
			list.draw_rect(rect,Color("312619") if j else Color("231f1b"))
			list.draw_rect(rect,Color("bc904e") if cell.ready else Color("51412d"),false,1)
			_text(list,x+14,y+(22 if cell.has("title") else 32),_reward_text(cell),GOLD if j else PAPER)
			if cell.has("title"): _text(list,x+14,y+43,"称号 · "+cell.title,GOLD,14)
			if not reached and not j:
				var need := (i+1)*int(GameApp.season_pass.step)-int(GameApp.season_pass.xp)
				_text(list,x+132,y+32,"差 %d 经验" % need,DIM,14)
