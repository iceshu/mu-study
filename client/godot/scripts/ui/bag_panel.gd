# res://scripts/ui/bag_panel.gd
extends RefCounted
class_name BagPanel

## Extracted from mu_hud.gd (U14). Holds a back-ref to the HUD Control; behavior unchanged.
var hud: Control
var page: int = 0
var recycle_button: Button
var salvage_button: Button
var expand_button: Button
var page_button: Button
var sort_button: Button
var best_button: Button
var confirm: ConfirmationDialog
var search: LineEdit
var category: OptionButton
var clear_filters: Button
var matches: Label
var space_warning: Label
var match_count := 0
var total_match_count := 0

func _init(p_hud: Control) -> void:
	hud = p_hud

func _bag_cell(rect: Rect2) -> float:
	var cell_w = (rect.size.x - 56.0) / 8.0
	var cell_h = (rect.size.y - 91.0 - 52.0) / 5.0
	var raw = minf(cell_w, cell_h)
	# Prefer a 48px grid; never grow past the panel, and keep the button (≥ cell-3) ≥44 when it fits.
	if raw >= 47.0:
		return minf(48.0, raw)
	return maxf(1.0, raw)

func _bag_rect(rect: Rect2, index: int) -> Rect2:
	index = index % 40
	var cell = _bag_cell(rect)
	return Rect2(rect.position + Vector2((rect.size.x - 8 * cell + 3) * 0.5 + (index % 8) * cell, 91 + (index / 8) * cell), Vector2.ONE * (cell - 3))

func _item_text(item: Dictionary) -> String:
	# B4: shared compact formatter — 中文短名 + 追加/镶嵌与 +N 并存.
	return ItemAttrView.bag_line(item)

func _refresh_inventory() -> void:
	var rect = hud._panel_rect(hud._vp())
	var labels = ["武器", "头盔", "铠甲", "护腿", "手套", "靴子", "翅膀", "盾牌", "戒指"]
	match_count = 0
	total_match_count = 0
	page = mini(page, maxi(0, ceili(GameApp.inventory.capacity / 40.0) - 1))
	var filter_key: String = str(hud.get("bag_slot_filter") if hud else "")
	for slot in GameApp.inventory.bag:
		if _bag_item_matches_filter(GameApp.inventory.bag[slot], filter_key):
			total_match_count += 1
	for i in range(hud._item_buttons.size()):
		var b = hud._item_buttons[i]
		b.visible = (hud._panel == "bag" and i / 40 == page and i < GameApp.inventory.capacity if i < 80 else hud._panel == "equip")
		var item: Dictionary = GameApp.inventory.bag.get(i, {}) if i < 80 else GameApp.inventory.equip.get(hud.EQUIP_KEYS[i - 80], {})
		var cell = _bag_rect(rect, i) if i < 80 else hud._equip_rect(rect, i - 80)
		b.position = cell.position
		b.size = cell.size
		b.tooltip_text = "" if item.is_empty() else _item_text(item)
		var marker := b.get_node_or_null("SetBadge") as Label
		var template := ServerRules.item_data(int(item.get("tplId", 0)))
		if i < 80 and int(template.get("setId", 0)) > 0:
			if not marker:
				marker = Label.new()
				marker.name = "SetBadge"
				marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
				marker.z_index = 1
				marker.text = "套"
				MuTheme.apply_tiny_outlined(marker, 3)
				marker.add_theme_color_override("font_color", ItemAttrView.SET_ACTIVE)
				b.add_child(marker)
			marker.position = Vector2(b.size.x - marker.get_minimum_size().x - 3, 0)
			marker.show()
		elif marker:
			marker.hide()
		var filtered_out := i < 80 and not item.is_empty() and not _bag_item_matches_filter(item, filter_key)
		if i < 80:
			b.disabled = item.is_empty() or filtered_out
			if not b.disabled and i / 40 == page:
				match_count += 1
			var star := b.get_node_or_null("Favorite") as Label
			if GameApp.inventory.locked(item):
				if not star:
					star = Label.new()
					star.name = "Favorite"
					star.mouse_filter = Control.MOUSE_FILTER_IGNORE
					star.z_index = 2
					star.text = "★"
					MuTheme.apply_tiny_outlined(star, 3)
					star.add_theme_color_override("font_color", MuTheme.GOLD_HI)
					b.add_child(star)
				star.position = Vector2(b.size.x - 17, 0)
				star.show()
				if marker:
					marker.hide()
			elif star:
				star.hide()
		else:
			# B: empty equip slots stay tappable → open filtered bag.
			b.disabled = false
		b.modulate = Color(0.45, 0.45, 0.45, 0.75) if filtered_out else Color.WHITE
		if i < 80:
			b.add_theme_font_size_override("font_size", MuTheme.FS_SMALL)
			b.text = ""
			if not item.is_empty():
				var iname: String = ServerRules.item_name(int(item["tplId"]))
				if iname.length() > 4:
					iname = iname.substr(0, 4)
				b.text = iname
				var icount = int(item.get("count", 1))
				if icount > 1:
					b.text += "\n×%d" % icount
				if int(item.get("lvl", 0)) > 0:
					b.text += "\n+%d" % int(item["lvl"])
		else:
			b.add_theme_font_size_override("font_size", MuTheme.FS_SMALL)
			# U10 + A3: empty slots show muted part name; Batch3 chrome silhouette is drawn by MuTheme.draw_slot.
			if item.is_empty():
				b.text = labels[i - 80]
				b.alignment = HORIZONTAL_ALIGNMENT_CENTER
				b.add_theme_color_override("font_color", MuTheme.TEXT_MUTED)
				b.add_theme_color_override("font_disabled_color", MuTheme.TEXT_MUTED)
			else:
				b.text = labels[i - 80] + "  " + _item_text(item)
				b.alignment = HORIZONTAL_ALIGNMENT_LEFT
				b.add_theme_color_override("font_color", MuTheme.TEXT_MAIN)
				b.add_theme_color_override("font_disabled_color", Color(0.90, 0.80, 0.50, 0.55))
		b.icon = null
		var slot_art = b.get_node_or_null("SlotArt") as TextureRect
		if i >= 80:
			if slot_art == null:
				slot_art = TextureRect.new()
				slot_art.name = "SlotArt"
				slot_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
				slot_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				slot_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				b.add_child(slot_art)
			# Batch3: empty-slot silhouette is drawn by MuTheme.draw_slot chrome;
			# keep SlotArt hidden so framed silhouettes are not double-stacked.
			slot_art.texture = null
			slot_art.visible = false
		elif slot_art != null:
			slot_art.visible = false
		if hud.item_detail and not item.is_empty():
			var tex: Texture2D = hud.item_detail.texture(int(item["tplId"]))
			var art = b.get_node_or_null("ItemArt") as TextureRect
			var badge = b.get_node_or_null("Count") as Label
			var enhance = b.get_node_or_null("Enhance") as Label
			if not art:
				art = TextureRect.new()
				art.name = "ItemArt"
				art.mouse_filter = Control.MOUSE_FILTER_IGNORE
				art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				b.add_child(art)
			if not badge:
				badge = Label.new()
				badge.name = "Count"
				badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
				MuTheme.apply_tiny_outlined(badge, 5)
				b.add_child(badge)
			if not enhance:
				enhance = Label.new()
				enhance.name = "Enhance"
				enhance.mouse_filter = Control.MOUSE_FILTER_IGNORE
				MuTheme.apply_tiny_outlined(enhance, 5)
				b.add_child(enhance)
			art.texture = tex
			# A3: equip cells are square — ItemArt scales with cell (≥40 when it fits, never overflows).
			var art_pad := 2.0
			var art_size := minf(b.size.x, b.size.y) - art_pad * 2.0
			if art_size >= 40.0:
				art_size = maxf(40.0, art_size)
			art_size = minf(art_size, minf(b.size.x, b.size.y) - art_pad * 2.0)
			art.position = Vector2((b.size.x - art_size) * 0.5, (b.size.y - art_size) * 0.5)
			art.size = Vector2(art_size, art_size)
			# U13: bottom-right count badge; top-left enhance (+lvl) badge.
			var lvl = int(item.get("lvl", 0))
			var count = int(item.get("count", 1))
			badge.text = "×%d" % count if i < 80 else ""
			badge.position = Vector2(maxf(3.0, b.size.x - badge.get_minimum_size().x - 4.0), b.size.y - 18.0)
			enhance.text = "+%d" % lvl if lvl > 0 else ""
			enhance.position = Vector2(4.0, 2.0)
			var enh_col := MuTheme.EXCELLENT if MuTheme.item_quality_kind(item) == "excellent" else (MuTheme.ATTR_ENHANCE if lvl >= 7 else MuTheme.TEXT_GOLD)
			enhance.add_theme_color_override("font_color", enh_col)
			art.visible = tex != null
			badge.visible = tex != null and i < 80 and count > 1
			enhance.visible = tex != null and lvl > 0
			if tex:
				b.text = "" if i < 80 else ""
		_quality_badge(b, item)
		_score_badge(b, item)
		if item.is_empty():
			for child in b.get_children():
				if child is Control and child.name != "SlotArt":
					child.hide()
			if i >= 80 and slot_art != null and slot_art.texture != null:
				slot_art.show()
	_refresh_controls(rect)
	hud.queue_redraw()

func _quality_badge(button: Button, item: Dictionary) -> void:
	var badge := button.get_node_or_null("Quality") as Label
	if not GameApp.rarity_markers or item.is_empty():
		if badge:
			badge.hide()
		return
	if not badge:
		badge = Label.new()
		badge.name = "Quality"
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		MuTheme.apply_tiny_outlined(badge, 5)
		badge.add_theme_color_override("font_color", Color.WHITE)
		button.add_child(badge)
	badge.text = {"common": "普", "enhanced": "强", "excellent": "卓"}[MuTheme.item_quality_kind(item)]
	# Favorites and set membership already occupy the upper right corner.
	var y := 2.0
	for key in ["Favorite", "SetBadge"]:
		var other := button.get_node_or_null(key) as Label
		if other and other.visible:
			y = other.get_minimum_size().y
	badge.position = Vector2(button.size.x - badge.get_minimum_size().x - 3, y)
	badge.show()

func _score_badge(button: Button, item: Dictionary) -> void:
	var badge := button.get_node_or_null("Score") as Label
	if not item.has("score"):
		if badge:
			badge.hide()
		return
	if not badge:
		badge = Label.new()
		badge.name = "Score"
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		MuTheme.apply_tiny_outlined(badge, 3)
		badge.add_theme_font_size_override("font_size", 11)
		badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.add_child(badge)
	var delta := int(item.get("scoreDelta", 0))
	var arrow := "↑" if delta > 0 else ("↓" if delta < 0 else "")
	badge.text = arrow + str(int(item.score))
	badge.add_theme_color_override("font_color", Color("8ff5ab") if delta > 0 else (Color("ff9280") if delta < 0 else MuTheme.GOLD_HI))
	badge.size = Vector2(button.size.x, 16)
	badge.position = Vector2(0, button.size.y - badge.size.y)
	badge.show()

func _on_item_pressed(index: int) -> void:
	if index >= 80:
		var key: String = hud.EQUIP_KEYS[index - 80]
		var worn: Dictionary = GameApp.inventory.equip.get(key, {})
		if worn.is_empty():
			hud.open_bag_for_slot(key)
			return
	hud.item_detail.show_item(index)

## Double-click: equip/use/unequip without opening detail.
func _on_item_double_clicked(index: int) -> void:
	if index >= 80:
		var key: String = hud.EQUIP_KEYS[index - 80]
		var worn: Dictionary = GameApp.inventory.equip.get(key, {})
		if worn.is_empty():
			hud.open_bag_for_slot(key)
			return
		if hud.item_detail:
			hud.item_detail.close()
		GameApp.send_unequip(key)
		return
	var item: Dictionary = GameApp.inventory.bag.get(index, {})
	if item.is_empty():
		return
	if hud.item_detail:
		hud.item_detail.close()
	GameApp.activate_bag_slot(index)

func _bag_item_matches_filter(item: Dictionary, filter_key: String) -> bool:
	var id := int(item.get("tplId", 0))
	if not filter_key.is_empty() and str(ServerRules.item_data(id).get("slot", "")) != filter_key:
		return false
	if not search:
		return true
	var query := search.text.strip_edges()
	if not query.is_empty() and ServerRules.item_name(id).findn(query) < 0 and str(id) != query:
		return false
	match category.selected:
		1: return ServerRules.item_type(id) == "equip"
		2: return ServerRules.item_type(id) in ["hp", "mp"]
		3: return ServerRules.item_type(id) not in ["equip", "hp", "mp"]
		4: return GameApp.inventory.locked(item)
		5: return int(item.get("scoreDelta", 0)) > 0
	return true

func reset_filters() -> void:
	page = 0
	if search:
		search.text = ""
		category.select(0)

func _filter_changed(_value: Variant) -> void:
	hud.bag_slot_filter = ""
	page = 0
	var first: int = GameApp.inventory.capacity
	for slot in GameApp.inventory.bag:
		if _bag_item_matches_filter(GameApp.inventory.bag[slot], ""):
			first = mini(first, slot)
	if first < GameApp.inventory.capacity:
		page = first / 40
	_refresh_inventory()

func _create_filters(host: Control) -> void:
	search = LineEdit.new()
	search.placeholder_text = "名称 / 编号"
	search.clear_button_enabled = true
	search.add_theme_color_override("font_placeholder_color", Color("ffeaca"))
	search.text_changed.connect(_filter_changed)
	search.text_submitted.connect(func(_t): search.release_focus())
	category = OptionButton.new()
	for text in ["全部", "装备", "药水", "其他", "收藏", "提升"]:
		category.add_item(text)
	category.item_selected.connect(_filter_changed)
	clear_filters = Button.new()
	clear_filters.text = "重置"
	clear_filters.tooltip_text = "清除搜索、分类和部位筛选，返回第一页"
	clear_filters.pressed.connect(func():
		hud.bag_slot_filter = ""
		reset_filters()
		_refresh_inventory())
	matches = Label.new()
	matches.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	matches.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	space_warning = Label.new()
	space_warning.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	space_warning.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	for c in [search, category, clear_filters, matches, space_warning]:
		host.add_child(c)
		c.add_theme_font_override("font", MuTheme.body_font())
		c.add_theme_font_size_override("font_size", 12 if c in [matches, space_warning] else 14)
		c.add_theme_color_override("font_color", MuTheme.GOLD_HI)


func _refresh_controls(rect: Rect2) -> void:
	# U11: panel controls must live in _panel_host (z=16), above ShieldPanel
	# (z=15) and the _panel_layer chrome redraw — as direct hud children they
	# are painted over by the footer/header and never receive clicks.
	var host: Control = hud._panel_host if hud._panel_host != null else hud
	if expand_button == null:
		_create_filters(host)
		expand_button = Button.new()
		expand_button.name = "ExpandBag"
		expand_button.add_theme_font_size_override("font_size", 12)
		MuTheme.apply_chrome_button(expand_button, "secondary")
		for st in ["normal", "hover", "pressed", "focus", "disabled"]:
			var sb := expand_button.get_theme_stylebox(st)
			if sb != null:
				var sb2 := sb.duplicate()
				sb2.content_margin_top = 3
				sb2.content_margin_bottom = 3
				expand_button.add_theme_stylebox_override(st, sb2)
		expand_button.pressed.connect(request_expand)
		host.add_child(expand_button)
		recycle_button = Button.new()
		recycle_button.name = "RecycleBag"
		recycle_button.add_theme_font_size_override("font_size", 14)
		MuTheme.apply_chrome_button(recycle_button, "primary")
		recycle_button.pressed.connect(request_recycle)
		host.add_child(recycle_button)
		salvage_button = Button.new()
		salvage_button.text = "分解"
		MuTheme.apply_chrome_button(salvage_button, "secondary")
		salvage_button.pressed.connect(func() -> void:
			if not hud.has_node("SalvageUI"):
				hud.add_child(preload("res://scripts/ui/salvage_ui.gd").new()))
		host.add_child(salvage_button)
		page_button = Button.new()
		page_button.name = "BagPage"
		page_button.add_theme_font_size_override("font_size", 14)
		MuTheme.apply_chrome_button(page_button, "secondary")
		page_button.custom_minimum_size.y = 36
		page_button.pressed.connect(func() -> void:
			page = (page + 1) % maxi(1, ceili(GameApp.inventory.capacity / 40.0))
			_refresh_inventory())
		host.add_child(page_button)
		sort_button = Button.new()
		best_button = Button.new()
		sort_button.text = "全包评分↓"
		sort_button.tooltip_text = "整理所有页并清除筛选：评分从高到低，同分保持原顺序，空格排最后。"
		best_button.text = "一键最优"
		for btn in [sort_button, best_button]:
			MuTheme.apply_chrome_button(btn, "primary" if btn == best_button else "secondary")
			btn.add_theme_font_size_override("font_size", 13)
			host.add_child(btn)
		sort_button.pressed.connect(func() -> void:
			hud.item_detail.close()
			hud.bag_slot_filter = ""
			reset_filters()
			_refresh_inventory()
			GameApp.toast.emit("整理全部页 · 评分从高到低，同分保持原序，空格置后")
			GameApp.send_gear_score("sort"))
		best_button.pressed.connect(func() -> void:
			hud.item_detail.close()
			GameApp.send_gear_score("best"))
		for b in [sort_button, page_button, salvage_button, expand_button]:
			b.add_theme_color_override("font_color", Color("fff4cf"))
			b.add_theme_color_override("font_outline_color", Color("52200b"))
	var inv = GameApp.inventory
	expand_button.visible = hud._panel == "bag"
	for c in [search, category, clear_filters, matches, space_warning]:
		c.visible = expand_button.visible
	var filtered: bool = category.selected != 0 or not search.text.strip_edges().is_empty() or not hud.bag_slot_filter.is_empty()
	clear_filters.disabled = not filtered
	search.position = rect.position + Vector2(24, 55)
	search.size = Vector2(136, 32)
	category.position = search.position + Vector2(140, 0)
	category.size = Vector2(76, 32)
	clear_filters.position = category.position + Vector2(80, 0)
	clear_filters.size = Vector2(48, 32)
	matches.position = clear_filters.position + Vector2(52, 0)
	matches.size = Vector2(140, 16)
	space_warning.position = matches.position + Vector2(0, 16)
	space_warning.size = matches.size
	var free: int = maxi(0, inv.capacity - inv.bag.size())
	var full: bool = free == 0
	var eligible := _recycle_slots(GameApp.recycle_include_blue).size() if expand_button.visible else 0
	matches.text = "本页 %d · 共 %d 件" % [match_count, total_match_count]
	if total_match_count == 0:
		matches.text = "无匹配 · 点重置" if filtered else "背包暂无物品"
	elif match_count == 0:
		matches.text = "另页有 %d 件 · 请翻页" % total_match_count
	matches.add_theme_color_override("font_color", Color("59280f"))
	space_warning.text = "全包空余 %d / %d 格" % [free, inv.capacity]
	if free <= 2:
		var hint := "可扩容" if inv.capacity < inv.maximum else "请清理"
		if eligible > 0:
			hint = "回收可腾 %d 格" % eligible
		space_warning.text = ("已满" if full else "余 %d 格" % free) + " · " + hint
	space_warning.add_theme_color_override("font_color", Color("a0220b") if free <= 2 else Color("70421f"))
	page_button.visible = hud._panel == "bag" and inv.capacity > 40
	expand_button.position = rect.end - Vector2(176, 50)
	expand_button.size = Vector2(160, 44)
	recycle_button.visible = expand_button.visible
	recycle_button.position = expand_button.position - Vector2(108, 0)
	recycle_button.size = Vector2(104, 44)
	if recycle_button.visible:
		recycle_button.text = "回收预览 %d" % eligible
	var gain: int = mini(inv.expand_step, inv.maximum - inv.capacity)
	var price: String = "需 %d 金币" % inv.expand_cost if inv.gold >= inv.expand_cost else "还差 %d 金币" % (inv.expand_cost - inv.gold)
	expand_button.text = "%d/%d格 · 扩容 +%d\n%s" % [inv.capacity, inv.maximum, gain, price]
	expand_button.disabled = inv.capacity >= inv.maximum
	if expand_button.disabled:
		expand_button.text = "%d/%d格 · 已达上限" % [inv.capacity, inv.maximum]
	salvage_button.visible = expand_button.visible
	salvage_button.position = rect.position + Vector2(rect.size.x - 252, 8)
	salvage_button.size = Vector2(76, 44)
	page_button.position = rect.position + Vector2(rect.size.x - 172, 8)
	page_button.size = Vector2(110, 44)
	page_button.text = "翻页 %d/%d" % [page + 1, ceili(inv.capacity / 40.0)]
	sort_button.visible = expand_button.visible and inv.gear_score
	best_button.visible = sort_button.visible
	if sort_button.visible:
		sort_button.position = rect.position + Vector2(92, 8)
		best_button.position = sort_button.position + Vector2(82, 0)
		sort_button.size = Vector2(78, 44)
		best_button.size = Vector2(78, 44)
		salvage_button.position = best_button.position + Vector2(82, 0)
		salvage_button.size = Vector2(60, 44)
		page_button.position = salvage_button.position + Vector2(64, 0)
		page_button.text = "%d / %d" % [page + 1, ceili(inv.capacity / 40.0)]
		page_button.size = Vector2(72, 44)

func recycle_preview(include_blue: bool) -> Dictionary:
	return _preview_slots(_recycle_slots(include_blue))

func _preview_slots(slots: Array) -> Dictionary:
	var free_before: int = maxi(0, GameApp.inventory.capacity - GameApp.inventory.bag.size())
	var result := {"count": 0, "gold": 0, "exp": 0, "free_before": free_before, "free_after": free_before}
	for slot in slots:
		var item: Dictionary = GameApp.inventory.bag[slot]
		var id := int(item.tplId)
		var level := int(item.get("lvl", 0))
		var sell := ServerRules.sell_price(id)
		result.count += 1
		result.gold += sell
		result.exp += mini(25, 1 + level + sell / 1000)
	result.free_after = free_before + int(result.count)
	return result

func _recycle_slots(blue: bool) -> Array:
	return GameApp.inventory.batch_slots(blue).filter(func(slot): return _bag_item_matches_filter(GameApp.inventory.bag[slot], hud.bag_slot_filter))

func request_recycle() -> void:
	var blue: bool = GameApp.recycle_include_blue
	var slots := _recycle_slots(blue)
	var preview := _preview_slots(slots)
	if slots.is_empty():
		var reason := "当前筛选下没有可回收的白装或蓝装" if blue else "当前筛选下没有可回收的白装（+0 至 +6）"
		GameApp.toast.emit(reason + (" · 可重置筛选" if not clear_filters.disabled else " · 收藏及特殊词条受保护"))
		return
	if confirm != null:
		confirm.queue_free()
	var snapshot: Dictionary = GameApp.inventory.bag.duplicate(true)
	confirm = ConfirmationDialog.new()
	confirm.title = "回收预览 · 当前筛选的所有页"
	var high := 0
	var here := 0
	for slot in slots:
		if int(slot) / 40 == page:
			here += 1
		if int(snapshot[slot].get("lvl", 0)) >= 7:
			high += 1
	var scope := "白装 +0～6：%d 件   ·   " % (slots.size() - high)
	scope += "蓝装 +7 以上：%d 件" % high if blue else "不含蓝装（+7 以上）"
	var label := category.get_item_text(category.selected)
	var query := search.text.strip_edges()
	if not query.is_empty():
		label += "「%s」" % (query.left(5) + "…" if query.length() > 6 else query)
	if not hud.bag_slot_filter.is_empty():
		label = "部位筛选"
	scope = "%s   ·   本页 %d 件 + 其他页 %d 件\n" % [label, here, slots.size() - here] + scope
	preload("res://scripts/ui/bag_preview.gd").fill(confirm, scope, slots, preview.gold, preview.exp, int(preview.free_before), int(preview.free_after))
	confirm.ok_button_text = "确认回收 %d 件" % slots.size()
	confirm.cancel_button_text = "取消"
	confirm.confirmed.connect(func() -> void:
		if blue != GameApp.recycle_include_blue or snapshot != GameApp.inventory.bag or slots != _recycle_slots(blue):
			GameApp.toast.emit("背包已变化，请重新确认")
			return
		GameApp.send_batch(slots, blue))
	hud.add_child(confirm)
	confirm.popup_centered(Vector2i(440, 304))

func request_expand() -> void:
	if confirm != null:
		confirm.queue_free()
	confirm = ConfirmationDialog.new()
	confirm.title = "背包扩容"
	var inv = GameApp.inventory
	var capacity: int = inv.capacity
	var target := mini(capacity + inv.expand_step, inv.maximum)
	var cost: int = inv.expand_cost
	var free: int = capacity - inv.bag.size()
	var balance: int = inv.gold - cost
	confirm.dialog_text = "容量 %d → %d 格（上限 %d）\n空余 %d → %d 格\n费用 %d 金币 · 持有 %d\n" % [capacity, target, inv.maximum, free, free + target - capacity, cost, inv.gold]
	confirm.dialog_text += "购买后剩余 %d 金币" % balance if balance >= 0 else "还差 %d 金币，可先回收装备。" % -balance
	confirm.ok_button_text = "确认扩容" if balance >= 0 else "金币不足"
	confirm.get_ok_button().disabled = balance < 0 or target <= capacity
	confirm.cancel_button_text = "取消"
	confirm.confirmed.connect(func() -> void:
		var next_capacity := mini(inv.capacity + inv.expand_step, inv.maximum)
		if (balance < 0 or target <= capacity or inv.gold < cost or inv.expand_cost != cost
				or inv.capacity != capacity or next_capacity != target):
			GameApp.toast.emit("扩容条件已变化，请重新确认")
			return
		GameApp.send_expand_bag())
	hud.add_child(confirm)
	confirm.popup_centered(Vector2i(360, 190))
