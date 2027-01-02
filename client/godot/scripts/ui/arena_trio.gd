extends Control

const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const MU = preload("res://scripts/ui/mu_theme.gd")
const BLUE := Color("83e3d7")
const RED := Color("ff9484")
var data := {}
var picks: Array[int] = []
var ban := 0
var focus := 0
var slots: Array[Button] = []
var portraits := {}
var action: Button
var reset: Button
var frame := 0
var elapsed := 0.0
var waiting := false

func _ready() -> void:
	get_parent().panel.hide()
	size = Vector2(788, 374)
	set_anchors_preset(PRESET_CENTER)
	position = (get_parent().size - size) / 2
	var back := _button("返回挑战", 654, 10, 114)
	back.pressed.connect(func() -> void:
		get_parent().panel.show()
		queue_free())
	for i in 8:
		var b := _button("", 18 + (i%4)*148, 83 if i < 4 else 199, 142)
		b.size.y = 80
		b.pressed.connect(_choose.bind(i))
		slots.append(b)
		b.draw.connect(_card.bind(b))
	reset = _button("重选", 456, 312, 80)
	reset.pressed.connect(_clear)
	action = _button("匹配", 544, 312, 224)
	action.pressed.connect(_submit)
	GameApp.arena_trio_changed.connect(_receive)
	_receive({"msg":"请连接服务器"})
	if not GameApp.offline and GameApp.client.is_open():
		_submit()

func _button(title: String, x: int, y: int, width: int) -> Button:
	var b := Button.new()
	add_child(b)
	PanelSkin.chip(b, true)
	b.text = title
	b.position = Vector2(x,y)
	b.size = Vector2(width,44)
	b.add_theme_font_override("font", MU.body_font())
	b.add_theme_font_size_override("font_size", 17)
	return b

func _receive(payload: Dictionary) -> void:
	data = payload
	waiting = false
	frame = 0
	elapsed = 0
	_clear()

func _clear() -> void:
	ban = 0
	focus = 0
	picks.clear()
	_refresh()

func _choose(i: int) -> void:
	var n := i%4 + 1
	if i < 4:
		if i == int(data.offer.block):
			return
		if picks.has(n):
			picks.erase(n)
		elif picks.size() < 2:
			picks.append(n)
	elif ban == 0:
		ban = n
	elif ban == n:
		ban = 0
		focus = 0
	else:
		focus = n
	_refresh()

func _submit() -> void:
	if waiting:
		return
	if GameApp.offline or not GameApp.client.is_open():
		GameApp.toast.emit("请连接服务器")
		return
	waiting = true
	_refresh()
	if data.has("offer"):
		GameApp.client.send_cmd(Proto.C2S_ARENA, _request())
	else:
		GameApp.arena_action("trio")

func _request() -> Dictionary:
	return {"action":"trioFight", "revision":data.revision, "month":data.month, "ban":ban, "picks":picks.duplicate(), "focus":focus}

func _refresh() -> void:
	var draft := data.has("offer")
	reset.visible = draft
	reset.disabled = waiting
	action.text = "出战   3 vs 3" if draft else "下一场" if data.has("battle") else "重新匹配"
	action.disabled = waiting or (draft and (picks.size() != 2 or not focus))
	if int(data.get("used",0)) >= int(data.get("daily",5)):
		action.disabled = true
		action.text = "今日已完赛"
	for i in 8:
		var b := slots[i]
		b.visible = draft
		if not draft:
			continue
		var n := i%4+1
		var blocked := i == int(data.offer.block)
		var status := "敌方禁用" if blocked else ("已上阵" if picks.has(n) else "选队友")
		if i >= 4:
			status = "已禁用" if n == ban else "集火" if n == focus else "选目标" if ban else "禁用"
		b.disabled = blocked or waiting
		PanelSkin.chip(b, status in ["已上阵","集火"], status == "已禁用")

		b.queue_redraw()
	queue_redraw()

# Hold references across render frames; draw_texture_rect only queues the RID.
func _portrait(u: Dictionary) -> Texture2D:
	var id := int(u["class"])
	if not portraits.has(id):
		var path := ClassVisuals.portrait(id)
		portraits[id] = load(path) if ResourceLoader.exists(path) else null
	return portraits[id]

func _card(b: Button) -> void:
	if not data.has("offer"):
		return
	var i := slots.find(b)
	var n := i%4+1
	var u: Dictionary = data.offer.allies[i] if i < 4 else data.offer.enemies[i-4]
	var blocked := i == int(data.offer.block)
	var status := "敌禁" if blocked else ("上阵" if picks.has(n) else "候选")
	if i >= 4:
		status = "禁用" if n == ban else "集火" if n == focus else ""
	var ink := MU.TEXT_SUB if blocked or status == "禁用" else MU.TEXT_MAIN
	var accent := BLUE if i < 4 else RED
	var face := _portrait(u)
	if face:
		b.draw_texture_rect(face, Rect2(7,9,42,42), false, Color(1,1,1,0.4 if ink == MU.TEXT_SUB else 1.0))
	b.draw_string(MU.body_font(),Vector2(54,26),str(u.name).left(5),HORIZONTAL_ALIGNMENT_LEFT,84,16,ink)
	b.draw_string(MU.body_font(),Vector2(54,47),"战 %d" % int(u.power),HORIZONTAL_ALIGNMENT_LEFT,84,15,ink)
	b.draw_string(MU.body_font(),Vector2(8,69),_role(u),HORIZONTAL_ALIGNMENT_LEFT,84,15,ink)
	b.draw_string(MU.body_font(),Vector2(91,69),status,HORIZONTAL_ALIGNMENT_CENTER,46,16,accent)
	if status in ["上阵","集火","禁用"]:
		b.draw_rect(Rect2(Vector2.ONE,b.size-Vector2.ONE*2),accent,false,2)

func _role(u: Dictionary) -> String:
	match int(u["class"]):
		1,4: return "剑 · 减伤"
		2,5: return "法 · 溅射"
		3,6: return "弓 · 爆发"
	return "战 · 强攻"

func _process(delta: float) -> void:
	if data.has("battle") and frame+1 < data.battle.frames.size():
		elapsed += delta
		if elapsed >= 0.52:
			frame += 1
			elapsed = 0
			queue_redraw()

func _text(x: int,y: int,title: String,px: int,ink: Color,width := -1) -> void:
	draw_string(MU.title_font() if px >= 21 else MU.body_font(), Vector2(x,y), title, HORIZONTAL_ALIGNMENT_LEFT,width,px,ink)

func _draw() -> void:
	PanelSkin.draw_window(self, Rect2(Vector2.ZERO,size))
	MU.draw_gold_corners(self, Rect2(Vector2.ZERO,size).grow(-4),20)
	_text(21,40,"战队竞技  3v3",24,MU.GOLD_HI)
	if data.has("month"):
		_text(203,38,"%s    积分 %d    最高 %d    今日 %d / %d" % [data.month,data.points,data.peak,data.used,data.daily],18,MU.TEXT_MAIN)
		draw_style_box(PanelSkin.face(false),Rect2(618,62,150,222))
		_text(631,89,"赛季最高段位",18,MU.GOLD_HI)
		for i in data.tiers.size():
			var t: Dictionary = data.tiers[i]
			var tint := BLUE if data.peak >= t.at else MU.TEXT_SUB
			_text(630,115+39*i,"%s  %d 分" % [t.name,t.at],16,tint)
			_text(630,133+39*i,"%d 金币" % t.gold,15,MU.GOLD_HI)
		_text(629,272,"月末寄最高档",16,MU.TEXT_MAIN)
	if data.has("offer"):
		var u: Dictionary = data.offer.captain
		_text(22,74,"我方   %s  ·  %s  战 %d     /     再选两人   %d/2" % [str(u.name).left(7),_role(u),u.power,picks.size()],17,BLUE)
		_text(22,190,"敌方   先禁用一人，再指定集火目标    /    再点禁用位可撤销",17,RED)
		_text(22,302,"剑减伤 25%   ·   法溅射 25%   ·   弓每三轮双倍伤害",15,MU.TEXT_SUB)
	elif data.has("battle"):
		_battle(data.battle)
	else:
		_text(135,176,"等待战队匹配" if waiting else str(data.get("msg","")),21,MU.GOLD_HI)
	_text(22,340,"正在匹配…" if waiting else str(data.get("msg","镜像战   胜 +10   负 −4   ·   每日零点刷新")),17,MU.TEXT_MAIN,426)

func _battle(b: Dictionary) -> void:
	var done: bool = frame == b.frames.size()-1
	_text(22,76,"我方战队",18,BLUE)
	_text(347,76,"敌方战队",18,RED)
	for i in 6:
		var x := 22 if i<3 else 347
		var y := 88 + (i%3)*64
		var u: Dictionary = b.units[i]
		var hp := int(b.frames[frame][i])
		var face := _portrait(u)
		if face:
			draw_texture_rect(face,Rect2(x,y,48,48),false,Color.WHITE if hp else Color.DIM_GRAY)
		_text(x+56,y+20,str(u.name).left(7),17,MU.TEXT_MAIN)
		_text(x+193,y+20,str(hp) if hp else "阵亡",16,MU.TEXT_SUB)
		draw_rect(Rect2(x+56,y+30,191,9),Color("161721"))
		draw_rect(Rect2(x+56,y+30,191.0*hp/b.frames[0][i],9),BLUE if i<3 else RED)
	_text(281,176,"VS",24,MU.GOLD_HI)
	var result := ("胜利" if b.win else "战败") + "   积分 %+d" % int(b.delta)
	_text(186,296,"第 %d 轮   ·   %s" % [frame,result if done else "交锋中"],20,MU.GOLD_HI)
