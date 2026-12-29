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
	var scroll := ScrollContainer.new()
	panel.add_child(scroll)
	scroll.position = Vector2(20, 70)
	scroll.size = Vector2(211, 280)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.add_child(rows)
	rows.add_theme_constant_override("separation", 8)
	preview._ensure_preview(panel)
	preview._preview_host.position = Vector2(233, 74)
	preview._preview_host.size = Vector2(251, 251)
	preview._rebuild_preview_entity()
	var hero := preview._preview_entity
	hero._foot_ring.show()
	# This model follows selection, never the live equip broadcast.
	GameApp.appearance_changed.disconnect(hero._on_appearance)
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

func _refresh() -> void:
	for b in rows.get_children():
		rows.remove_child(b)
		b.queue_free()
	var state := GameApp.wardrobe
	equipped = int(state.get("appearance", {}).get("id", 0))
	var wanted := int(selected.get("id", equipped))
	selected = {}
	owned = 0
	for row in state.get("rows", []):
		if row.owned: owned += 1
		if selected.is_empty() or int(row.id) == wanted: selected = row
		var b := Button.new()
		rows.add_child(b)
		b.custom_minimum_size = Vector2(192, 62)
		b.pressed.connect(_select.bind(row))
		b.draw.connect(_paint_row.bind(b, row))
	_select(selected)

func _select(row: Dictionary) -> void:
	selected = row
	panel.queue_redraw()
	for b in rows.get_children(): PanelSkin.chip(b, b.get_index() == GameApp.wardrobe.rows.find(row))
	preview._preview_entity.set_appearance(row)
	action.visible = not row.is_empty()
	if row.is_empty(): return
	action.disabled = not row.owned and not row.ready
	if row.owned: action.text = "卸下时装" if equipped == int(row.id) else "穿戴时装"
	elif not row.ready: action.text = "金币不足" if row.gold else "未达成条件"
	else: action.text = "支付 %d 金币" % int(row.gold) if row.gold else "领取时装"

func _submit() -> void:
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
	var tag := "已收藏" if row.owned else ("可解锁" if row.ready else "未解锁")
	_text(b, 52, 49, "穿戴中" if int(row.id) == equipped else tag, DIM, 14)

func _paint() -> void:
	PanelSkin.draw_window(panel, Rect2(Vector2.ZERO, panel.size))
	MuTheme.draw_gold_corners(panel, Rect2(Vector2(5,5), panel.size - Vector2(10,10)))
	_text(panel, 23, 37, "时装衣柜", GOLD, 23)
	var state := GameApp.wardrobe
	_text(panel, 162, 35, "收藏   %d / %d" % [owned, state.get("rows", []).size()], DIM)
	_text(panel, 493, 35, "金币   %d" % int(state.get("gold",0)))
	if selected.is_empty():
		_text(panel, 523, 202, "等待服务器同步", DIM)
		return
	var aura := Color(selected.aura)
	var center := Vector2(358, 196)
	for i in range(12): panel.draw_circle(center, 120 - i*8, Color(aura, 0.019))
	for r in [105, 112]: panel.draw_arc(center, r, 0, TAU, 100, Color(aura, 0.42), 1.0, true)
	for i in 24:
		var v := Vector2.RIGHT.rotated(i * TAU/24)
		panel.draw_line(center + v*105, center + v*(120 if i%3 == 0 else 112), Color(aura,0.64), 1.3, true)
	_text(panel, 304, 342, "拖动旋转预览", DIM, 15)
	_text(panel, 512, 106, selected.name, Color(selected.frame), 25)
	_text(panel, 512, 139, selected.source, DIM)
	panel.draw_line(Vector2(510,159), Vector2(721,159), Color("705634"))
	_text(panel, 512, 190, "染色     光环     称号框", DIM, 15)
	for i in 3:
		panel.draw_rect(Rect2(512+i*62,204,42,6), Color(selected[["tint","aura","frame"][i]]))
	_text(panel, 512, 247, "收藏防御  +%d / %d" % [int(state.defense),int(state.cap)])
	_text(panel, 512, 273, "每套 +1，未穿戴也生效", DIM, 14)
