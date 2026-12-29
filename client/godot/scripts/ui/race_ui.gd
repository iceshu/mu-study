extends Control

const GOLD := Color("ffd387")
const IVORY := Color("f5ebd9")
const MUTED := Color("b9a788")
const MINT := Color("78e3da")
var state: Dictionary
var pending := false
var start := Button.new()

func _ready() -> void:
	add_child(start)
	start.position = Vector2(526, 241)
	start.size = Vector2(180, 48)
	preload("res://scripts/ui/hud_panel_style.gd").chip(start, true)
	start.pressed.connect(func() -> void:
		pending = int(state.next) == 0
		GameApp.mount_action("race_start" if pending else "race_cancel"))

func refresh(data: Dictionary) -> void:
	pending = false
	state = data.race
	var active := int(state.next) > 0
	start.disabled = false
	start.text = "放弃本轮" if active else "开始竞速"
	if not active:
		if int(state.used) >= int(state.rules.daily): start.text = "次数已用完"
		elif GameApp.map_id != "lorencia": start.text = "请前往勇者大陆"
		elif int(data.mount) == 0: start.text = "请先召唤坐骑"
		start.disabled = start.text != "开始竞速"
	queue_redraw()

func _text(x: int, y: int, s: String, color := IVORY, px := 16, width := -1) -> void:
	draw_string(MuTheme.body_font(), Vector2(x,y), s, HORIZONTAL_ALIGNMENT_LEFT, width, px, color)

func _draw() -> void:
	if state.is_empty(): return
	var rules: Dictionary = state.rules
	for rect in [Rect2(0,0,410,226), Rect2(420,0,292,226)]:
		draw_rect(rect, Color("181615"))
		draw_rect(rect, Color("705331"), false)
		var y: float = rect.position.y + 42
		draw_line(Vector2(rect.position.x+12,y),Vector2(rect.end.x-12,y),Color("59432a"))
	_text(16,29,"赛道  /  %d 个检查点" % (rules.route.size()-1),GOLD,18)
	_text(213,28,"今日已用   %d / %d" % [state.used,rules.daily],IVORY)
	var points := PackedVector2Array()
	for p in rules.route:
		points.append(Vector2(105,133) + (Vector2(p[0],p[1])-Vector2(50,55))*8.0)
	draw_polyline(points, Color("a17c42"),3,true)
	for i in range(1,points.size()):
		var finish := i == points.size()-1
		var p := points[i]
		draw_circle(p,15,MINT if finish else GOLD)
		_text(int(p.x)-8,int(p.y)+6,"旗" if finish else "0%d" % i,Color("211609"),15)
	_text(210,73,"完赛奖励  ·  金币",MUTED)
	for i in rules.tiers.size():
		var t: Dictionary = rules.tiers[i]
		_text(210,101+28*i,"%s   %.1f 秒内     +%d" % [["金","银","铜"][i],t.ms/1000.0,t.gold],[GOLD,IVORY,Color("e59d70")][i])
	_text(210,199,"个人最佳   " + ("%.3f s" % (state.best/1000.0) if state.best else "暂无"),MINT)
	_text(436,29,"疾风榜", GOLD,18)
	_text(580,28,"每 5 分钟刷新",MUTED,15)
	var board: Array = state.get("board") if state.get("board") else []
	for i in 5:
		var y := 70 + i*34
		var filled := i < board.size()
		_text(438,y,"0%d" % (i+1),GOLD if i < 3 else MUTED)
		_text(478,y,str(board[i].name) if filled else "虚位以待",IVORY if filled else MUTED,16,119)
		_text(610,y,"%.3f s" % (board[i].ms/1000.0) if filled else "—",GOLD if filled else MUTED)
	_text(6,254,"起终点 (%d, %d)   ·   骑乘依次通过各点，半径 %d 格" % [rules.route[0][0],rules.route[0][1],rules.radius])
	_text(6,281,"开赛扣次数，下骑或离图中止。青色标记为个人最佳配速。",MUTED,15)
