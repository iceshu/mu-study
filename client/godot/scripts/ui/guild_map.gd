extends Control

signal request(day: String, node: int, attempt: int)

const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const Landscape = preload("res://assets/ui/backdrops/loading_loren.jpg")
const POINTS = [Vector2(.13,.5), Vector2(.38,.24), Vector2(.38,.76), Vector2(.63,.5), Vector2(.87,.5)]
const ROUTES = [[0,1],[0,2],[1,3],[2,3],[3,4]]
var cards: Array[Button] = []
var heading := Label.new()
var footer := Label.new()
var day := ""
var attempt := 0
var nodes: Array = []

func _ready() -> void:
	for label in [heading, footer]:
		add_child(label)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_color_override("font_color", Color("ffe1a3"))
		label.add_theme_font_size_override("font_size", 16 if label == heading else 14)
	for i in POINTS.size():
		var card := Button.new()
		card.add_theme_font_size_override("font_size", 14)
		card.pressed.connect(_capture.bind(i))
		add_child(card)
		cards.append(card)
	resized.connect(_fit)
	_fit()

func _capture(i: int) -> void:
	if not cards[i].disabled:
		request.emit(day, i + 1, attempt)

func _fit() -> void:
	heading.size = Vector2(size.x, 32)
	footer.size = Vector2(size.x, 30)
	footer.position.y = size.y - 30
	for i in cards.size():
		var b := cards[i]
		b.size = Vector2(minf(126, size.x * .215), clampf(size.y * .32, 70, 98))
		b.position = Vector2(0,32) + POINTS[i] * (size - Vector2(0,62)) - b.size / 2
	queue_redraw()

func _draw() -> void:
	var area := Rect2(Vector2.ZERO, size)
	draw_texture_rect(Landscape, area, false, Color(.48,.43,.39))
	for y in [0, size.y - 30]:
		draw_rect(Rect2(0,y,size.x,31), Color("100e0ce6"))
	draw_rect(area, Color("937040"), false, 1)
	if nodes.is_empty():
		return
	for edge in ROUTES:
		var a := cards[edge[0]].get_rect().get_center()
		var b := cards[edge[1]].get_rect().get_center()
		draw_line(a,b,Color("21190d"),6,true)
		if nodes[edge[0]].taken:
			draw_line(a,b,Color("ffca61"),3,true)
		else:
			draw_dashed_line(a,b,Color("b5a586"),2,5)

func render(tab: String, data: Dictionary) -> void:
	visible = tab == "map"
	if not visible:
		return
	var info: Dictionary = data.get("guildMap", {})
	var used := -1
	for row in data.get("members", []):
		if int(row.accountId) == GameApp.my_account_id:
			used = int(row.get("captures",0))
	nodes = info.get("nodes", [])
	if nodes.size() != cards.size() or used < 0:
		nodes = []
		heading.text = "加入战盟后开启远征地图" if not data.get("guildId",0) else "远征地图暂未开放"
		footer.text = ""
		for b in cards:
			b.hide()
			b.disabled = true
		queue_redraw()
		return
	day = info.day
	attempt = used + 1
	heading.text = "远征战图    ·    全盟经验 +%d%%    金币 +%d%%    |    今日占领 %d/%d" % [info.exp,info.gold,used,info.daily]
	footer.text = "双路会师后进攻城堡   ·   每周一 00:00 重置   ·   本周起始 %s" % info.week
	for i in cards.size():
		var b := cards[i]
		var n: Dictionary = nodes[i]
		b.show()
		b.disabled = not n.open or attempt > info.daily
		PanelSkin.chip(b, not b.disabled)
		var state := "已占领" if n.taken else ("未解锁" if not n.open else ("次数用尽" if b.disabled else "点击占领"))
		var buff: String = "经验 +%d%%" % n.exp if n.exp else "金币 +%d%%" % n.gold
		if n.exp and n.gold:
			buff = "经+%d%% 金+%d%%" % [n.exp,n.gold]
		b.text = "%s\n%s\n%s" % [n.name,buff,state]
		b.add_theme_color_override("font_disabled_color", Color("abecd1") if n.taken else Color("b9afa0"))
		if n.taken:
			var owned := PanelSkin.face(false)
			owned.bg_color = Color("152a27")
			owned.border_color = Color("80b39b")
			b.add_theme_stylebox_override("disabled", owned)
	_fit()
