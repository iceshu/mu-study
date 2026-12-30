extends Control

const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const GOLD := Color("ffda87")
const IVORY := Color("fff1d8")
const MUTED := Color("cebd9e")
var panel := Control.new()
var speech := Label.new()
var skip: Button
var advance: Button
var claim: Button
var chapter := {}
var page := 0
var art: Texture2D

func _ready() -> void:
	z_index = 23
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(panel)
	panel.size = Vector2(784, 364)
	panel.draw.connect(_paint)
	resized.connect(_fit)
	_fit()
	var close := _button("关闭", 716, 6, 54)
	MuTheme.apply_close_button(close)
	close.pressed.connect(queue_free)
	panel.add_child(speech)
	speech.position = Vector2(280, 112)
	speech.size = Vector2(470, 72)
	speech.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	speech.add_theme_font_override("font", MuTheme.body_font())
	speech.add_theme_font_size_override("font_size", 19)
	speech.add_theme_color_override("font_color", IVORY)
	skip = _button("跳过对话", 517, 183, 110)
	advance = _button("下一句", 636, 183, 120)
	claim = _button("领取奖励", 616, 298, 140)
	skip.pressed.connect(func(): _show_page(chapter.lines.size()))
	advance.pressed.connect(func(): _show_page(page + 1))
	claim.pressed.connect(func(): GameApp.request_story(chapter.id))
	GameApp.story_changed.connect(_sync)
	_sync()
	GameApp.request_story()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("070504a8"))

func _fit() -> void:
	panel.scale = Vector2.ONE * minf(1, minf((size.x-12)/784, (size.y-10)/364))
	panel.position = ((size - panel.size * panel.scale) * 0.5).floor()
	queue_redraw()

func _button(caption: String, x: int, y: int, w: int) -> Button:
	var b := Button.new()
	panel.add_child(b)
	PanelSkin.chip(b)
	b.text = caption
	b.position = Vector2(x,y)
	b.size = Vector2(w,44)
	b.add_theme_font_override("font", MuTheme.body_font())
	b.add_theme_font_size_override("font_size", 16)
	return b

func _sync() -> void:
	if GameApp.story.is_empty():
		queue_free()
		return
	var previous := int(chapter.get("id", 0))
	chapter = GameApp.story.chapter if GameApp.story.chapter != null else {}
	var region := str(chapter.get("map", "lorencia"))
	var image := "login_backdrop" if region == "lorencia" else "loading_" + region
	art = load("res://assets/ui/backdrops/%s.jpg" % image)
	_show_page(page if previous == int(chapter.get("id", 0)) else 0)

func _show_page(index: int) -> void:
	page = index
	var reading: bool = not chapter.is_empty() and page < chapter.lines.size()
	skip.visible = reading
	advance.visible = reading
	claim.visible = not chapter.is_empty()
	if chapter.is_empty():
		speech.text = "酒馆门前的铃又响了。\n这一次，推门的人是伊芙。"
	elif reading:
		speech.text = chapter.lines[page]
		advance.text = "下一句" if page+1 < chapter.lines.size() else "结束对话"
	else:
		speech.text = "目标已达成，领取奖励后继续旅程。" if GameApp.story.count >= chapter.goal else "前往%s · %s" % [chapter.region, chapter.objective]
	if claim.visible:
		claim.disabled = GameApp.story.count < chapter.goal or reading
		claim.text = "目标未完成" if GameApp.story.count < chapter.goal else "领取奖励"
		PanelSkin.chip(claim, not claim.disabled)
	panel.queue_redraw()

func _text(x: int, y: int, s: String, px: int, ink: Color) -> void:
	panel.draw_string(MuTheme.body_font(), Vector2(x,y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, ink)

func _paint() -> void:
	PanelSkin.draw_window(panel, Rect2(Vector2.ZERO,panel.size))
	var state := GameApp.story
	if state.is_empty(): return
	_text(24, 39, "主线  /  暮钟之誓", 23, GOLD)
	_text(582, 36, "已完成  %02d / %02d" % [state.completed,state.total], 16, MUTED)
	var rect := Rect2(22, 72, 234, 270)
	var crop := Vector2(art.get_height() * rect.size.aspect(), art.get_height())
	panel.draw_texture_rect_region(art, rect, Rect2((art.get_size()-crop)/2, crop))
	panel.draw_rect(Rect2(22, 245, 234, 97), Color("120d08d9"))
	panel.draw_rect(rect, Color("b99552"), false, 1)
	_text(38, 274, "终章  /  尾声" if chapter.is_empty() else "第 %02d 章  /  %s" % [chapter.id, chapter.region], 16, GOLD)
	_text(38, 315, chapter.get("title", "归来的人"), 24, IVORY)
	for i in int(state.total):
		panel.draw_rect(Rect2(280 + i*24, 241, 20, 4), GOLD if i < state.completed else Color("55462d"))
	if chapter.is_empty():
		_text(280, 96, "全篇完成", 21, GOLD)
		return
	_text(280, 96, chapter.speaker if advance.visible else "章节目标", 20, GOLD)
	if advance.visible: _text(280, 212, "对话   %02d / %02d" % [page+1, chapter.lines.size()], 16, MUTED)
	_text(280, 280, "%s    %d / %d" % [chapter.objective, state.count, chapter.goal], 18, IVORY)
	_text(280, 329, "章节奖励    +%d 金币" % chapter.gold, 18, GOLD)
