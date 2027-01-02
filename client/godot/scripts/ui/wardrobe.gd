extends Control

const PanelSkin := preload("res://scripts/ui/hud_panel_style.gd")
const GOLD := Color("f4ce85")
const DIM := Color("c4b69e")
var panel := Control.new()
var preview := EquipPanel.new(self)
var rows := VBoxContainer.new()
var action := Button.new()
var selected: Dictionary = {}
var equipped := 0
var owned := 0
var unlockable := 0
var show_mode := false
var board: Dictionary = {}
var candidate: Dictionary = {}
var picked: Dictionary = {}
var toggle := Button.new()
var season := Button.new()
var pages := HBoxContainer.new()
var scroll := ScrollContainer.new()
# Local fitting room only. Never use the dyed copy as a show entry or equip request.
const DYES := ["", "42ffbb", "ff586e", "aa75ff"]
const DYE_NAMES := ["原色", "翡翠", "绯红", "紫晶"]
var palette := HBoxContainer.new()
var dye := 0
var last_dye := 0
var compare := Button.new()
var showcase := Button.new()
var honors: Array[Dictionary] = []
var honor := 0

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color("09080dee")
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(shade)
	add_child(panel)
	panel.size = Vector2(752, 370)
	panel.draw.connect(_paint)
	var close := Button.new()
	panel.add_child(close)
	close.text = "✕"
	close.position = Vector2(691, 6)
	close.size = Vector2(44, 44)
	MuTheme.apply_close_button(close)
	close.pressed.connect(queue_free)
	panel.add_child(toggle)
	toggle.position = Vector2(310, 7)
	toggle.size = Vector2(125,44)
	toggle.text = "每周时装秀"
	toggle.add_theme_font_override("font", MuTheme.body_font())
	PanelSkin.chip(toggle, true)
	toggle.pressed.connect(_toggle_show)
	panel.add_child(season)
	season.position = Vector2(210, 7)
	season.size = Vector2(90, 44)
	season.text = "赛季榜"
	PanelSkin.chip(season, true)
	season.hide()
	season.pressed.connect(_open_season)
	panel.add_child(pages)
	pages.position = Vector2(462,7)
	pages.hide()
	for label in ["上页", "刷新", "下页"]:
		var btn := Button.new()
		pages.add_child(btn)
		btn.text = label
		btn.add_theme_font_override("font", MuTheme.body_font())
		btn.custom_minimum_size.x = 66
		PanelSkin.chip(btn)
		btn.pressed.connect(_page.bind(btn.get_index()-1))
	GameApp.fashion_changed.connect(_receive_show)
	panel.add_child(scroll)
	scroll.position = Vector2(20, 70)
	scroll.size = Vector2(211, 258)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.add_child(rows)
	rows.add_theme_constant_override("separation", 3)
	preview._ensure_preview(panel)
	preview._preview_host.position = Vector2(233, 74)
	preview._preview_host.size = Vector2(251, 251)
	# Keep dark armour readable against the fitting-room backdrop at any yaw.
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-20, -25, 0)
	fill.light_energy = 1.2
	preview._preview_root.add_child(fill)
	preview._rebuild_preview_entity()
	var hero := preview._preview_entity
	hero._foot_ring.show()
	# This model follows selection, never the live equip broadcast.
	GameApp.appearance_changed.disconnect(hero._on_appearance)
	panel.add_child(palette)
	palette.position = Vector2(510, 150)
	palette.add_theme_constant_override("separation", 8)
	for i in DYES.size():
		var swatch := Button.new()
		palette.add_child(swatch)
		swatch.custom_minimum_size = Vector2(47, 56)
		swatch.tooltip_text = DYE_NAMES[i]
		swatch.draw.connect(_paint_swatch.bind(swatch, i))
		swatch.pressed.connect(_try_dye.bind(i))
	panel.add_child(compare)
	compare.position = Vector2(350, 310)
	compare.size = Vector2(132, 44)
	compare.add_theme_font_override("font", MuTheme.body_font())
	PanelSkin.chip(compare)
	compare.pressed.connect(func(): _try_dye(0 if dye else last_dye))
	panel.add_child(showcase)
	showcase.position = Vector2(510, 212)
	showcase.size = Vector2(212, 44)
	showcase.add_theme_font_override("font", MuTheme.body_font())
	PanelSkin.chip(showcase)
	showcase.pressed.connect(_cycle_honor)
	GameApp.achievements_changed.connect(_load_honors)
	_load_honors(GameApp.achievements)
	panel.add_child(action)
	action.position = Vector2(511, 295)
	action.size = Vector2(210, 50)
	action.add_theme_font_override("font", MuTheme.body_font())
	PanelSkin.chip(action, true)
	action.pressed.connect(_submit)
	resized.connect(_fit)
	_fit()
	GameApp.wardrobe_changed.connect(_refresh)
	_refresh()
	GameApp.wardrobe_action()

func _fit() -> void:
	panel.scale = Vector2.ONE * minf(1.0, minf((size.x - 12)/752, (size.y - 10)/370))
	panel.position = ((size - panel.size * panel.scale) / 2).floor()

func _clear_rows() -> void:
	for b in rows.get_children():
		rows.remove_child(b)
		b.queue_free()

func _refresh() -> void:
	if show_mode:
		_render_show()
		return
	_clear_rows()
	var state := GameApp.wardrobe
	equipped = int(state.get("appearance", {}).get("id", 0))
	var wanted := int(selected.get("id", equipped))
	selected = {}
	owned = 0
	unlockable = 0
	for row in state.get("rows", []):
		if row.owned: owned += 1
		elif row.ready: unlockable += 1
		if selected.is_empty() or int(row.id) == wanted: selected = row
		var b := Button.new()
		rows.add_child(b)
		b.custom_minimum_size = Vector2(192, 62)
		b.pressed.connect(_select.bind(row))
		b.draw.connect(_paint_row.bind(b, row))
	_select(selected, palette.visible and wanted == int(selected.get("id", -1)))

func _select(row: Dictionary, keep_trial := false) -> void:
	selected = row
	panel.queue_redraw()
	for b in rows.get_children(): PanelSkin.chip(b, b.get_index() == GameApp.wardrobe.rows.find(row))
	palette.visible = not row.is_empty()
	showcase.visible = not row.is_empty()
	if not keep_trial: last_dye = 0
	_try_dye(dye if keep_trial else 0)
	showcase.add_theme_color_override("font_color", Color(row.get("frame", "f4ce85")))
	action.visible = not row.is_empty()
	if row.is_empty(): return
	action.disabled = not row.owned and not row.ready
	if row.owned: return # _try_dye updates the equip label when comparing colors.
	if not row.ready:
		action.text = _unlock_hint(row)
	else: action.text = "%d 金币解锁" % int(row.gold) if row.gold else "领取时装"

func _unlock_hint(row: Dictionary) -> String:
	var missing := int(row.gold) - int(GameApp.wardrobe.get("gold", 0))
	if missing > 0: return "还差 %d 金币" % missing
	return "未达成条件"

func _collection_hint() -> String:
	var state := GameApp.wardrobe
	var defense := int(state.defense)
	var cap := int(state.cap)
	if defense >= cap: return "收藏防御 +%d · 已满" % defense
	if selected.owned: return "常驻防御 +%d/%d · 差%d套" % [defense, cap, cap - defense]
	return "收藏后防御 +%d → +%d/%d" % [defense, defense + 1, cap]

func _load_honors(state: Dictionary) -> void:
	honors.clear()
	honor = 0
	for row in state.get("rows", []):
		if not row.done or row.title == "": continue
		if int(row.id) == int(state.get("equipped", 0)): honor = honors.size()
		honors.append(row)
	_update_honor()

func _cycle_honor() -> void:
	honor = (honor + 1) % honors.size()
	_update_honor()

func _update_honor() -> void:
	showcase.disabled = honors.size() < 2
	showcase.text = "尚未获得称号" if honors.is_empty() else "◆  " + str(honors[honor].title) + ("   ›" if honors.size() > 1 else "")
	panel.queue_redraw()

func _try_dye(index: int) -> void:
	dye = index
	var look := selected.duplicate()
	if dye != 0:
		last_dye = dye
		look.tint = DYES[dye]
		look.aura = DYES[dye]
	if selected.get("owned", false):
		action.text = "穿戴原色" if dye else "穿戴时装"
		if equipped == int(selected.id): action.text = "卸下时装"
	compare.visible = last_dye != 0
	compare.text = "对比原色" if dye else "恢复%s" % DYE_NAMES[last_dye]
	preview._preview_entity.set_appearance(look)
	for b in palette.get_children(): PanelSkin.chip(b, b.get_index() == dye)
	panel.queue_redraw()

func _paint_swatch(b: Button, index: int) -> void:
	if selected.is_empty(): return
	var color := Color(selected.tint if index == 0 else DYES[index])
	var mid := Vector2(b.size.x / 2, 20)
	_text(b, 10, 51, DYE_NAMES[index], Color("fff5dd"), 14)
	b.draw_circle(mid, 13, color.darkened(0.4))
	b.draw_circle(mid, 10, color)
	b.draw_circle(mid - Vector2(3, 4), 3, color.lightened(0.6))
	if dye == index: b.draw_arc(mid, 16, 0, TAU, 40, GOLD, 2, true)

func _submit() -> void:
	if show_mode:
		if picked.is_empty():
			GameApp.fashion_action("enter", board.week, int(candidate.id))
		else:
			GameApp.fashion_action("vote", board.week, 0, int(picked.entry))
		return
	var id := int(selected.id)
	GameApp.wardrobe_action("equip" if selected.owned else "unlock", 0 if equipped == id else id)

func _text(c: Control, x: int, y: int, value: String, tint := GOLD, px := 16) -> void:
	c.draw_string(MuTheme.body_font(), Vector2(x,y), value, HORIZONTAL_ALIGNMENT_LEFT, -1, px, tint)

func _paint_row(b: Button, row: Dictionary) -> void:
	var color := Color(row.tint)
	var gem := PackedVector2Array([Vector2(26,12),Vector2(38,31),Vector2(26,50),Vector2(14,31)])
	b.draw_colored_polygon(gem, color.darkened(0.35))
	b.draw_colored_polygon(PackedVector2Array([gem[0],gem[1],gem[3]]),color)
	b.draw_line(gem[0], gem[2], color.lightened(0.45), 1.5, true)
	_text(b, 52, 27, row.name, Color(row.frame), 18)
	var tag := "已收藏"
	if not row.owned:
		tag = _unlock_hint(row) if row.gold else row.source
		if row.ready: tag = "解锁 · %d 金币" % int(row.gold) if row.gold else "可免费领取"
	if int(row.id) == equipped: tag = "穿戴中"
	var available: bool = not row.owned and row.ready
	_text(b, 52, 49, tag, Color("80dec1") if available else DIM, 14)

func _paint() -> void:
	PanelSkin.draw_window(panel, Rect2(Vector2.ZERO, panel.size))
	MuTheme.draw_gold_corners(panel, Rect2(Vector2(5,5), panel.size - Vector2(10,10)))
	if show_mode:
		_paint_show()
		return
	_text(panel, 23, 37, "时装衣柜", GOLD, 23)
	var state := GameApp.wardrobe
	var total: int = state.get("rows", []).size()
	_text(panel, 152, 28, "套装收藏   %d / %d" % [owned, total], GOLD)
	panel.draw_rect(Rect2(152, 37, 128, 5), Color("483a2c"))
	panel.draw_rect(Rect2(152, 37, 128.0 * owned / maxi(total, 1), 5), Color("80dec1"))
	var summary := "可解锁 %d 套" % unlockable if unlockable else "还差 %d 套" % (total - owned)
	if total > 0:
		_text(panel, 458, 35, "已全部收藏" if owned == total else summary, Color("80dec1"))
	_text(panel, 563, 35, "金币 %d" % int(state.get("gold",0)), GOLD, 14)
	if selected.is_empty():
		_text(panel, 523, 202, "等待服务器同步", DIM)
		return
	_paint_halo(preview._preview_entity.appearance)
	_paint_details()

func _paint_halo(row: Dictionary) -> void:
	var aura := Color(row.aura)
	var center := Vector2(358, 196)
	panel.draw_circle(center, 120, Color("161420"))
	for i in range(12): panel.draw_circle(center, 120 - i*8, Color(aura, 0.019))
	for r in [105, 112]: panel.draw_arc(center, r, 0, TAU, 100, Color(aura, 0.42), 1.0, true)
	for i in 24:
		var v := Vector2.RIGHT.rotated(i * TAU/24)
		panel.draw_line(center + v*105, center + v*(120 if i%3 == 0 else 112), Color(aura,0.64), 1.3, true)
	if compare.visible:
		_text(panel, 251, 338, "拖动旋转", DIM, 15)
	else:
		_text(panel, 313, 342, "拖动旋转预览", DIM, 15)

func _open_season() -> void:
	var ui := preload("res://scripts/ui/countseason_ui.gd").new()
	ui.kind = ui.Kind.FASHION
	panel.hide()
	ui.tree_exited.connect(panel.show)
	add_child(ui)

func _toggle_show() -> void:
	show_mode = not show_mode
	toggle.text = "返回衣柜" if show_mode else "每周时装秀"
	compare.hide()
	palette.hide()
	showcase.hide()
	pages.visible = show_mode
	season.visible = show_mode
	rows.add_theme_constant_override("separation", 8 if show_mode else 3)
	scroll.size.y = 280 if show_mode else 258
	board = {}
	scroll.scroll_vertical = 0
	_refresh()
	if show_mode: _page(0)

func _page(delta: int) -> void:
	GameApp.fashion_action("info", "", 0, 0, maxi(0, int(board.get("page",0)) + delta))

func _receive_show(data: Dictionary) -> void:
	if not show_mode: return
	board = data if data.get("week", "") else {"msg":data.get("msg", "时装秀暂未开放")}
	scroll.scroll_vertical = 0
	_render_show()

func _costume(id: int) -> Dictionary:
	for row in GameApp.wardrobe.get("rows", []):
		if int(row.id) == id: return row
	return {}

func _render_show() -> void:
	_clear_rows()
	pages.get_child(0).disabled = int(board.get("page",0)) == 0
	pages.get_child(2).disabled = not board.get("more",false)
	var entered := int(board.get("entered",0))
	var own := selected if entered == 0 else _costume(entered)
	_show_row({}, own, 0)
	var rank := int(board.get("page",0))*10
	for row in board.get("rows",[]):
		rank += 1
		_show_row(row, _costume(int(row.costume)), rank)
	rows.get_child(0).pressed.emit()

func _show_row(entry: Dictionary, outfit: Dictionary, rank: int) -> void:
	var b := Button.new()
	rows.add_child(b)
	b.custom_minimum_size = Vector2(192,55)
	b.pressed.connect(_pick.bind(b,entry,outfit))
	b.draw.connect(func():
		var color := Color(outfit.get("frame","dcc697"))
		var name_label := "我的参赛装" if rank == 0 else str(entry.name).left(7)
		var mark := "◆" if rank == 0 else "%02d" % rank
		_text(b,10,34,mark,GOLD,16)
		_text(b,45,23,name_label,Color("fff0d5"),16)
		_text(b,45,44,outfit.get("name","未选择"),color,14)
		if rank > 0: _text(b,121,44,"%d 票" % int(entry.votes),DIM,14)
	)

func _pick(button: Button, entry: Dictionary, outfit: Dictionary) -> void:
	picked = entry
	candidate = outfit
	for b in rows.get_children(): PanelSkin.chip(b,b == button)
	preview._preview_entity.set_appearance(outfit)
	panel.queue_redraw()
	action.visible = board.has("week")
	action.disabled = true
	if entry.is_empty():
		if board.get("entered",0): action.text = "本周已报名"
		elif not outfit.get("owned",false): action.text = "请在衣柜选已收藏时装"
		else:
			action.text = "确认报名 · 不可更换"
			action.disabled = false
	elif entry.mine: action.text = "自己的作品"
	elif board.voted: action.text = "已投此作品" if board.voted == entry.entry else "本周已投票"
	else:
		action.text = "投一票 · 不可更改"
		action.disabled = outfit.is_empty()

func _paint_show() -> void:
	_text(panel,23,37,"时装秀",GOLD,23)
	_text(panel,103,35,board.get("week","每周评选"),DIM,15)
	if not candidate.is_empty(): _paint_halo(candidate)
	if not board.has("week"):
		_text(panel,502,197,board.get("msg","等待服务器同步"),DIM)
		return
	var title := "我的参赛装" if picked.is_empty() else str(picked.name).left(9)
	_text(panel,506,91,title,GOLD,21)
	_text(panel,506,120,candidate.get("name","未选择"),Color(candidate.get("frame","dcc697")),18)
	if not picked.is_empty(): _text(panel,635,120,"%d 票" % int(picked.votes))
	panel.draw_line(Vector2(506,136),Vector2(723,136),Color("826039"))
	_text(panel,506,162,"前三名 · 金币邮件",GOLD)
	_text(panel,506,187,"%d  /  %d  /  %d" % board.gold, Color("ffdf99"),17)
	_text(panel,506,214,"周一零点结算 · 每人一票",DIM,15)
	_text(panel,506,237,"同票先报名优先，零票无奖",DIM,15)
	var hint := str(board.get("msg",""))
	if hint.is_empty(): hint = "暂无作品，抢先报名" if board.rows.is_empty() else "第 %d 页 · 选作品看效果" % (int(board.page)+1)
	_text(panel,506,272,hint,Color("a3decf"),15)

func _paint_details() -> void:
	var worn := str(_costume(equipped).get("name", "未穿戴时装"))
	panel.draw_string(MuTheme.body_font(), Vector2(233, 71), "当前穿戴 · " + worn, HORIZONTAL_ALIGNMENT_CENTER, 251, 15, DIM)
	_text(panel, 512, 84, selected.name, Color(selected.frame), 22)
	var status := "穿戴中" if int(selected.id) == equipped and dye == 0 else "试穿中"
	if not selected.owned: status = "未收藏试穿"
	panel.draw_string(MuTheme.body_font(), Vector2(632, 83), status, HORIZONTAL_ALIGNMENT_RIGHT, 90, 15, GOLD)
	_text(panel, 512, 111, selected.source, DIM)
	var color := Color(preview._preview_entity.appearance.tint)
	if dye:
		_text(panel, 512, 140, "原色", Color(selected.tint))
		_text(panel, 550, 140, "→", DIM)
		_text(panel, 573, 140, DYE_NAMES[dye], color)
		_text(panel, 621, 140, "试染不保存", DIM, 14)
	else:
		_text(panel, 512, 140, "原色", color)
		_text(panel, 570, 140, "点色盘试染服装与光环", DIM, 14)
	var source := "完成成就解锁称号"
	if not honors.is_empty():
		var row := honors[honor]
		source = "%d/%d  %s · %s" % [honor + 1, honors.size(), row.group, row.name]
	panel.draw_string(MuTheme.body_font(), Vector2(512, 279), source, HORIZONTAL_ALIGNMENT_LEFT, 212, 14, DIM)
	_text(panel, 23, 350, _collection_hint(), GOLD, 15)
