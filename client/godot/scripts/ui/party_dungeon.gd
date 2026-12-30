extends Control
## Autoload overlay: the result survives the immediate transfer back to town.
const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const MU = preload("res://scripts/ui/mu_theme.gd")
const Affix = preload("res://scripts/ui/weekly_affix.gd")
var panel := Control.new()
var shade := ColorRect.new()
var primary := Button.new()
var close := Button.new()
var state: Dictionary = {}
var action := ""
var dismissed := -1
var result_timer := Timer.new()

func _ready() -> void:
	name = "PartyDungeon"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	shade.color = MU.PANEL_SHADE
	add_child(shade)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(panel)
	panel.draw.connect(_paint)
	for b in [primary, close]:
		panel.add_child(b)
		PanelSkin.chip(b, b == primary)
		b.add_theme_font_override("font", MU.body_font())
		b.add_theme_font_size_override("font_size", 17)
	primary.pressed.connect(func() -> void: GameApp.dungeon_action(action))
	close.text = "✕"
	MU.apply_close_button(close)
	close.pressed.connect(_dismiss)
	add_child(result_timer)
	result_timer.one_shot = true
	result_timer.timeout.connect(_dismiss)
	resized.connect(_fit)
	GameApp.dungeon_changed.connect(_update)
	hide()

func _dismiss() -> void:
	if state.get("phase") == "check":
		dismissed = int(state.check)
		if state.get("ready", false) or state.get("leader", false):
			GameApp.dungeon_action("decline")
	elif state.get("phase") == "result":
		GameApp.set_dungeon_state({})
	hide()

func reopen() -> void:
	dismissed = -1
	GameApp.dungeon_action("info")

func _fit() -> void:
	panel.position = ((size - panel.size) / 2).round()
	if not shade.visible:
		panel.position.y = 8

func _update(data: Dictionary) -> void:
	state = data
	var phase := str(data.get("phase", ""))
	result_timer.stop()
	visible = phase in ["lobby", "check", "run", "result"] and not (phase == "check" and int(data.check) == dismissed)
	if not visible: return
	shade.visible = phase in ["lobby", "check"]
	close.visible = phase != "run"
	primary.visible = phase != "result"
	primary.disabled = false
	if phase == "run":
		panel.size = Vector2(336, 58)
		primary.position = Vector2(258, 7)
		primary.size = Vector2(68, 44)
		primary.text = "退出"
		action = "leave"
	elif phase == "result":
		panel.size = Vector2(492, 62)
		result_timer.start(7)
	else:
		panel.size = Vector2(560, 352)
		primary.position = Vector2(312, 288)
		primary.size = Vector2(224, 44)
		var leader: bool = data.get("leader", false)
		var ready: bool = data.get("ready", false)
		var members: Array = data.get("members", [])
		var fee := int(data.get("fee", 0))
		var cost := "免费" if fee == 0 else "%d 金币" % fee
		if phase == "lobby":
			action = "open"
			primary.text = "发起集结" if leader else "等待队长集结"
			primary.disabled = not leader or members.size() < 2
		elif leader:
			action = "start"
			primary.text = "确认出发 · " + cost
			primary.disabled = not members.any(func(m): return m.get("ready", false))
		else:
			action = "decline" if ready else "confirm"
			primary.text = "取消确认" if ready else "确认参加 · " + cost
	close.position = Vector2(panel.size.x - 56, 7)
	_fit()
	panel.queue_redraw()

func _text(x: int, y: int, text: String, px: int, color: Color, width := -1, title := false) -> void:
	panel.draw_string(MU.title_font() if title else MU.body_font(), Vector2(x,y), text, HORIZONTAL_ALIGNMENT_LEFT, width, px, color)

func _paint() -> void:
	var rect := Rect2(Vector2.ZERO, panel.size)
	var secs := int(state.get("seconds", 0))
	var clock := "%02d:%02d" % [secs / 60, secs % 60]
	if not shade.visible:
		panel.draw_style_box(PanelSkin.frame(), rect)
		if state.get("phase") == "result":
			_text(20, 38, str(state.msg), 18, MU.GOLD_HI, 410, true)
		else:
			_text(15, 25, "第 %d / %d 波    ·    剩余 %d" % [state.wave, state.waves, state.remaining], 17, MU.GOLD_HI)
			_text(15, 47, clock, 16, MU.TEXT_WARN if secs <= 30 else MU.TEXT_MAIN)
			_text(80, 47, "观战 · 清波后复活" if state.dead else Affix.caption(state, true), 14, MU.TEXT_SUB)
		return
	PanelSkin.draw_window(panel, rect)
	MU.draw_gold_corners(panel, rect.grow(-4), 19)
	_text(24, 39, "组队副本", 26, MU.GOLD_HI, -1, true)
	_text(168, 37, "恶魔广场   /   %d 波试炼   /   %s" % [state.waves, clock], 16, MU.TEXT_SUB)
	Affix.draw_strip(panel, state, 57)
	var members: Array = state.get("members", [])
	for i in 5:
		var y := 91 + 32*i
		panel.draw_rect(Rect2(23, y, 514, 30), Color("372916") if i == 0 else Color("24201a"))
		if i >= members.size():
			_text(44, y+23, "—    空位", 15, MU.TEXT_MUTED)
			continue
		var m: Dictionary = members[i]
		var leader: bool = m.leader
		var ink := MU.GOLD_HI if leader else MU.TEXT_MAIN
		_text(42, y+23, "队长" if leader else "队员", 15, ink)
		_text(109, y+23, str(m.name), 17, ink, 181)
		_text(302, y+23, "Lv. %d" % m.level, 15, MU.TEXT_SUB)
		var status := "已确认" if m.ready else ("指挥中" if leader else "待确认")
		var tint := Color("9dd6ad") if m.ready else (MU.GOLD_HI if leader else MU.TEXT_SUB)
		panel.draw_circle(Vector2(439, y+17), 4, tint)
		_text(455, y+23, status, 15, tint)
	var hint := str(state.get("msg", ""))
	_text(25, 271, hint if hint else "至少 2 人出发，清波复活。击败首领后每人领取奖励。", 16, MU.TEXT_WARN if hint else MU.TEXT_SUB, 510)
	_text(25, 318, "今日免费剩余   %d 次" % state.free, 18, MU.GOLD_HI)
