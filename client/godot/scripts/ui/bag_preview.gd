extends RefCounted

static func fill(dialog: ConfirmationDialog, scope: String, slots: Array, gold: int, xp := 0, free_before := -1, free_after := -1) -> void:
	var box := VBoxContainer.new()
	dialog.add_child(box)
	var heading := Label.new()
	heading.text = scope
	box.add_child(heading)
	var list := RichTextLabel.new()
	list.custom_minimum_size.y = 116
	list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list.text = GameApp.inventory.batch_names(slots)
	list.add_theme_color_override("default_color", Color("efddbb"))
	box.add_child(list)
	var total := Label.new()
	total.text = "共 %d 件    金币 +%d" % [slots.size(), gold]
	if xp:
		total.text += "    经验 +%d" % xp
	if free_before >= 0:
		total.text += "\n空余格 %d → %d" % [free_before, free_after]
	total.add_theme_color_override("font_color", Color("ffda81"))
	box.add_child(total)
	var note := Label.new()
	note.text = "已排除收藏、幸运与特殊词条。操作不可撤销。"
	box.add_child(note)
