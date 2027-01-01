extends Control

const Compare = preload("res://scripts/ui/mount_compare.gd")
const PanelSkin =  preload("res://scripts/ui/hud_panel_style.gd")
const COLORS := [Color("d4c5ae"), Color("79ceff"), Color("d59eff"), Color("ffbf50")]
const QUALITY := ["普通", "稀有", "史诗", "传说"]
const GOLD := Color("ffda92")
const DIM := Color("bca98b")
var data: Dictionary
var editing := 0
var releasing := 0

func refresh(payload: Dictionary) -> void:
	data = payload
	editing = 0
	releasing = 0
	_build()

func _button(x: int, y: int, width: int, title: String, callback: Callable, active := false, danger := false) -> void:
	var b := Button.new()
	add_child(b)
	PanelSkin.chip(b, active, danger)
	b.text = title
	b.position = Vector2(x, y)
	b.size = Vector2(width, 44)
	b.add_theme_font_override("font", MuTheme.body_font())
	b.add_theme_font_size_override("font_size", 16)
	b.pressed.connect(callback)

func _build() -> void:
	for child in get_children(): child.queue_free()
	queue_redraw()
	var s: Dictionary = data.stable
	for i in range(s.list.size()):
		var row: Dictionary = s.list[i]
		var id := int(row.id)
		var active := id == int(s.active)
		var y: int = i * 65 + 9
		if editing == id:
			var input := LineEdit.new()
			add_child(input)
			input.position = Vector2(80, y)
			input.size = Vector2(260, 44)
			input.max_length = 8
			input.text = row.name
			input.add_theme_font_override("font", MuTheme.body_font())
			input.grab_focus()
			input.select_all()
			_button(506,y,94,"保存",func() -> void: GameApp.mount_action("rename",id,0,input.text),true)
			_button(608,y,94,"取消",refresh.bind(data))
		elif releasing == id:
			_button(506,y,94,"确认放生",GameApp.mount_action.bind("release",id),false,true)
			_button(608,y,94,"取消",refresh.bind(data))
		else:
			_button(421,y,86,"改名",func() -> void:
				editing = id
				_build())
			_button(515,y,86,"卸下" if active else "装备",GameApp.mount_action.bind("saddle",id),not active)
			if active:
				var riding := int(data.mount) != 0
				_button(609,y,93,"下骑" if riding else "召唤",GameApp.mount_action.bind("dismiss" if riding else "summon",int(row.skin)),true)
			else:
				_button(609,y,93,"放生",func() -> void:
					releasing = id
					_build(), false,true)

func _text(x: int, y: int, label: String, ink: Color, px := 16) -> void:
	draw_string(MuTheme.body_font(),Vector2(x,y),label,HORIZONTAL_ALIGNMENT_LEFT,-1,px,ink)

func _draw() -> void:
	if data.is_empty(): return
	var s: Dictionary = data.stable
	var base := Compare.baseline(data)
	for i in int(s.capacity):
		var y: int = i * 65 + 2
		var rect := Rect2(0,y,712,59)
		if i >= s.list.size():
			draw_rect(rect,Color("54402c"),false)
			_text(20,y+36,"◇   空栏位  %02d" % (i+1),DIM)
			if i == s.list.size():
				_text(173,y+36,"留意世界公告中的野生坐骑坐标 · 生命越低越容易捕捉",GOLD,15)
			continue
		var r: Dictionary = s.list[i]
		var active := int(s.active) == int(r.id)
		var tier := int(r.skin)-1
		var ink: Color = COLORS[tier]
		draw_rect(rect,Color("43301d") if active else Color("211d19"))
		draw_rect(rect,GOLD if active else Color("634d33"),false)
		draw_rect(Rect2(1,y+1,4,57),ink)
		_text(21,y+25,QUALITY[tier],ink)
		for j in tier+1:
			var p := Vector2(37+(j-tier*0.5)*12,y+41)
			draw_colored_polygon(PackedVector2Array([p+Vector2.UP*6,p+Vector2.RIGHT*4,p+Vector2.DOWN*6,p+Vector2.LEFT*4]),ink)
		if editing == int(r.id):
			_text(356,y+35,"最多 8 个字",DIM)
			continue
		_text(80,y+25,r.name,ink,19)
		var status := "已收容"
		if active: status = "骑乘中" if int(data.mount) else "已装备"
		_text(80,y+47,"%s   /   %s" % [data.rows[tier].name,status],GOLD if active else DIM,14)
		if releasing == int(r.id):
			_text(261,y+35,"放生后无法找回",Color("ff9880"))
		else:
			Compare.draw_stats(self, Vector2(250,y+29), r, base, active)
	var hint := "野生坐骑生命 ≤ 30% · 3 格内捕捉 · 失败也消耗材料"
	if s.list.size() >= int(s.capacity): hint = "马厩已满 · 放生可腾出空位，已装备的需先卸下"
	elif int(s.used) >= int(s.daily): hint = "今日捕获已达上限 · 明日再来"
	_text(6,285,hint,DIM,15)
	_text(434,285,"每次 %s × 1    /    持有 %d" % [s.item,int(s.have)],GOLD if int(s.have) else Color("ff9980"),15)
