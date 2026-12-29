extends Control

const PanelSkin := preload("res://scripts/ui/hud_panel_style.gd")
const COLORS := preload("res://scripts/game/companion.gd").COLORS
const TYPES := ["攻击", "防御", "经验", "自动拾取"]
const GOLD := Color("ffd387")
const DIM := Color("cdbfa9")
var panel := Control.new()
var state: Dictionary
var buttons: Array[Button] = []

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	z_index = 22
	var shade := ColorRect.new()
	shade.color = MuTheme.PANEL_SHADE
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(shade)
	shade.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed: queue_free())
	add_child(panel)
	panel.size = Vector2(746,366)
	panel.draw.connect(_paint)
	var close := Button.new()
	panel.add_child(close)
	close.position = Vector2(686,7)
	close.size = Vector2(44,44)
	close.text = "✕"
	MuTheme.apply_close_button(close)
	close.pressed.connect(queue_free)
	resized.connect(_fit)
	_fit()
	GameApp.sprites_changed.connect(_update)
	_update(GameApp.sprites)
	GameApp.sprite_action()

func _fit() -> void:
	panel.scale = Vector2.ONE * minf(1.0, minf((size.x-16)/746, (size.y-12)/366))
	panel.position = ((size - panel.size * panel.scale) * 0.5).floor()

func _button(row: Dictionary, x: int, width: int, label: String, action: String, cost := 0, disabled := false) -> void:
	var b := Button.new()
	buttons.append(b)
	panel.add_child(b)
	PanelSkin.chip(b)
	b.position = Vector2(x,63 + (int(row.id)-1)*66)
	b.size = Vector2(width,44)
	b.add_theme_font_override("font", MuTheme.body_font())
	b.add_theme_font_size_override("font_size", 16)
	b.text = label
	b.disabled = disabled
	b.pressed.connect(GameApp.sprite_action.bind(action,int(row.id),cost,int(row.level)))

func _update(data: Dictionary) -> void:
	state = data
	for b in buttons: b.queue_free()
	buttons.clear()
	for row in data.get("rows", []):
		if int(row.level) == 0:
			_button(row,616,100,"解锁" if row.ready else "未达成","unlock",int(row.goal),not row.ready)
			continue
		if int(row.level) < int(data.cap):
			_button(row,352,135,"金币 %d" % int(row.gold),"gold",int(row.gold))
			_button(row,494,115,"祝福 ×%d" % int(row.gems),"gems",int(row.gems))
		if int(row.id) != int(data.active): _button(row,616,100,"激活","activate")
	panel.queue_redraw()

func _text(x: int, y: int, s: String, ink: Color, px := 16) -> void:
	panel.draw_string(MuTheme.body_font(),Vector2(x,y),s,HORIZONTAL_ALIGNMENT_LEFT,-1,px,ink)

func _paint() -> void:
	PanelSkin.draw_window(panel,Rect2(Vector2.ZERO,panel.size))
	MuTheme.draw_gold_corners(panel,Rect2(Vector2(5,5),panel.size-Vector2(10,10)))
	_text(24,37,"精灵陪伴",GOLD,23)
	_text(170,35,"仅激活的精灵生效",DIM)
	_text(366,35,"喂养升级   /   任选一种消耗",GOLD)
	if state.is_empty(): _text(300,188,"等待服务器同步",DIM)
	for r in state.get("rows", []):
		var i := int(r.id)-1
		var ink: Color = COLORS[i]
		var y := 85 + i*66
		var active := int(state.active) == i+1
		var rect := Rect2(17,y-30,712,60)
		panel.draw_rect(rect, Color("45301d") if active else Color("1e1c1c"))
		panel.draw_rect(rect,GOLD if active else Color("554333"),false,1)
		panel.draw_rect(Rect2(18,y-29,4,58),ink)
		_text(43,y+1,r.name,ink,20)
		for j in i+1:
			var p := Vector2(63+(j-i*0.5)*12,y+15)
			panel.draw_colored_polygon(PackedVector2Array([p+Vector2.UP*5,p+Vector2.RIGHT*4,p+Vector2.DOWN*5,p+Vector2.LEFT*4]),ink)
		_text(112,y+5,"Lv. %02d" % int(r.level) if r.level else "未解锁",DIM)
		_text(198,y+6,"%s +%d%s" % [TYPES[i],int(r.bonus)," 格" if i==3 else "%"],ink,17)
		if not r.level: _text(380,y+6,r.requirement,DIM)
		elif int(r.level) == int(state.cap): _text(451,y+6,"已满级",GOLD)
		if active: _text(639,y+6,"陪伴中",GOLD,18)
	_text(25,345,"每次喂养提升 1 级   ·   上限 %d 级   ·   祝福 = 祝福宝石" % int(state.get("cap",20)),DIM,15)
	_text(470,345,str(state.get("msg","")),GOLD,15)
