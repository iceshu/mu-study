extends Control

const PanelSkin =  preload("res://scripts/ui/hud_panel_style.gd")
const MU = preload("res://scripts/ui/mu_theme.gd")
const ACCENTS := [Color("74e1d2"), Color("ff8876")]
var matches: Array = []
var index := 0
var previous: Button
var next: Button
var elapsed := 0.0

func _ready() -> void:
	get_parent().panel.hide()
	size = Vector2(720, 354)
	set_anchors_preset(PRESET_CENTER)
	position = (get_parent().size - size) / 2
	previous = _button("上一场", 22, 292, 104)
	next = _button("下一场", 594, 292, 104)
	previous.pressed.connect(_change.bind(-1))
	next.pressed.connect(_change.bind(1))
	var back := _button("返回挑战", 570, 10, 126)
	back.pressed.connect(func() -> void:
		get_parent().panel.show()
		queue_free())
	GameApp.arena_broadcasts.connect(_receive)
	_receive([])
	_poll()

func _button(title: String, x: int, y: int, width: int) -> Button:
	var b := Button.new()
	add_child(b)
	PanelSkin.chip(b, false)
	b.text = title
	b.position = Vector2(x, y)
	b.size = Vector2(width, 44)
	b.add_theme_font_override("font", MU.body_font())
	b.add_theme_font_size_override("font_size", 18)
	return b

func _process(delta: float) -> void:
	elapsed += delta
	if elapsed >= 0.5:
		elapsed = 0
		_poll()

func _poll() -> void:
	if not GameApp.offline and GameApp.client.is_open():
		GameApp.arena_action("watch")

func _receive(rows: Array) -> void:
	var current := int(matches[index].id) if matches else -1
	matches = rows
	index = 0
	for i in rows.size():
		if int(rows[i].id) == current:
			index = i
	previous.visible = rows.size() > 1
	next.visible = previous.visible
	queue_redraw()

func _change(step: int) -> void:
	if matches:
		index = posmod(index + step, matches.size())
		queue_redraw()

func _text(cx: int, y: int, width: int, title: String, px: int, tint: Color) -> void:
	draw_string(MU.title_font() if px >= 22 else MU.body_font(), Vector2(cx-width/2,y), title, HORIZONTAL_ALIGNMENT_CENTER, width, px, tint)

func _draw() -> void:
	PanelSkin.draw_window(self, Rect2(Vector2.ZERO,size))
	MU.draw_gold_corners(self, Rect2(Vector2.ZERO,size).grow(-4), 20)
	_text(90, 41, 142, "竞技场观战", 24, MU.GOLD_HI)
	_text(360, 39, 300, "三局两胜   /   实时战况", 18, MU.TEXT_MAIN)
	if matches.is_empty():
		_text(360, 185, 600, "暂无进行中的挑战 · 等待开赛", 22, MU.TEXT_SUB)
		return
	var v: Dictionary = matches[index]
	var ended: bool = v.result in ["胜利", "失败"]
	var round_no := mini(3, 1 + int(v.score[0]) + int(v.score[1]))
	_text(360, 110, 148, "终场" if ended else "第 %d 局" % round_no, 18, MU.TEXT_SUB)
	_text(360, 169, 152, "%d : %d" % v.score, 42, MU.GOLD_HI)
	var clock := "%d 秒" % int(v.seconds)
	_text(360, 216, 150, ("准备 " if v.result else "") + clock if not ended else ("挑战方胜" if v.result == "胜利" else "镜像胜"), 19, MU.TEXT_MAIN)
	for i in 2:
		var x := 22 + 416*i
		var accent: Color = ACCENTS[i]
		draw_style_box(PanelSkin.face(false), Rect2(x,64,260,213))
		_text(x+130, 92, 230, ("挑战方" if i == 0 else "防守镜像") + "   /   " + ServerRules.class_name_of(int(v.classes[i])), 16, accent)
		var path := ClassVisuals.portrait(int(v.classes[i]))
		if ResourceLoader.exists(path):
			draw_texture_rect(load(path), Rect2(x+88,100,84,84), false)
		_text(x+130, 209, 232, str(v.names[i]).left(10), 22, MU.TEXT_MAIN)
		var ratio := clampf(float(v.hp[i])/maxf(1,float(v.maxHp[i])),0,1)
		draw_rect(Rect2(x+18,223,224,10),Color("100f16"))
		draw_rect(Rect2(x+18,223,224*ratio,10),accent)
		_text(x+130, 259, 230, "%d / %d" % [v.hp[i],v.maxHp[i]], 17, accent)
	_text(360, 321, 440, "赛场 %d / %d    ·    观战不消耗挑战次数" % [index+1,matches.size()], 17, MU.TEXT_SUB)
