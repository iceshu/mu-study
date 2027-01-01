extends VBoxContainer
## Non-interactive contents shared by the tracker and journal row buttons.
const MU = preload("res://scripts/ui/mu_theme.gd")

var route: Label

func _init(button: Button, state: QuestState, id: int, compact := false, chapter := {}) -> void:
	button.add_child(self)
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	offset_left = 10
	offset_right = -10
	alignment = BoxContainer.ALIGNMENT_CENTER
	add_theme_constant_override("separation", 3)
	var line := HBoxContainer.new()
	line.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(line)
	var main := not chapter.is_empty()
	var active := main or (state.quests.has(id) and not state.is_finished(id))
	var count := Vector2i(GameApp.story.count, chapter.goal) if main else state.total(id)
	var ready := active and count.y > 0 and count.x >= count.y
	var title := Label.new()
	title.text = ("%02d · %s" % [chapter.id, chapter.title]) if main else str(state.definition(id).get("name", id))
	title.clip_text = true
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", MU.FS_SMALL if compact else MU.FS_BODY)
	title.add_theme_color_override("font_color", MU.GOLD_HI if ready else MU.TEXT_MAIN)
	line.add_child(title)
	var badge := Label.new()
	badge.add_theme_font_size_override("font_size", MU.FS_SMALL if compact else MU.FS_BODY)
	badge.add_theme_color_override("font_color", MU.TEXT_MUTED if not main and state.is_finished(id) else MU.TEXT_GOLD)
	line.add_child(badge)
	if compact:
		add_theme_constant_override("separation", 0)
		route = Label.new()
		route.clip_text = true
		route.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		route.add_theme_font_size_override("font_size", MU.FS_TINY)
		route.add_theme_color_override("font_color", MU.TEXT_GOLD)
		add_child(route)
	if not active:
		badge.text = state.status_text(id)
		return
	badge.text = ("可交  " if ready and not main else "") + "%d/%d" % [count.x, count.y]
	var bar := ProgressBar.new()
	bar.mouse_filter = MOUSE_FILTER_IGNORE
	bar.show_percentage = false
	bar.max_value = maxi(count.y, 1)
	bar.value = count.x
	bar.custom_minimum_size.y = 4
	bar.add_theme_stylebox_override("background", MU._flat_box(Color("100e0b"), Color.TRANSPARENT, 0, 2, 0, 0))
	bar.add_theme_stylebox_override("fill", MU._flat_box(MU.GOLD if ready else MU.GOLD_DIM, Color.TRANSPARENT, 0, 2, 0, 0))
	add_child(bar)
	if ready:
		var pulse := bar.create_tween().set_loops().set_trans(Tween.TRANS_SINE)
		pulse.tween_property(bar, "modulate:a", 0.48, 0.85)
		pulse.tween_property(bar, "modulate:a", 1.0, 0.85)
