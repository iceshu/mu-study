extends VBoxContainer

const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const Palette = preload("res://scripts/ui/mu_theme.gd")
var family := OptionButton.new()
var piece := OptionButton.new()
var quality := OptionButton.new()
var potions := Button.new()
var summary := Label.new()
var streaks := VBoxContainer.new()
var last: Dictionary = {}

func _ready() -> void:
	add_theme_constant_override("separation", 5)
	family.add_item("不追踪", 0)
	for id in ServerRules.SETS:
		family.add_item(ServerRules.SETS[id].name, id)
	for title in ["全部装备", "跳过白装", "仅卓越或 +7 以上"]:
		quality.add_item(title)
	_row("首领定向", family, piece)
	_row("自动拾取", quality, potions)
	family.item_selected.connect(func(_i):
		_fill_pieces(0)
		_save())
	piece.item_selected.connect(func(_i): _save())
	quality.item_selected.connect(func(_i): _save())
	potions.toggle_mode = true
	potions.pressed.connect(_save)
	for label in [summary, Label.new()]:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.add_theme_color_override("font_color", Palette.TEXT_GOLD if label == summary else Palette.TEXT_SUB)
		label.add_theme_font_size_override("font_size", Palette.FS_SMALL)
		add_child(label)
		if label != summary:
			label.text = "目标套装与翅膀不受装备过滤限制。宠物同用此规则，挂机可再过滤，手拾不限。"
	add_child(streaks)
	GameApp.inventory.changed.connect(_refresh)
	_refresh()

func _row(title: String, left: Button, right: Button) -> void:
	var row := HBoxContainer.new()
	add_child(row)
	var label := Label.new()
	label.text = title
	label.custom_minimum_size.x = 86
	label.add_theme_color_override("font_color", Palette.TEXT_MAIN)
	row.add_child(label)
	for button in [left, right]:
		button.custom_minimum_size.y = 44
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		button.clip_text = true
		if button is OptionButton:
			button.fit_to_longest_item = false
		PanelSkin.chip(button, false)
		row.add_child(button)

func _fill_pieces(target: int) -> void:
	piece.clear()
	var id := family.get_selected_id()
	for item in ServerRules.ITEMS.values():
		if id > 0 and int(item.get("setId", 0)) == id and item.get("slot") in ["helmet", "armor", "pants", "gloves", "boots"]:
			piece.add_item(item.name, item.tplId)
			if item.tplId == target:
				piece.select(piece.item_count - 1)
	piece.disabled = piece.item_count == 0
	if piece.disabled:
		piece.add_item("选择套装后开启", 0)

func _save() -> void:
	GameApp.save_loot_rules(piece.get_selected_id(), quality.selected, potions.button_pressed)
	# Display only server-confirmed preferences, including after a disconnect.
	last = {}
	_refresh()

func _refresh() -> void:
	var data: Dictionary = GameApp.inventory.loot
	if data == last and not data.is_empty(): return
	last = data.duplicate(true)
	var target := int(data.get("target", 0))
	var id := int(ServerRules.item_data(target).get("setId", 0))
	family.select(maxi(0, family.get_item_index(id)))
	_fill_pieces(target)
	quality.select(int(data.get("filter", 0)))
	potions.button_pressed = data.get("skipPotions", false)
	potions.text = "跳过药水" if potions.button_pressed else "拾取药水"
	for button in [family, quality, potions]: button.disabled = data.is_empty()
	for child in streaks.get_children(): child.queue_free()
	if data.is_empty():
		summary.text = "连接服务器后可设置角色掉落规则"
		return
	var every := int(data.every)
	summary.text = "每次击杀首领有 %d%% 额外入包，同一首领第 %d 次必得。换目标保留进度，满包顺延。" % [int(data.chance), every]
	var misses: Dictionary = data.misses
	var ids := misses.keys()
	ids.sort_custom(func(a, b): return misses[a] > misses[b])
	if ids.is_empty():
		var hint := Label.new()
		hint.text = "选择套装与部位，开启首领追踪" if target == 0 else "尚无未命中记录 · 各首领独立累计"
		streaks.add_child(hint)
	for key in ids:
		var row := HBoxContainer.new()
		streaks.add_child(row)
		var boss := Label.new()
		boss.text = ServerRules.MONSTER_NAMES.get(str(key), "首领 #%s" % key)
		boss.size_flags_horizontal = SIZE_EXPAND_FILL
		boss.clip_text = true
		row.add_child(boss)
		var n := int(misses[key])
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.max_value = every
		bar.value = n
		bar.custom_minimum_size = Vector2(122, 10)
		bar.size_flags_vertical = SIZE_SHRINK_CENTER
		for part in ["background", "fill"]:
			var box := StyleBoxFlat.new()
			box.bg_color = Color("213145") if part == "background" else Color("edb85d")
			box.set_corner_radius_all(4)
			bar.add_theme_stylebox_override(part, box)
		row.add_child(bar)
		var count := Label.new()
		count.custom_minimum_size.x = 132
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		count.text = "%d / %d   %s" % [n, every, "已暂停" if not target else ("下次必得" if n + 1 >= every else "追踪中")]
		count.add_theme_color_override("font_color", Palette.TEXT_GOLD if n + 1 >= every else Palette.TEXT_SUB)
		row.add_child(count)
