extends Control

const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const MU = preload("res://scripts/ui/mu_theme.gd")
const DIM := Color("c3ab84")
const JADE := Color("8ddcb3")
var panel := Control.new()
var target := LineEdit.new()
var state: Dictionary = {}
var remove: Array[Button] = []
var invite: Button
var accept: Button
var decline: Button
var confirm := ""
var status := ""

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	z_index = 22
	var shade := ColorRect.new()
	shade.color = MU.PANEL_SHADE
	add_child(shade)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(panel)
	panel.size = Vector2(788, 364)
	panel.draw.connect(_paint)
	resized.connect(_fit)
	_fit()
	var close := _button("✕", 726, 7, 44)
	MU.apply_close_button(close)
	close.pressed.connect(queue_free)
	panel.add_child(target)
	target.position = Vector2(24, 282)
	target.size = Vector2(296, 44)
	target.placeholder_text = "输入在线角色名"
	target.add_theme_font_override("font", MU.body_font())
	target.add_theme_font_size_override("font_size", 17)
	target.add_theme_stylebox_override("normal", PanelSkin.face(false))
	target.max_length = 32
	invite = _button("发起邀请", 330, 282, 120, true)
	invite.pressed.connect(func(): GameApp.mentor_action("invite", target.text))
	accept = _button("接受", 278, 282, 82, true)
	decline = _button("婉拒", 368, 282, 82)
	accept.pressed.connect(func(): GameApp.mentor_action("accept", str(state.invite)))
	decline.pressed.connect(func(): GameApp.mentor_action("decline", str(state.invite)))
	for i in 3:
		var b := _button("解除", 368, 102 + i*58, 82)
		b.pressed.connect(_dissolve.bind(i))
		remove.append(b)
	GameApp.mentor_changed.connect(_update)
	_update({})
	GameApp.mentor_action("info")

func _fit() -> void:
	var k := minf(1.0, minf((size.x-8)/panel.size.x, (size.y-8)/panel.size.y))
	panel.scale = Vector2.ONE * k
	panel.position = ((size-panel.size*k)*0.5).round()

func _button(caption: String, x: int, y: int, w: int, active := false) -> Button:
	var b := Button.new()
	panel.add_child(b)
	PanelSkin.chip(b, active)
	b.add_theme_font_override("font", MU.body_font())
	b.add_theme_font_size_override("font_size", 17)
	b.text = caption
	b.position = Vector2(x,y)
	b.size = Vector2(w,44)
	return b

func _dissolve(i: int) -> void:
	var who := str(state.rows[i].name)
	if confirm == who:
		GameApp.mentor_action("dissolve", who)
		return
	confirm = who
	for b in remove: b.text = "解除"
	remove[i].text = "确认"
	status = "解除后双方 %d 小时内无法重结师徒" % int(state.rules.hours)
	panel.queue_redraw()

func _update(data: Dictionary) -> void:
	state = data
	status = str(data.get("msg", ""))
	confirm = ""
	var rows: Array = data.get("rows", [])
	for i in 3:
		remove[i].visible = i < rows.size()
		remove[i].text = "解除"
	var pending := str(data.get("invite", "")) != ""
	accept.visible = pending
	decline.visible = pending
	target.visible = not pending
	invite.visible = not pending
	panel.queue_redraw()

func _text(x: int, y: int, s: String, px := 16, color := Color("f5e6cc"), width := -1) -> void:
	panel.draw_string(MU.title_font() if px >= 22 else MU.body_font(), Vector2(x,y), s, HORIZONTAL_ALIGNMENT_LEFT, width, px, color)

func _paint() -> void:
	var rect := Rect2(Vector2.ZERO, panel.size)
	PanelSkin.draw_window(panel, rect)
	MU.draw_gold_corners(panel, rect.grow(-4), 20)
	_text(24, 39, "师徒堂", 26, MU.GOLD_HI)
	_text(156, 37, "师徒值   %d" % int(state.get("points",0)), 18, MU.TEXT_GOLD)
	_text(306, 37, str(state.get("title", "")), 17, JADE)
	var cfg: Dictionary = state.get("rules", {})
	if cfg.is_empty():
		_text(26, 110, status if status else "等待服务器同步…")
		return
	_text(490, 36, "同图组队 · 徒弟经验 +%d%%" % int(cfg.bonus), 16, JADE)
	panel.draw_rect(Rect2(469, 72, 1, 270), Color("664c2c"))
	var rows: Array = state.rows
	var pupil: bool = not rows.is_empty() and rows[0].role == "师父"
	_text(26, 86, "我的师父" if pupil else "门下弟子    %d / %d" % [rows.size(), int(cfg.capacity)], 18, MU.TEXT_GOLD)
	_text(269, 85, "我的修行" if pupil else "出师进度", 15, DIM)
	if rows.is_empty():
		_text(46, 161, "尚未结为师徒", 20, MU.TEXT_GOLD)
		_text(46, 198, "输入角色名，邀请好友拜师或收徒。", 16, DIM)
	for i in rows.size():
		var r: Dictionary = rows[i]
		var y: int = 100 + i*58
		panel.draw_style_box(PanelSkin.face(false), Rect2(24,y,336,49))
		panel.draw_circle(Vector2(40,y+24), 4, JADE if r.online else DIM)
		_text(52,y+30,str(r.name),17,MU.TEXT_MAIN,116)
		_text(173,y+30,"在线" if r.online else "离线",15,JADE if r.online else DIM)
		_text(213,y+30,"Lv.%d" % int(r.level),15,DIM)
		var lv := int(state.level if pupil else r.level)
		_text(283,y+22,"%d / 100" % lv,14,MU.TEXT_GOLD)
		panel.draw_rect(Rect2(280,y+31,68,4),Color("100e0c"))
		panel.draw_rect(Rect2(280,y+31,0.68*mini(100,lv),4),MU.GOLD_HI)
	if accept.visible: _text(24,311,"邀请来自  " + str(state.invite),17,MU.TEXT_GOLD,245)
	var hint := "师父 ≥ %d  ·  徒弟 < %d  ·  等级差 ≥ %d" % [int(cfg.min),int(cfg.below),int(cfg.gap)]
	if int(state.cooldown)>0: hint = "解除冷却剩余 %d 分钟" % ceili(float(state.cooldown)/60)
	_text(26,348,status if status else hint,15,DIM,430)
	_text(490,86,"双人奖励",18,MU.TEXT_GOLD)
	_text(675,85,"邮件发放",15,DIM)
	for i in cfg.rewards.size():
		var r: Dictionary = cfg.rewards[i]
		var y: int = 100 + 58*i
		panel.draw_style_box(PanelSkin.face(false),Rect2(488,y,276,49))
		var done := int(state.paid)>=int(r.level)
		_text(500,y+30,"Lv.%d" % int(r.level),17,JADE if done else MU.GOLD_HI)
		_text(570,y+30,"%d万金币  ·  祝福宝石 ×%d" % [int(r.gold)/10000,int(r.gems)],15)
	_text(490,289,"百级出师  ·  解锁专属称号",17,MU.TEXT_GOLD)
	_text(490,317,"师  一代名师     /     徒  青出于蓝",16,DIM)
	_text(490,346,"每级 +%d 师徒值  ·  活跃度等额计入" % int(cfg.points),14,DIM)
