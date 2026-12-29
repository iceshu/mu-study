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
var claims: Array[Button] = []
var rows: Array = []
var season := 0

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
	var close := _button(panel, 734, 6, 44)
	MuTheme.apply_close_button(close)
	close.text = "✕"
	close.pressed.connect(queue_free)
	unlock = _button(panel, 402, 312, 234)
	unlock.pressed.connect(GameApp.pass_action.bind("unlock"))
	collect = _button(panel, 646, 312, 126)
	collect.text = "一键领取"
	collect.pressed.connect(GameApp.pass_action.bind("all"))
	panel.add_child(scroll)
	scroll.position = Vector2(18,88)
	scroll.size = Vector2(756,ROW*4)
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

func _refresh() -> void:
	var s := GameApp.season_pass
	rows = s.get("rows", [])
	scroll.visible = rows.size() == 30
	unlock.visible = scroll.visible
	collect.visible = scroll.visible
	panel.queue_redraw()
	list.queue_redraw()
	if not scroll.visible: return
	unlock.disabled = s.elite
	unlock.text = "精英已解锁" if s.elite else "解锁精英  ·  %d 金币" % s.cost
	collect.disabled = not s.claimable
	PanelSkin.chip(collect, s.claimable)
	var first := mini(29, int(s.tier))
	for i in rows.size():
		for j in 2:
			var cell: Dictionary = rows[i].free if j == 0 else rows[i].elite
			var b := claims[2*i+j]
			PanelSkin.chip(b, cell.ready)
			b.disabled = not cell.ready
			b.text = "已领取" if cell.claimed else ("领取" if cell.ready else ("未解锁" if j and not s.elite else "未达成"))
			if cell.claimed: b.add_theme_color_override("font_disabled_color", GREEN)
			if cell.ready: first = mini(first,i)
	if season != int(s.season):
		season = int(s.season)
		scroll.set_deferred("scroll_vertical", maxi(0,first-1)*ROW)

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
	_text(panel,156,34,"S%d   ·   %s 零点结束" % [s.season,s.end],DIM,15)
	_text(panel,408,35,"%d / 30 阶" % s.tier,GOLD,18)
	var progress := int(s.xp)%int(s.step) if s.tier < 30 else int(s.step)
	panel.draw_rect(Rect2(512,24,122,8),Color("514432"))
	panel.draw_rect(Rect2(512,24,122.0*progress/s.step,8),GOLD)
	_text(panel,646,34,"%d / %d" % [progress,s.step],PAPER,14)
	_text(panel,30,77,"阶位",DIM)
	_text(panel,111,77,"免费奖励",PAPER,17)
	_text(panel,447,77,"精英奖励",GOLD,17)
	_text(panel,549,77,"赛季结束后未领奖励补发至邮箱",DIM,14)
	_text(panel,23,331,"每日活跃、万魔塔、竞技场、组队副本及活动获取经验",DIM,14)
	_text(panel,23,352,"解锁可补领本季精英奖励   ·   30 阶免费专属称号",GOLD,14)

func _draw_rows() -> void:
	if rows.size() != 30: return
	for i in 30:
		var y := i*ROW
		var reached: bool = i < GameApp.season_pass.tier
		list.draw_rect(Rect2(0,y,62,52),Color("49351b") if reached else Color("211e1a"))
		_text(list,18,y+33,"%02d" % (i+1),GOLD if reached else DIM,19)
		for j in 2:
			var cell: Dictionary = rows[i].free if j == 0 else rows[i].elite
			var x := 66+j*338
			var rect := Rect2(x,y,330,52)
			list.draw_rect(rect,Color("312619") if j else Color("231f1b"))
			list.draw_rect(rect,Color("bc904e") if cell.ready else Color("51412d"),false,1)
			var parts := PackedStringArray()
			for key in REWARDS:
				if cell.has(key): parts.append("%s ×%d" % [REWARDS[key],cell[key]])
			_text(list,x+22,y+(22 if cell.has("title") else 32),"  ".join(parts),GOLD if j else PAPER)
			if cell.has("title"): _text(list,x+22,y+43,"称号 · "+cell.title,GOLD,14)
