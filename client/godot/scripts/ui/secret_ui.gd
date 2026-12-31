extends Control

const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const MU = preload("res://scripts/ui/mu_theme.gd")
const SeasonBoard = preload("res://scripts/ui/countseason_ui.gd")
const Affix = preload("res://scripts/ui/weekly_affix.gd")
var banner := false
var panel: Control
var primary: Button
var cards: Array[Button] = []
var selected := 1
var state := {}

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	z_index = 13 if banner else 22
	mouse_filter = MOUSE_FILTER_IGNORE if banner else MOUSE_FILTER_STOP
	if not banner:
		name = "SecretUI"
		var shade := ColorRect.new()
		shade.color = MU.PANEL_SHADE
		shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		add_child(shade)
	panel = Control.new()
	add_child(panel)
	panel.size = Vector2(324, 56) if banner else Vector2(612, 366)
	panel.draw.connect(_paint)
	if banner:
		primary = _button(Rect2(246,6,70,44), "退出")
		primary.pressed.connect(GameApp.secret_action.bind("leave", 0))
	else:
		var close := _button(Rect2(556,7,44,44), "✕")
		MU.apply_close_button(close)
		close.pressed.connect(queue_free)
		for i in 3:
			var b := _button(Rect2(22+i*192,66,184,147), "")
			b.flat = true
			b.pressed.connect(_select.bind(i+1))
			cards.append(b)
		var season := _button(Rect2(267,297,104,48), "赛季榜")
		season.name = "RealmSeason"
		season.pressed.connect(_open_season)
		primary = _button(Rect2(383,297,207,48), "开启秘境  ·  钥匙 × 1")
		primary.pressed.connect(func() -> void: GameApp.secret_action("enter", selected))
		GameApp.secret_action("info")
	resized.connect(_fit)
	_fit()
	GameApp.secret_changed.connect(_update)
	_update(GameApp.secret_state)

func _open_season() -> void:
	var board := SeasonBoard.new()
	board.kind = SeasonBoard.Kind.REALM
	panel.hide()
	board.tree_exited.connect(panel.show)
	add_child(board)

func _fit() -> void:
	panel.position = ((size-panel.size)*0.5).round()
	if banner:
		panel.position.y = 6

func _button(rect: Rect2, caption: String) -> Button:
	var b := Button.new()
	panel.add_child(b)
	PanelSkin.chip(b, true)
	b.text = caption
	b.add_theme_font_override("font", MU.body_font())
	b.add_theme_font_size_override("font_size", 17)
	b.position = rect.position
	b.size = rect.size
	return b

func _select(level: int) -> void:
	selected = level
	panel.queue_redraw()

func _update(data: Dictionary) -> void:
	state = data
	var active := int(data.get("tier", 0)) > 0
	if banner:
		visible = active
	elif active:
		queue_free()
	else:
		primary.disabled = int(data.get("keys",0)) < 1 or not data.get("tiers") is Array
	panel.queue_redraw()

func _text(x: int, y: int, s: String, px: int, color: Color, title := false) -> void:
	panel.draw_string(MU.title_font() if title else MU.body_font(), Vector2(x,y), s, HORIZONTAL_ALIGNMENT_LEFT,-1,px,color)

func _paint() -> void:
	var rect := Rect2(Vector2.ZERO, panel.size)
	var seconds := int(state.get("seconds", 0))
	if banner:
		panel.draw_style_box(PanelSkin.frame(), rect)
		var left := int(state.get("left",0))
		_text(12,24,"秘境 %d 层 · %s" % [state.tier, "剩余 %d" % left if left else "通关"],16,MU.GOLD_HI,true)
		_text(12,45,Affix.caption(state,true),14,MU.TEXT_MAIN)
		_text(181,36,"%02d:%02d" % [seconds/60,seconds%60],21,MU.GOLD_HI)
		return
	PanelSkin.draw_window(panel, rect)
	MU.draw_gold_corners(panel,rect.grow(-4),20)
	_text(24,42,"秘境钥匙",27,MU.GOLD_HI,true)
	_text(163,40,"单人挑战   /   限时 %d 秒" % seconds,16,MU.TEXT_SUB)
	_text(404,40,"本周最高   %d 层" % int(state.get("best",0)),17,MU.GOLD_HI)
	if not state.get("tiers") is Array or state.tiers.size() != 3:
		_text(220,170,"等待秘境信息…",18,MU.TEXT_SUB)
		return
	for i in 3:
		var t: Dictionary = state.tiers[i]
		var box := cards[i].get_rect()
		var x := int(box.position.x)
		var chosen := i+1 == selected
		var ink := MU.GOLD_HI if chosen else MU.GOLD_DIM
		panel.draw_rect(box,Color("402819") if chosen else Color("17151a"))
		panel.draw_rect(box,ink,false,2 if chosen else 1)
		var p := box.position + Vector2(35,34)
		panel.draw_polyline(PackedVector2Array([p+Vector2.UP*22,p+Vector2.RIGHT*18,p+Vector2.DOWN*22,p+Vector2.LEFT*18,p+Vector2.UP*22]),ink,2,true)
		_text(x+29,108,str(i+1),20,MU.GOLD_HI,true)
		_text(x+69,109,str(t.name),24,MU.GOLD_HI,true)
		_text(x+18,146,"生命 +%d%%" % int(t.hp),16,MU.TEXT_MAIN)
		_text(x+18,171,"攻击 +%d%%" % int(t.attack),16,MU.TEXT_MAIN)
		_text(x+18,196,"通关收益 +%d%%" % int(t.loot),16,MU.GOLD_HI)
	var tier: Dictionary = state.tiers[selected-1]
	var mult := 100 + int(tier.loot)
	Affix.draw_strip(panel, state, 254)
	var bonus := 100 + int(state.get("affix", {}).get("reward", 0))
	_text(23,242,"击败 %d 只魔物    /    金币 %d    ·    经验 %d    ·    祝福宝石 × %d" % [int(state.count),int(state.gold)*mult/100*bonus/100,int(state.exp)*mult/100*bonus/100,int(tier.gems)],17,MU.TEXT_MAIN)
	_text(24,316,"钥匙 × %d   ·   野外击杀掉落" % int(state.get("keys",0)),17,MU.GOLD_HI)
	_text(24,341,"死亡、超时或退出不返还钥匙",15,MU.TEXT_SUB)
