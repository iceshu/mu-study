extends Control

const DESIGN := Vector2(800,364)
const GOLD := Color("f3c779")
const EDGE := Color("70512c")
const SOFT := Color("c5b49a")
const JADE := Color("83e0c1")
var panel := Control.new()
var items := VBoxContainer.new()
var search := LineEdit.new()
var price := LineEdit.new()
var status: Label
var state := {}
var selected := 0
var daily := false
var hourly := false
var hours: Button
var interval: Button

static func trend(history: Array) -> String:
	if history.size() < 2:
		return "样本不足"
	var delta := int(history.back().unit) - int(history.front().unit)
	if delta == 0:
		return "持平"
	return ("涨" if delta > 0 else "跌") + "%.1f%%" % (100.0 * absi(delta) / int(history.front().unit))

func _ready() -> void:
	name = "PriceWatchUI"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	panel.size = DESIGN
	add_child(panel)
	panel.draw.connect(_board)
	resized.connect(_fit)
	_fit()
	_label("价格监控 · 行情历史", 22, 10, 240, 24, GOLD)
	_label("监控清单", 22, 42, 180, 15, SOFT)
	hours = _button("24 小时",430,10,90,_toggle_hours)
	interval = _button("30 日日线",526,10,104,_toggle_daily)
	_button("刷新",640,10,80,func(): GameApp.request_pricewatch("info",selected))
	_button("×",732,10,46,queue_free).name = "close"
	_field(search,22,64,212,"搜索物品")
	search.text_changed.connect(_list)
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(22,110)
	scroll.size = Vector2(212,232)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	items.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.add_child(items)
	_field(price,252,270,206,"提醒单价上限（金）")
	price.max_length = 10
	_button("保存监控",470,270,144,_save,true).name = "save"
	_button("取消监控",626,270,150,func(): GameApp.request_pricewatch("remove",selected)).name = "remove"
	status = _label("连接服务器后查看行情",252,320,528,14,SOFT)
	GameApp.pricewatch_reply.connect(_reply)
	GameApp.request_pricewatch("info",selected)

func _fit() -> void:
	var factor := minf(1.45,minf((size.x-16)/DESIGN.x,(size.y-16)/DESIGN.y))
	panel.scale = Vector2.ONE * factor
	panel.position = (size-DESIGN*factor)/2

func _label(text: String,x: int,y: int,width: int,px: int,color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.position = Vector2(x,y)
	l.size.x = width
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.add_theme_font_size_override("font_size",px)
	l.add_theme_color_override("font_color",color)
	panel.add_child(l)
	return l

func _field(field: LineEdit,x: int,y: int,width: int,hint: String) -> void:
	field.placeholder_text = hint
	field.position = Vector2(x,y)
	field.size = Vector2(width,42)
	field.add_theme_stylebox_override("normal",MuTheme._flat_box(Color("0b0b0e"),EDGE,1,4))
	panel.add_child(field)

func _button(text: String,x: int,y: int,width: int,cb: Callable,active := false,parent: Control = panel) -> Button:
	var b := Button.new()
	b.text = text
	b.position = Vector2(x,y)
	b.custom_minimum_size = Vector2(width,42)
	b.clip_text = true
	b.add_theme_stylebox_override("normal",MuTheme._flat_box(GOLD if active else Color("25201b"),EDGE,1,4))
	b.add_theme_color_override("font_color",Color("271a0e") if active else GOLD)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b

func _save() -> void:
	if not price.text.is_valid_int() or price.text.to_int() <= 0:
		status.text = "请输入正整数单价"
		return
	GameApp.request_pricewatch("set",selected,price.text.to_int())

func _list(query: String) -> void:
	for child in items.get_children():
		items.remove_child(child)
		child.queue_free()
	var term := query.strip_edges()
	for item in state.get("items",[]):
		if not term.is_empty() and term not in item.name: continue
		var caption := str(item.name)
		if item.price: caption += "   ≤ %d" % item.price
		_button(caption,0,0,188,GameApp.request_pricewatch.bind("info",item.id),item.id == selected,items)

func _toggle_hours() -> void:
	if state.is_empty(): return
	hourly = not hourly
	daily = false
	_interval_changed()

func _toggle_daily() -> void:
	if state.is_empty(): return
	daily = not daily
	hourly = false
	_interval_changed()

func _interval_changed() -> void:
	hours.text = "逐笔走势" if hourly else "24 小时"
	interval.text = "逐笔走势" if daily else "30 日日线"
	var draft := price.text
	_reply(state)
	price.text = draft

func _reply(data: Dictionary) -> void:
	status.text = data.msg
	if not data.has("items"): return
	if selected != int(data.id): price.release_focus()
	state = data
	selected = data.id
	_list(search.text)
	for child in panel.get_children():
		if child.has_meta("dynamic"): child.queue_free()
	for item in data.items:
		if item.id == selected:
			price.text = str(int(item.price)) if item.price else ""
			panel.get_node("remove").disabled = not item.price
			_label(item.name,268,74,218,20,GOLD).set_meta("dynamic",true)
	_label("监控 %d / %d" % [data.count,data.limit],150,20,115,15,SOFT).set_meta("dynamic",true)
	var h: Array = data.history
	if hourly:
		var bars: Array = data.get("hourly",[])
		if bars.is_empty():
			_label("近 24 小时暂无成交",420,145,280,18,SOFT).set_meta("dynamic",true)
		else:
			var latest: Dictionary = bars.back()
			var stamp := Time.get_datetime_string_from_unix_time(int(latest.day),true).substr(5,11)
			_label("小时线   ·   %s UTC" % stamp,505,78,264,16,GOLD).set_meta("dynamic",true)
			_label("最新时段   %d 笔   /   %s 件     成交额  %s 金" % [latest.trades,_amount(int(latest.volume)),_amount(int(latest.turnover))],268,213,500,14,SOFT).set_meta("dynamic",true)
			_label("开 %d     高 %d     低 %d     收 %d" % [latest.open,latest.high,latest.low,latest.close],268,234,500,14,JADE).set_meta("dynamic",true)
	elif daily:
		var days: Array = data.get("daily",[])
		if days.is_empty():
			_label("近 30 日暂无日线数据",440,145,280,18,SOFT).set_meta("dynamic",true)
		else:
			var d: Dictionary = days.back()
			var stamp := Time.get_date_string_from_unix_time(int(d.day))
			_label("收盘  %s 金" % _amount(int(d.close)),512,78,256,16,JADE).set_meta("dynamic",true)
			_label("最近交易日  %s UTC   ·   成交 %s 件" % [stamp,_amount(int(d.volume))],268,222,490,14,SOFT).set_meta("dynamic",true)
			_label("开 %s     高 %s     低 %s     收 %s" % [d.open,d.high,d.low,d.close],268,244,490,14,JADE).set_meta("dynamic",true)
	elif h.is_empty():
		_label("暂无成交记录\n上架前可先关注，积累同款价格",454,145,280,18,SOFT).set_meta("dynamic",true)
	else:
		var values: Array = h.map(func(p): return int(p.unit))
		var low: int = values.min()
		var high: int = values.max()
		var total := 0
		for value in values: total += int(value)
		var average := ceili(float(total) / values.size())
		_label("最近成交   %d 金 / 件" % h.back().unit,512,78,256,16,JADE).set_meta("dynamic",true)
		_label("近 %d 笔单价（旧 → 新）   首尾%s" % [h.size(),trend(h)],268,225,490,14,SOFT).set_meta("dynamic",true)
		_label("参考区间  %s–%s   ·   均价 %s   ·   最新 %s" % [_amount(low),_amount(high),_amount(average),_amount(int(h.back().unit))],268,246,490,14,JADE).set_meta("dynamic",true)
	var floor_price := int(data.get("floor",0))
	if floor_price > 0:
		var hit := not price.text.is_empty() and floor_price <= int(price.text)
		var caption := ("已达提醒价" if hit else "在售最低") + "  %d 金 / 件" % floor_price
		_label(caption,262,20,166,14,JADE if hit else GOLD).set_meta("dynamic",true)
	status.text = (str(data.msg)+"   " if data.msg else "") + "新一口价单价（进位）≤ 上限时寄信，间隔 %d 分钟" % data.cooldown
	panel.queue_redraw()

func _amount(value: int) -> String:
	var text := str(value)
	var pos := text.length() - 3
	while pos > 0:
		text = text.insert(pos, ",")
		pos -= 3
	return text

func _board() -> void:
	panel.draw_style_box(MuTheme._flat_box(Color("101013"),GOLD,2,8),Rect2(Vector2.ZERO,DESIGN))
	panel.draw_style_box(MuTheme._flat_box(Color("201d1b"),EDGE,1,6),Rect2(252,64,524,192))
	if daily or hourly:
		_candles(state.get("hourly" if hourly else "daily",[]))
		return
	var h: Array = state.get("history",[])
	if h.is_empty(): return
	var values := h.map(func(p): return int(p.unit))
	var low: int = values.min()
	var high: int = values.max()
	var font := MuTheme.body_font()
	for i in 3:
		var y := 118 + i*44
		panel.draw_line(Vector2(365,y),Vector2(755,y),EDGE)
		panel.draw_string(font,Vector2(268,y+5),str(roundi(lerpf(high,low,i*0.5))),HORIZONTAL_ALIGNMENT_LEFT,-1,13,SOFT)
	var prev := Vector2.ZERO
	for i in values.size():
		var ratio := 0.5 if high == low else float(values[i]-low)/(high-low)
		var point := Vector2(755-390.0*(values.size()-1-i)/maxi(1,values.size()-1),206-88*ratio)
		if i: panel.draw_line(prev,point,JADE,2,true)
		panel.draw_circle(point,4,GOLD)
		prev = point

func _candles(days: Array) -> void:
	if days.is_empty(): return
	var low: int = days.map(func(d): return int(d.low)).min()
	var high: int = days.map(func(d): return int(d.high)).max()
	var y := func(v): return 162.0 if low == high else 206.0 - 88.0 * (float(v)-low)/(high-low)
	for i in 3:
		var height := 118 + 44*i
		panel.draw_line(Vector2(365,height),Vector2(755,height),EDGE)
		panel.draw_string(MuTheme.body_font(),Vector2(268,height+5),str(roundi(lerpf(high,low,i*0.5))),HORIZONTAL_ALIGNMENT_LEFT,-1,13,SOFT)
	var spacing := 390.0 / (24 if hourly else days.size())
	for i in days.size():
		var d: Dictionary = days[i]
		var slot := 23 - (int(days.back().day)-int(d.day))/3600 if hourly else i
		var x := 365.0 + spacing * (slot+0.5)
		var tint := JADE if d.close >= d.open else Color("ff9871")
		panel.draw_line(Vector2(x,y.call(d.low)),Vector2(x,y.call(d.high)),tint,1.5)
		var a: float = y.call(d.open)
		var b: float = y.call(d.close)
		var width := minf(16,spacing*0.65)
		panel.draw_rect(Rect2(x-width/2,minf(a,b),width,maxf(2,absf(a-b))),tint)
