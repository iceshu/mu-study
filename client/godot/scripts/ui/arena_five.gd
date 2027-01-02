extends Control

const MU = preload("res://scripts/ui/mu_theme.gd")
const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const BLUE := Color("80e5ee")
const RED := Color("ff9988")
const FORMS := ["强攻", "坚守", "绕后"]
var data := {}
var formation := 1
var watching := false
var selected := 0
var pending := false
var elapsed := 0.0
var poll := 0.0
var controls: Array[Button] = []
var portraits := {}

func _ready() -> void:
	get_parent().panel.hide()
	size = Vector2(804, 374)
	set_anchors_preset(PRESET_CENTER)
	position = (get_parent().size-size)/2
	GameApp.arena_five_changed.connect(_receive)
	_refresh()
	_request("five")

func _request(action: String, side := 0) -> void:
	if pending or GameApp.offline or not GameApp.client.is_open():
		return
	pending = true
	poll = 0
	GameApp.client.send_cmd(Proto.C2S_ARENA, {"action":action, "target":selected, "focus":side, "month":data.get("month",""), "revision":int(data.get("revision",0)), "fee":int(data.get("stake",0))})

func _receive(payload: Dictionary) -> void:
	var old := _current()
	pending = false
	data = payload
	poll = 0
	var m := _current()
	if m and (old.is_empty() or m.id != old.id or m.winner != old.winner):
		elapsed = 0
	_refresh()

func _current() -> Dictionary:
	var matches: Array = data.get("matches",[]) if data.get("matches") else []
	for m in matches:
		if int(m.id) == selected:
			return m
	if matches:
		selected = int(matches[0].id)
		return matches[0]
	return {}

func _move(step: int) -> void:
	var idx: int = data.matches.find(_current())
	selected = int(data.matches[posmod(idx+step,data.matches.size())].id)
	elapsed = 0
	_refresh()

func _button(label: String,x: int,y: int,width: int,fn: Callable,lit := false) -> Button:
	var b := Button.new()
	add_child(b)
	controls.append(b)
	PanelSkin.chip(b,lit)
	b.add_theme_font_override("font", MU.body_font())
	b.add_theme_font_size_override("font_size",17)
	b.text = label
	b.position = Vector2(x,y)
	b.size = Vector2(width,44)
	b.pressed.connect(fn)
	return b

func _refresh() -> void:
	for b in controls:
		b.hide()
		b.queue_free()
	controls.clear()
	queue_redraw()
	_button("返回",708,10,76,func():
		get_parent().panel.show()
		queue_free())
	_button("排位榜" if watching else "观战竞猜",578,10,120,func():
		watching = not watching
		elapsed = 0
		_refresh(),true)
	if not data.get("month") or data.get("matches") == null:
		_button("刷新",333,214,138,_request.bind("five"))
		return
	if not watching:
		for i in 3:
			_button(("◆ " if formation == i+1 else "")+FORMS[i],32+111*i,152,104,func():
				formation = i+1
				_refresh(),formation == i+1)
		var busy := false
		for m in data.matches:
			if m.mine and not m.winner:
				busy = true
				selected = int(m.id)
		_button("等待封盘" if busy else "发起排位  ·  5v5",32,253,325,_request.bind("fiveStart",formation),true).disabled = busy or data.used >= data.daily
		return
	var m := _current()
	if not m:
		return
	_button("上一场",20,307,92,_move.bind(-1)).disabled = data.matches.size()<2
	_button("下一场",692,307,92,_move.bind(1)).disabled = data.matches.size()<2
	if m.winner:
		_button("重播",350,307,104,func(): elapsed = 0)
	elif not m.mine and not m.ticket:
		for i in 2:
			_button(("押蓝方" if i==0 else "押红方")+"  %d 金" % data.stake,218+190*i,307,178,_request.bind("fiveBet",i+1),true).disabled = data.gold < data.stake or m.seconds <= 0

func _process(delta: float) -> void:
	elapsed += delta
	poll += delta
	if pending and poll > 8:
		pending = false
	if poll >= 4 and not pending:
		poll = 0
		_request("five")
	if watching:
		queue_redraw()

func _txt(x:int,y:int,s:String,px:=17,c:=MU.TEXT_MAIN,width:=-1) -> void:
	draw_string(MU.title_font() if px>=22 else MU.body_font(),Vector2(x,y),s,HORIZONTAL_ALIGNMENT_LEFT,width,px,c)

func _draw() -> void:
	draw_style_box(PanelSkin.frame(),Rect2(Vector2.ZERO,size))
	MU.draw_gold_corners(self,Rect2(Vector2.ZERO,size).grow(-4),22)
	_txt(24,41,"五军排位   5v5",24,MU.GOLD_HI)
	if not data.get("month") or data.get("matches") == null:
		_txt(310,180,data.get("msg","正在匹配…" if pending else "请连接服务器"),20)
		return
	_txt(221,39,"%s    %d 分    %d 胜    %s" % [data.month,data.points,data.wins,data.title],17,BLUE)
	if watching:
		_watch(_current())
	else:
		_lobby()

func _lobby() -> void:
	draw_rect(Rect2(20,68,350,238),Color("122535"))
	_txt(32,97,"镜像战     今日 %d / %d     胜 +20   负 −8" % [data.used,data.daily],18,MU.GOLD_HI)
	_txt(32,132,"选择阵型   /   30 秒封盘后可看战报")
	_txt(32,220,["优先残血，克制绕后","偶数轮反击增强，克制强攻","优先敌方最强，克制坚守"][formation-1],17,BLUE)
	_txt(393,91,"本月前五",21,MU.GOLD_HI)
	_txt(570,90,"上季称号  ·  "+data.previous,17,MU.TEXT_SUB)
	for i in 5:
		var y := 102+i*36
		draw_rect(Rect2(390,y,390,33),Color("192933") if i%2==0 else Color("121f2c"))
		_txt(402,y+23,"0%d" % (i+1),17,MU.GOLD_HI)
		if i < data.top.size():
			var r: Dictionary = data.top[i]
			_txt(445,y+23,str(r.name).left(7),17)
			_txt(588,y+23,r.title,16,BLUE)
			_txt(698,y+23,"%d 分" % r.points)
		else:
			_txt(445,y+23,"虚位以待",16,MU.TEXT_SUB)
	_txt(390,302,"1 胜 先锋骑士    10 胜 破阵统帅    30 胜 五军战神",15,MU.TEXT_SUB)
	_txt(31,345,data.get("msg","观战竞猜   /   %d 场可看，命中双倍金币寄往邮箱" % data.matches.size()),18,MU.GOLD_HI)

func _watch(m:Dictionary) -> void:
	if not m:
		_txt(230,194,"暂无比赛   ·   发起排位，邀请他人观战",20,MU.GOLD_HI)
		return
	var frames: Array = m.battle.get("frames",[])
	var turn := mini(int(elapsed*2.5),frames.size()-1)
	var done := turn>=0 and turn==frames.size()-1
	_txt(23,83,"蓝方   /   "+str(m.name).left(8),18,BLUE)
	_txt(611,83,"红方   /   守擂军",18,RED)
	var status := "封盘 %d 秒" % maxi(0,int(m.seconds)-int(poll)) if turn<0 else "第 %d 轮" % turn
	if done:
		status = ("蓝方胜" if m.winner==1 else "红方胜")+"  %+d 分" % m.delta
	_txt(289,83,"#%d    %s" % [m.id,status],18,MU.GOLD_HI)
	for i in 10:
		var u: Dictionary = m.battle.units[i]
		var x := 22 if i<5 else 417
		var y := 92+37*(i%5)
		var ink := BLUE if i<5 else RED
		draw_rect(Rect2(x,y,365,35),Color("122939") if i<5 else Color("37202c"))
		var id := int(u["class"])
		if not portraits.has(id):
			var path := ClassVisuals.portrait(id)
			portraits[id] = load(path) if ResourceLoader.exists(path) else null
		if portraits[id]:
			draw_texture_rect(portraits[id],Rect2(x+4,y+1,33,33),false)
		_txt(x+46,y+23,str(u.name).left(6),16)
		_txt(x+155,y+23,"战 %d" % u.power,15,ink)
		var ratio: float = 1.0 if turn<0 else float(frames[turn][i])/frames[0][i]
		draw_rect(Rect2(x+251,y+14,102,8),Color("090e17"))
		draw_rect(Rect2(x+251,y+14,102*ratio,8),ink)
	var tip: String = "余额 %d 金   ·   每场限押一次，命中双倍邮件返还" % data.gold
	if m.mine:
		tip = "本人参赛 · 仅供观战"
	elif m.ticket:
		tip = "已押"+("蓝方" if m.ticket==1 else "红方")+(" · 命中，双倍已寄出" if m.ticket==m.winner else (" · 未命中" if done else ""))
	elif m.winner:
		tip = "竞猜已封盘"
	_txt(197,299,data.get("msg",tip),16,MU.GOLD_HI)
