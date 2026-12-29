extends Control

const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const Mu = preload("res://scripts/ui/mu_theme.gd")
const GOLD := Color("f4ca7e")
const CREAM := Color("fff0cd")
const MUTED := Color("bea888")
const JADE := Color("80dfc6")
const FLAGS := ["西门", "王座", "东门"]
var world: Node3D
var panel: Panel
var strip: Button
var result: Label
var schedule: Label
var countdown: Label
var rules: Label
var lord: Label
var enter: Button
var ranks: VBoxContainer
var cards: Array[Label] = []
var meters: Array[ProgressBar] = []
var markers: Array[Label3D] = []
var elapsed := 0.0

func _box(bg: Color, edge: Color) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = bg
	b.border_color = edge
	b.set_border_width_all(1)
	b.set_corner_radius_all(5)
	return b

func _label(parent: Node, text: String, rect: Rect2, px: int, tint: Color, centered := false) -> Label:
	var l := Label.new()
	l.text = text
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.add_theme_font_override("font", Mu.body_font())
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", tint)
	l.position = rect.position
	l.size = rect.size
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if centered: l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	parent.add_child(l)
	return l

func _button(parent: Node, text: String, rect: Rect2, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.position = rect.position
	b.size = rect.size
	b.add_theme_font_override("font", Mu.body_font())
	b.add_theme_font_size_override("font_size", 16)
	PanelSkin.chip(b, true)
	parent.add_child(b)
	b.pressed.connect(cb)
	return b

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	strip = _button(self, "", Rect2(0,0,360,52), show_panel)
	strip.add_theme_stylebox_override("normal", _box(Color("100e0bf2"), Color("977038")))
	strip.add_theme_font_size_override("font_size", 14)
	strip.add_theme_color_override("font_color", GOLD)
	strip.z_index = 4
	result = _label(self, "", Rect2(0,0,380,54), 22, GOLD, true)
	result.add_theme_stylebox_override("normal", _box(Color("1d120bf2"), GOLD))
	result.z_index = 26
	panel = Panel.new()
	panel.size = Vector2(704,354)
	panel.z_index = 25
	panel.add_theme_stylebox_override("panel", _box(Color("100f11fc"), Color("c9964d")))
	add_child(panel)
	panel.hide()
	var title := _label(panel, "罗兰攻城战", Rect2(24,10,178,40), 26, GOLD)
	title.add_theme_font_override("font", Mu.title_font())
	schedule = _label(panel, "每日 20:00 – 20:30  北京时间", Rect2(204,14,230,32), 15, MUTED)
	countdown = _label(panel, "等待战报", Rect2(450,12,180,38), 18, JADE, true)
	_button(panel, "×", Rect2(646,8,44,44), panel.hide)
	for i in 3:
		var card := Panel.new()
		card.position = Vector2(24+222*i,63)
		card.size = Vector2(212,88)
		card.add_theme_stylebox_override("panel", _box(Color("241d17"), Color("74532d")))
		panel.add_child(card)
		cards.append(_label(card, "", Rect2(5,4,202,65), 17, CREAM, true))
		var meter := ProgressBar.new()
		meter.position = Vector2(12,74)
		meter.size = Vector2(188,5)
		meter.show_percentage = false
		meter.add_theme_stylebox_override("background", _box(Color("100f11"), Color("100f11")))
		meter.add_theme_stylebox_override("fill", _box(GOLD,GOLD))
		card.add_child(meter)
		meters.append(meter)
	_label(panel, "战盟积分榜", Rect2(24,159,300,30), 17, GOLD)
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(24,194)
	scroll.size = Vector2(318,142)
	panel.add_child(scroll)
	ranks = VBoxContainer.new()
	ranks.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.add_child(ranks)
	lord = _label(panel, "", Rect2(365,159,316,30), 17, GOLD)
	rules = _label(panel, "", Rect2(365,192,318,88), 15, MUTED)
	enter = _button(panel, "进入战场", Rect2(365,290,315,44), func(): GameApp.send_war("enter"))
	GameApp.open_war.connect(show_panel)
	GameApp.war_changed.connect(_refresh)
	resized.connect(_layout)
	_layout()
	_refresh()

func _layout() -> void:
	panel.scale = Vector2.ONE * minf(1.0, minf((size.x-12)/704, (size.y-12)/354))
	panel.position = ((size-panel.size*panel.scale)*0.5).round()
	strip.position = Vector2((size.x-strip.size.x)*0.5, 58 if size.y < 500 else 72)
	result.position = Vector2((size.x-result.size.x)*0.5, size.y*0.31)

func show_panel() -> void:
	panel.show()
	GameApp.send_war("query")
	_refresh()

func _process(dt: float) -> void:
	elapsed += dt
	if elapsed < 1.0: return
	elapsed = 0.0
	result.visible = Time.get_ticks_msec() < GameApp.war_result_until
	if panel.visible and not strip.visible: GameApp.send_war("query")
	if panel.visible or strip.visible: _clock()

func _clock() -> void:
	var s := GameApp.war_state
	if s.is_empty(): return
	var left := maxi(0,int(s.end if s.open else s.start)-int(s.now)-int((Time.get_ticks_msec()-GameApp.war_received)/1000.0))
	countdown.text = ("剩余 " if s.open else "距开战 ") + "%02d:%02d:%02d" % [left/3600,left/60%60,left%60]

func _short(text: String, n := 4) -> String:
	return text if text.length() <= n else text.left(n)+"…"

func _refresh() -> void:
	var s := GameApp.war_state
	strip.visible = GameApp.map_id == "loren" and s.get("inside", false)
	result.text = GameApp.war_result
	result.visible = Time.get_ticks_msec() < GameApp.war_result_until
	enter.disabled = not s.get("open",false) or strip.visible or GameApp.guild_id <= 0
	enter.text = "已在战场" if strip.visible else ("请先加入战盟" if GameApp.guild_id <= 0 else ("尚未开战" if enter.disabled else "进入战场"))
	if s.is_empty(): return
	_clock()
	schedule.text = "每日 %s – %s  北京时间" % [_hm(s.start), _hm(s.end)]
	var winner := str(s.lord.name)
	lord.text = "现任城主   " + (winner if winner else "虚位以待")
	rules.text = "旗旁 %d 格内独占 %d 秒夺旗，阵亡中断\n每旗 +%d 分/秒   ·   击杀 +%d 分\n胜盟平分 %d 金币，获城主称号" % [s.radius,s.capture,s.hold,s.kill,s.tax]
	var names := {0:"中立"}
	var mine := 0
	for child in ranks.get_children(): child.free()
	var index := 0
	for row in s.scores:
		index += 1
		names[int(row.id)] = row.name
		var own := int(row.id) == GameApp.guild_id
		if own: mine = int(row.score)
		var line := _label(ranks, "%02d     %s" % [index,_short(row.name,10)], Rect2(), 16, JADE if own else CREAM)
		line.custom_minimum_size.y = 29
		_label(line, str(int(row.score)), Rect2(220,0,80,28), 16, GOLD).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	if index == 0: _label(ranks, "暂无参战战盟", Rect2(), 16, MUTED)
	var summary: Array[String] = []
	for i in s.flags.size():
		var f: Dictionary = s.flags[i]
		var owner := str(names.get(int(f.owner),"中立"))
		var state := owner
		if f.challenger:
			state = "%s → %s %d%%" % [_short(owner),_short(names.get(int(f.challenger),"")),100*f.progress/s.capture]
		cards[i].text = "%s   %d,%d\n%s" % [FLAGS[i],f.x,f.y,state]
		meters[i].max_value = s.capture
		meters[i].value = f.progress if f.challenger else (s.capture if f.owner else 0)
		summary.append(FLAGS[i].left(1)+"·"+(_short(owner,3) if not f.challenger else "%d%%" % (100*f.progress/s.capture)))
		if strip.visible and world.is_inside_tree(): _flag(i, Vector3(f.x,0,f.y), FLAGS[i]+" · "+state, int(s.radius))
	if GameApp.map_id == "lorencia" and winner: _flag(0, Vector3(50,0,51), "罗兰城主 · "+winner, 0)
	var timer: String = "%d 秒复活" % s.revive if s.revive > 0 else countdown.text
	strip.text = "攻城战    %s    我盟 %d 分\n%s" % [timer,mine,"    ".join(summary)]

func _hm(epoch: int) -> String:
	return Time.get_time_string_from_unix_time(epoch+28800).left(5)

func _flag(i: int, pos: Vector3, text: String, radius: int) -> void:
	if i >= markers.size():
		pos.y = world.height_at(pos.x, pos.z)
		var flag := Label3D.new()
		flag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		flag.font = Mu.title_font()
		flag.font_size = 42
		flag.outline_size = 10
		flag.modulate = GOLD
		flag.pixel_size = 0.009
		flag.position = pos + Vector3.UP*3.7
		world.add_child.call_deferred(flag)
		markers.append(flag)
		var pole := BoxMesh.new()
		pole.size = Vector3(0.075,3.2,0.075)
		_mesh(pole,pos+Vector3.UP*1.6,GOLD)
		var cloth := BoxMesh.new()
		cloth.size = Vector3(1.45,0.9,0.06)
		_mesh(cloth,pos+Vector3(0.72,2.68,0),Color("a93327"))
		if radius > 0:
			var ring := TorusMesh.new()
			ring.inner_radius = radius-0.06
			ring.outer_radius = radius+0.06
			_mesh(ring,pos+Vector3.UP*0.08,GOLD)
	markers[i].text = text

func _mesh(mesh: Mesh, pos: Vector3, color: Color) -> void:
	var item := MeshInstance3D.new()
	item.mesh = mesh
	item.position = pos
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color*0.45
	item.material_override = mat
	world.add_child.call_deferred(item)
