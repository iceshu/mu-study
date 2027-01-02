extends Control

const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const Compare = preload("res://scripts/ui/mount_compare.gd")
const Growth = preload("res://scripts/ui/companion_growth.gd")
const GOLD := Color("ffd387")
const INK := Color("f3e5ca")
const DIM := Color("c4b395")
const COLORS := [Color("d4c5ae"), Color("79ceff"), Color("d59eff"), Color("ffbf50")]
const TIERS := ["普通", "稀有", "史诗", "传说"]
var panel := Control.new()
var buttons: Array[Button] = []
var state: Dictionary
var race := preload("res://scripts/ui/race_ui.gd").new()
var race_tab := Button.new()
var advancing := false
var dyeing := false
var dye_tab := Button.new()
var tab := Button.new()
var stable_tab := Button.new()
var stable := preload("res://scripts/ui/stable_ui.gd").new()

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
	panel.size = Vector2(746, 366)
	panel.draw.connect(_paint)
	var close := Button.new()
	panel.add_child(close)
	close.position = Vector2(686, 7)
	close.size = Vector2(44, 44)
	close.text = "✕"
	MuTheme.apply_close_button(close)
	close.pressed.connect(queue_free)
	panel.add_child(stable)
	stable.position = Vector2(17, 58)
	stable.size = Vector2(712, 294)
	stable.hide()
	panel.add_child(race)
	race.position = Vector2(17, 58)
	race.size = Vector2(712, 294)
	race.hide()
	panel.add_child(dye_tab)
	dye_tab.position = Vector2(215, 7)
	dye_tab.size = Vector2(96, 44)
	dye_tab.pressed.connect(func() -> void:
		dyeing = not dyeing
		_update(state))
	panel.add_child(race_tab)
	PanelSkin.chip(race_tab)
	race_tab.position = Vector2(319, 7)
	race_tab.size = Vector2(96, 44)
	race_tab.pressed.connect(func() -> void:
		race.visible = not race.visible
		stable.hide()
		advancing = false
		_update(state))
	panel.add_child(stable_tab)
	PanelSkin.chip(stable_tab)
	stable_tab.position = Vector2(423, 7)
	stable_tab.size = Vector2(96, 44)
	stable_tab.pressed.connect(func() -> void:
		race.hide()
		stable.visible = not stable.visible
		advancing = false
		_update(state))
	panel.add_child(tab)
	PanelSkin.chip(tab)
	tab.position = Vector2(527, 7)
	tab.size = Vector2(144, 44)
	tab.pressed.connect(func() -> void:
		race.hide()
		stable.hide()
		advancing = not advancing
		_update(state))
	resized.connect(_fit)
	_fit()
	GameApp.mounts_changed.connect(_update)
	_update(GameApp.mounts)
	GameApp.mount_action()

func _fit() -> void:
	panel.scale = Vector2.ONE * minf(1.0, minf((size.x-16)/746, (size.y-12)/366))
	panel.position = ((size - panel.size * panel.scale) * 0.5).floor()

func _update(data: Dictionary) -> void:
	state = data
	tab.text = "返回坐骑" if advancing else "坐骑进阶"
	for b in buttons: b.queue_free()
	buttons.clear()
	stable_tab.text = "返回坐骑" if stable.visible else "马厩"
	stable_tab.visible = not advancing and int(data.get("stable", {}).get("capacity", 0)) > 0
	panel.queue_redraw()
	race_tab.visible = not data.get("race", {}).is_empty() and not stable.visible and not advancing
	race_tab.text = "返回坐骑" if race.visible else "竞速"
	dye_tab.visible = not data.get("skins", []).is_empty() and not stable.visible and not advancing and not race.visible
	dyeing = dyeing and dye_tab.visible
	dye_tab.text = "返回坐骑" if dyeing else "染色"
	PanelSkin.chip(dye_tab, dyeing)
	if dyeing:
		_skin_buttons()
		return
	if race.visible and race_tab.visible:
		if int(data.race.next) > 0 and race.pending:
			queue_free()
		race.refresh(data)
		return
	race.hide()
	if stable.visible:
		stable.refresh(data)
		return
	for row in data.get("rows", []):
		var id := int(row.id)
		var b := Button.new()
		buttons.append(b)
		panel.add_child(b)
		PanelSkin.chip(b)
		b.position = Vector2(603, 63 + (id-1)*66)
		b.size = Vector2(112,44)
		b.add_theme_font_override("font", MuTheme.body_font())
		b.add_theme_font_size_override("font_size", 17)
		if advancing:
			var q: Dictionary = row.get("recipe", {})
			b.text = "未解锁" if not row.owned else ("满星" if q.is_empty() else "进阶")
			b.tooltip_text = "先装备坐骑" if not row.owned else ("已达最高星" if q.is_empty() else "需要 %s %d/%d · %d 金币" % [str(q.name), int(q.have), int(q.count), int(q.gold)])
			b.disabled = not row.owned or q.is_empty() or int(q.have) < int(q.count) or int(data.gold) < int(q.gold)
			if not b.disabled:
				b.pressed.connect(func() -> void:
					b.disabled = true
					GameApp.mount_action("advance", id, int(q.gold)))
			continue
		var action := "unlock"
		b.text = "购买" if row.gate == "gold" else "解锁"
		var captured := int(data.get("stable", {}).get("active", 0)) > 0
		if not captured and id == int(data.mount):
			action = "dismiss"
			b.text = "下骑"
		elif not captured and id == int(data.equipped):
			action = "summon"
			b.text = "召唤"
		elif row.owned:
			action = "equip"
			b.text = "装备"
		elif not row.ready:
			b.disabled = true
			b.text = "未达成"
		b.pressed.connect(GameApp.mount_action.bind(action, id, int(row.goal)))
	panel.queue_redraw()

func _text(x: int, y: int, s: String, color: Color, px := 16) -> void:
	panel.draw_string(MuTheme.body_font(), Vector2(x,y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)

func _skin_buttons() -> void:
	for i in state.skins.size():
		var s: Dictionary = state.skins[i]
		var active := int(state.dye) == int(s.id)
		var b := Button.new()
		panel.add_child(b)
		buttons.append(b)
		PanelSkin.chip(b, active)
		b.position = Vector2(594, 63 + i*66)
		b.size = Vector2(120, 44)
		b.add_theme_font_override("font", MuTheme.body_font())
		b.add_theme_font_size_override("font_size", 17)
		b.disabled = not s.owned and int(state.gold) < int(s.gold)
		b.text = ("恢复原色" if active else "装扮") if s.owned else ("金币不足" if b.disabled else "购买")
		b.tooltip_text = "使用 %s · 防御 +%d · 收藏后永久生效" % [str(s.name), int(s.defense)] if s.owned else "购买 %s · %d 金币 · 防御 +%d" % [str(s.name), int(s.gold), int(s.defense)]
		b.pressed.connect(GameApp.mount_action.bind("skin_equip" if s.owned else "skin_unlock", 0 if active else int(s.id), int(s.gold)))

func _paint_skins() -> void:
	_text(24,38,"坐骑染色",GOLD,23)
	_text(132,36,"防御 +%d" % int(state.skinDefense),INK,15)
	var equipped := int(state.dye)
	var preview: Dictionary = {}
	for candidate in state.skins:
		if int(candidate.id) == equipped:
			preview = candidate
			break
	if preview.is_empty() and not state.skins.is_empty(): preview = state.skins[0]
	if not preview.is_empty():
		var preview_color := Color(str(preview.tint))
		var center := Vector2(345,30)
		panel.draw_circle(center + Vector2(0,10), 15, Color("171310"))
		panel.draw_colored_polygon(PackedVector2Array([center+Vector2(-30,8),center+Vector2(-12,-5),center+Vector2(15,-5),center+Vector2(31,8),center+Vector2(18,16),center+Vector2(-21,16)]), preview_color)
		panel.draw_circle(center + Vector2(-15,-4), 7, preview_color.lightened(0.3))
		_text(387,36,"预览 · %s" % str(preview.name),preview_color,15)
	for i in state.skins.size():
		var s: Dictionary = state.skins[i]
		var active := int(state.dye) == int(s.id)
		var ink := Color(str(s.tint))
		var y: int = 85 + i*66
		var rect := Rect2(17,y-30,712,60)
		panel.draw_rect(rect, Color("412f1c") if active else Color("1c1918"))
		panel.draw_rect(rect, GOLD if active else Color("57422e"),false,1)
		var p := Vector2(54,y)
		for j in 3:
			var radius: int = [22,18,12][j]
			var gem := PackedVector2Array([p+Vector2.UP*radius,p+Vector2.RIGHT*radius,p+Vector2.DOWN*radius,p+Vector2.LEFT*radius])
			panel.draw_colored_polygon(gem, [GOLD,Color("181411"),ink][j])
		panel.draw_colored_polygon(PackedVector2Array([p+Vector2.UP*12,p+Vector2.RIGHT*12,p]),ink.lightened(0.55))
		_text(93,y+7,str(s.name),ink,20)
		_text(258,y+6,"收藏防御 +%d" % int(s.defense),INK)
		_text(439,y+6,("使用中" if active else "已收藏") if s.owned else "%d 金币" % int(s.gold),GOLD if active else DIM)
	_text(24,345,"金币  %d     /     全坐骑通用 · 收藏即永久加成" % int(state.gold),DIM,15)
	_text(480,345,str(state.get("msg", "")),GOLD,15)

func _paint() -> void:
	PanelSkin.draw_window(panel, Rect2(Vector2.ZERO,panel.size))
	MuTheme.draw_gold_corners(panel, Rect2(Vector2(5,5), panel.size-Vector2(10,10)))
	if dyeing:
		_paint_skins()
		return
	if race.visible:
		_text(24,38,"疾风竞速",GOLD,23)
		_text(150,36,"勇者大陆 · 广场环线",DIM)
		return
	if stable.visible:
		var s: Dictionary = state.stable
		_text(24,38,"战狼马厩",GOLD,23)
		var spaces: int = int(s.capacity) - s.list.size()
		var remaining := int(s.daily) - int(s.used)
		_text(143,26,"空位 %d/%d   今日可再捕获 %d 只" % [spaces,s.capacity,remaining],INK if spaces and remaining else Color("ff9980"),15)
		_text(143,47,Compare.label(Compare.baseline(state)),DIM,14)
		return
	_text(24,38,"坐骑进阶" if advancing else "战狼坐骑",GOLD,23)
	var track: Dictionary = state.get("growth",{})
	if advancing:
		var count := 0
		for row in state.get("rows",[]):
			if row.owned: count += 1
		_text(140,36,Growth.summary(track,count),Growth.MINT if count == 4 else DIM,15)
	else: _text(132,36,"骑乘中" if int(state.get("mount",0)) else "步行中",GOLD,15)
	var base := Compare.baseline(state)
	if buttons.is_empty(): _text(302,185,"等待服务器同步",DIM,18)
	for r in state.get("rows", []):
		var i := int(r.id)-1
		var ink: Color = COLORS[i]
		var y := 85+i*66
		var equipped := int(state.equipped) == i+1 and int(state.get("stable", {}).get("active", 0)) == 0
		var rect := Rect2(17,y-30,712,60)
		panel.draw_rect(rect, Color("49321c") if equipped else Color("201d1c"))
		panel.draw_rect(rect, GOLD if equipped else Color("554333"),false,1)
		panel.draw_rect(Rect2(18,y-29,4,58), ink)
		for j in i+1:
			var p := Vector2(43+j*11-i*5.5,y+12)
			panel.draw_colored_polygon(PackedVector2Array([p+Vector2.UP*6,p+Vector2.RIGHT*4,p+Vector2.DOWN*6,p+Vector2.LEFT*4]),ink)
		_text(29,y-3,TIERS[i],ink,15)
		if advancing:
			var star := int(r.get("star",0))
			_text(84,y-6,"%s   %d 星" % [r.name,star],ink,17)
			Growth.draw_track(panel,track,Vector2(214,y-12),star,42)
			var stats := "移速 %d%%   防御 %d" % [r.speed,r.defense]
			if r.has("recipe"): stats = "速 %d→%d%%   防 %d→%d" % [r.speed,int(r.speed)+1,r.defense,int(r.defense)+1]
			_text(84,y+19,stats,INK,14)
			if r.has("recipe"):
				var q: Dictionary = r.recipe
				_text(270,y-3,"%s %d/%d" % [q.name,q.have,q.count],INK if q.have >= q.count else Color("ff9678"),15)
				_text(270,y+20,"金币  %d" % int(q.gold),DIM if state.gold >= q.gold else Color("ff9678"),15)
				_text(443,y-3,"成功率  %d%%" % int(q.rate),GOLD)
				_text(443,y+20,"再 %d 次必成" % (int(q.pity)-int(q.failures)),DIM,15)
			else:
				_text(267,y+6,"已达上限",GOLD)
			continue
		_text(85,y+7,r.name,ink,20)
		Compare.draw_stats(panel, Vector2(204,y), r, base, equipped)
		var status := str(r.requirement)
		if r.owned: status = "已拥有"
		if equipped: status = "已装备"
		if equipped and int(state.mount) == i+1: status = "骑乘中"
		_text(410,y+6,status,GOLD if equipped else DIM)
	if advancing:
		_text(24,345,Growth.roadmap(track,"星"),DIM,14)
		if str(state.get("msg", "")).is_empty():
			var tip := "金币 %d" % int(state.get("gold",0))
			for row in state.get("rows",[]):
				if row.has("recipe"):
					tip += "  ·  失败扣%s" % ("材料和金币" if row.recipe.failConsume else "金币")
					break
			_text(454,345,tip,DIM,14)
	else:
		_text(24,345,Compare.label(base),GOLD,15)
		if str(state.get("msg", "")).is_empty():
			_text(378,345,"骑乘伤害 −10% · 减伤 5% · 单击失血 ≥20% 落骑",DIM,14)
	_text(425,345,str(state.get("msg", "")),GOLD,15)
