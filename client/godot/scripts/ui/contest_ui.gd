extends Control

const PanelSkin =  preload("res://scripts/ui/hud_panel_style.gd")
const DESIGN := Vector2(792, 356)
const GOLD := Color("f4ca7c")
const IVORY := Color("fff0d4")
const SAND := Color("c9b491")
const JADE := Color("84dfc2")
const MEDALS := [Color("ffcf66"), Color("ccdded"), Color("e99b69")]
const EVENTS := ["钓鱼总重", "挖矿产量", "坐骑竞速", "精灵竞技"]
const METRICS := ["累计重量", "矿料总数", "最快用时", "净增积分"]
var panel := Control.new()
var tabs: Array[Button] = []
var names: Array[Label] = []
var values: Array[Label] = []
var prizes: Array[Label] = []
var clock: Label
var metric: Label
var note: Label
var state := {}
var selected := 0
var deadline := 0
var mine := -1

func _label(x: int, y: int, width: int, text: String, px := 15, ink := SAND, right := false) -> Label:
	var l := Label.new()
	l.position = Vector2(x,y)
	l.size = Vector2(width,28)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if right: l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.text = text
	l.clip_text = true
	l.add_theme_font_size_override("font_size",px)
	l.add_theme_color_override("font_color",ink)
	l.mouse_filter = MOUSE_FILTER_IGNORE
	panel.add_child(l)
	return l

func _button(x: int, y: int, width: int, text: String, action: Callable) -> Button:
	var b := Button.new()
	PanelSkin.chip(b,true)
	b.position = Vector2(x,y)
	b.size = Vector2(width,44)
	b.text = text
	b.add_theme_font_size_override("font_size",16)
	b.pressed.connect(action)
	panel.add_child(b)
	return b

func _ready() -> void:
	name = "ContestUI"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	panel.size = DESIGN
	panel.draw.connect(_draw_panel)
	add_child(panel)
	resized.connect(_fit)
	_fit()
	_label(25,12,118,"周赛中心",23,GOLD)
	clock = _label(168,13,452,"正在读取本周榜单…",15,IVORY)
	_button(634,6,90,"刷新",GameApp.query_weekly)
	_button(736,6,44,"×",queue_free).name = "Close"
	_label(24,60,164,"赛项    /    我的排名",14)
	for i in 4:
		tabs.append(_button(20,93+i*54,173,EVENTS[i],_select.bind(i)))
	_label(220,60,60,"名次",14)
	_label(291,60,150,"勇者",14)
	metric = _label(448,60,135,"",14,SAND,true)
	_label(610,60,145,"奖励  /  金币",14,SAND,true)
	for i in 5:
		var y := 95+42*i
		_label(238,y,25,str(i+1),16,Color("241b11") if i<3 else SAND)
		names.append(_label(291,y,152,"—",16,IVORY))
		values.append(_label(448,y,135,"—",16,IVORY,true))
		prizes.append(_label(610,y,145,"—",16,GOLD,true))
	note = _label(23,312,355,"",15,JADE)
	_label(384,312,381,"每周一 00:00 北京时间结算   ·   前五名邮件发奖",14,SAND,true)
	_select(0)
	GameApp.weekly_changed.connect(_reply)
	var poll := Timer.new()
	add_child(poll)
	poll.timeout.connect(GameApp.query_weekly)
	poll.start(10)
	GameApp.query_weekly()

func _fit() -> void:
	var k := minf(1.4,minf((size.x-16)/DESIGN.x,(size.y-16)/DESIGN.y))
	panel.scale = Vector2.ONE*k
	panel.position = (size-DESIGN*k)*0.5

func _draw_panel() -> void:
	PanelSkin.draw_window(panel,Rect2(Vector2.ZERO,DESIGN))
	panel.draw_line(Vector2(20,306),Vector2(772,306),Color("806334"))
	for i in 5:
		var y := 90+i*42
		var bg := Color("312719" if i%2==0 else "211c16")
		panel.draw_rect(Rect2(212,y,560,39),Color("1c4038") if mine==i else bg)
		if i<3:
			var p := Vector2(243,y+19)
			panel.draw_colored_polygon([p+Vector2(-14,-12),p+Vector2(14,-12),p+Vector2(12,6),p+Vector2(0,16),p+Vector2(-12,6)],MEDALS[i])
			panel.draw_line(p+Vector2(-12,-10),p+Vector2(12,-10),Color("fff0ce"),1.5)

func _reply(data: Dictionary) -> void:
	if not data.msg.is_empty():
		deadline = 0
		clock.text = data.msg
		state = {}
	else:
		state = data
		deadline = Time.get_ticks_msec()+int(data.remaining)*1000
	_select(selected)

func _process(_delta: float) -> void:
	if deadline == 0: return
	var s := ceili((deadline-Time.get_ticks_msec())/1000.0)
	if s<=0:
		deadline = 0
		state = {}
		_select(selected)
		clock.text = "新赛周开启，正在更新…"
		GameApp.query_weekly()
		return
	clock.text = "%s 开赛     ·     剩余  %d 天 %02d:%02d:%02d" % [state.week,s/86400,s/3600%24,s/60%60,s%60]

func _score(n: int) -> String:
	match selected:
		0: return "%.3f kg" % (n/1000.0)
		1: return "%d 份" % n
		2: return "%.3f 秒" % (n/1000.0)
	return "%d 分" % n

func _select(index: int) -> void:
	selected = index
	metric.text = METRICS[index]
	mine = -1
	note.text = ""
	for i in 4:
		PanelSkin.chip(tabs[i],i==index)
		var rank := 0 if state.is_empty() else int(state.boards[i].me.rank)
		tabs[i].text = EVENTS[i]+"     "+("#%d" % rank if rank else "—")
	var top := []
	if not state.is_empty():
		var board: Dictionary = state.boards[index]
		top = board.top
		mine = int(board.me.rank)-1
		var place: String = "第 %d 名" % board.me.rank if mine>=0 else "未上榜"
		var score := _score(int(board.me.score)) if board.me.score!=0 else "—"
		note.text = "我的%s    %s    ·    %s" % [METRICS[index],score,place]
	for i in 5:
		names[i].text = str(top[i].name) if i<top.size() else "虚位以待"
		names[i].add_theme_color_override("font_color",JADE if i==mine else (IVORY if i<top.size() else SAND))
		values[i].text = _score(int(top[i].score)) if i<top.size() else "—"
		prizes[i].text = "+%d" % state.gold[i] if not state.is_empty() else "—"
	panel.queue_redraw()
