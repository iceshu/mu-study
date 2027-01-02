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
var stipend: Button
var recap: Button
var replay: Button
var options: Array[Button] = []
var selected := 0
var speaker := ""
var pan := 0.0
var cinematic := false
var reviewing := false
var recap_page := 0
var chapter := {}
var page := 0
var art: Texture2D
var preview := Label.new()
const JADE := Color("93e5c2")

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
	panel.add_child(preview)
	preview.position = Vector2(280, 294)
	preview.add_theme_font_override("font", MuTheme.body_font())
	preview.add_theme_font_size_override("font_size", 16)
	preview.add_theme_color_override("font_color", MUTED)
	recap = _button("上章回顾", 428, 6, 132)
	recap.pressed.connect(func():
		reviewing = not reviewing
		recap_page = 0
		_show_page(page))
	replay = _button("重读对话", 636, 183, 120)
	replay.pressed.connect(func(): _show_page(0))
	skip = _button("仅跳过对话", 500, 183, 127)
	advance = _button("下一句", 636, 183, 120)
	claim = _button("领取奖励", 606, 248, 150)
	stipend = _button("补领旅费", 502, 183, 124)
	stipend.pressed.connect(_finish_scene)
	skip.pressed.connect(_finish_scene)
	advance.pressed.connect(func():
		if reviewing:
			recap_page += 1
			reviewing = recap_page < GameApp.story.previous.lines.size()
			_show_page(page)
		elif page + 1 == chapter.lines.size():
			_finish_scene()
		else:
			_show_page(page + 1))
	claim.pressed.connect(func():
		if not claim.disabled: GameApp.request_story(int(chapter.id), selected))
	for i in 2:
		var option := _button("", 280 + i * 242, 106, 232)
		option.size.y = 68
		option.pressed.connect(_choose.bind(i + 1))
		options.append(option)
	GameApp.story_changed.connect(_sync)
	_sync()
	GameApp.request_story()

func _scene_due() -> bool:
	return GameApp.story.has("sceneGold") and not GameApp.story.get("scenePaid", false)

func _finish_scene() -> void:
	if reviewing or chapter.is_empty(): return
	if _scene_due(): GameApp.settle_story_scene(int(chapter.id))
	_show_page(chapter.lines.size())

func _choose(number: int) -> void:
	selected = number
	_show_page(page)

func _process(delta: float) -> void:
	if cinematic and pan < 1.0:
		pan = minf(1.0, pan + delta / 9.0)
		panel.queue_redraw()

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
	recap.visible = GameApp.story.has("previous")
	var changed := previous != int(chapter.get("id", 0))
	if changed:
		selected = 0
		pan = 0.0
	if changed or not recap.visible:
		reviewing = false
	var start := chapter.lines.size() as int if not chapter.is_empty() and GameApp.story.get("scenePaid", false) else 0
	_show_page(start if changed else page)

func _show_page(index: int) -> void:
	page = index
	var shown: Dictionary = GameApp.story.previous if reviewing else chapter
	var region := str(shown.get("map", "lorencia"))
	var image := "login_backdrop" if region == "lorencia" else "loading_" + region
	art = load("res://assets/ui/backdrops/%s.jpg" % image)
	recap.text = "返回当前" if reviewing else "上章回顾"
	var reading: bool = not chapter.is_empty() and page < chapter.lines.size()
	skip.visible = reading and not reviewing
	skip.text = "跳过并领旅费" if _scene_due() else "仅跳过对话"
	advance.visible = reading or reviewing
	claim.visible = not reviewing and not chapter.is_empty()
	replay.visible = claim.visible and not reading
	stipend.visible = replay.visible and _scene_due()
	if reviewing:
		speech.text = shown.lines[recap_page]
		advance.text = "下一句" if recap_page + 1 < shown.lines.size() else "结束回顾"
	elif chapter.is_empty():
		speech.text = GameApp.story.get("ending", {}).get("text", GameApp.story.get("previous", {}).get("outcome", "酒馆门前的铃又响了。\n这一次，推门的人是伊芙。"))
	elif reading:
		speech.text = chapter.lines[page]
		advance.text = "下一句" if page+1 < chapter.lines.size() else "结束对话"
	else:
		speech.text = _guidance()
	speaker = shown.get("speaker", "")
	cinematic = advance.visible and int(shown.get("id", 0)) > 20
	if cinematic and speech.text.contains("｜"):
		speaker = speech.text.get_slice("｜", 0)
		speech.text = speech.text.get_slice("｜", 1)
	speech.position = Vector2(42, 218) if cinematic else Vector2(280, 112)
	speech.size = Vector2(690, 60) if cinematic else Vector2(470, 72)
	advance.position.y = 294 if cinematic else 183
	skip.position.y = advance.position.y
	var fork := chapter.has("choices")
	var choosing := replay.visible and fork
	for i in options.size():
		var b := options[i]
		b.visible = choosing
		if choosing:
			var opt: Dictionary = chapter.choices[i]
			b.text = ("◆ " if selected == i + 1 else "") + opt.label + "\n%s ×%d" % [opt.name, opt.amount]
			if opt.has("friend"):
				b.text = ("◆ " if selected == i + 1 else "") + opt.label + " · " + opt.friend + " +1\n%s ×%d" % [opt.name, opt.amount]
				if opt.has("gift"): b.text += "  赠 ×%d" % opt.gift
			PanelSkin.chip(b, selected == i + 1)
	speech.visible = not choosing
	claim.visible = claim.visible and not cinematic
	preview.visible = claim.visible
	if claim.visible:
		preview.text = _unlock_preview()
		var remaining := maxi(0, chapter.goal - GameApp.story.count)
		claim.disabled = remaining > 0 or reading
		claim.text = "还差 %d" % remaining if remaining else ("结束对话后领取" if reading else "领取奖励")
		if choosing:
			claim.disabled = remaining > 0 or selected == 0
			if not remaining: claim.text = "确认并领取" if selected else "请先选择"
		if stipend.visible:
			claim.disabled = true
			claim.text = "请先领取旅费"
		PanelSkin.chip(claim, not claim.disabled)
	panel.queue_redraw()

func _guidance() -> String:
	var remaining := maxi(0, chapter.goal - GameApp.story.count)
	if chapter.get("kind") == "collect":
		return ("已备齐。" if not remaining else "背包还缺 %d 件。" % remaining) + "领奖时核对背包，不扣除物品。"
	if not remaining:
		return "目标已达成，领取奖励后继续旅程。"
	if chapter.get("kind") == "kill":
		return "在%s%s，还需击败 %d 只。" % [chapter.region, chapter.objective, remaining]
	return "前往%s · %s" % [chapter.region, chapter.objective]

func _unlock_preview() -> String:
	if chapter.has("choices") and chapter.choices[0].has("finale"):
		return "取名者的好感决定结局 · 确认后锁定\n伊芙  /  %s        鼓手  /  %s" % [chapter.choices[0].finale, chapter.choices[1].finale]
	if GameApp.story.has("routes"):
		var routes: Array = GameApp.story.routes
		return "选择决定下章路线 · 确认后不可更改\n左  /  %s        右  /  %s" % routes
	if not GameApp.story.has("next"):
		return "终章 · 领奖后阅读尾声" if chapter.id == GameApp.story.total else ""
	var hint: Dictionary = GameApp.story.next
	var task := str(hint.objective)
	if hint.goal > 1: task += " ×%d" % hint.goal
	var reward: String = "    +%d 金币" % hint.gold if hint.has("gold") else ""
	return "领奖解锁  /  第 %02d 章  %s%s\n%s · %s" % [chapter.id + 1, hint.title, reward, hint.region, task]

func _text(x: int, y: int, s: String, px: int, ink: Color) -> void:
	panel.draw_string(MuTheme.body_font(), Vector2(x,y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, ink)

func _paint() -> void:
	PanelSkin.draw_window(panel, Rect2(Vector2.ZERO,panel.size))
	var state := GameApp.story
	if state.is_empty(): return
	_text(24, 39, "主线  /  暮钟之誓", 23, GOLD)
	_text(582, 36, "已完成  %02d / %02d" % [state.completed,state.total], 16, MUTED)
	for i in int(state.total):
		var segment := Rect2(210 + i*7, 26, 5, 10)
		panel.draw_rect(segment, GOLD if i < state.completed else Color("55462d"))
		if i == state.completed:
			panel.draw_rect(segment, JADE, false, 1)
	var shown: Dictionary = state.previous if reviewing else chapter
	if cinematic:
		_paint_scene(shown)
		return
	var rect := Rect2(22, 72, 234, 270)
	var crop := Vector2(art.get_height() * rect.size.aspect(), art.get_height())
	panel.draw_texture_rect_region(art, rect, Rect2((art.get_size()-crop)/2, crop))
	panel.draw_rect(Rect2(22, 245, 234, 97), Color("120d08d9"))
	if state.has("bonds"):
		panel.draw_rect(Rect2(22, 72, 234, 86), Color("080e16df"))
		_text(38, 98, "同行好感  /  二级起赠礼", 15, GOLD)
		for i in 2:
			_text(38, 122 + i*23, ["伊芙", "小鼓手"][i], 16, IVORY)
			for j in 3:
				panel.draw_rect(Rect2(112+j*43, 112+i*23, 36, 7), JADE if j < state.bonds[i] else Color("514533"))
	panel.draw_rect(rect, Color("b99552"), false, 1)
	_text(38, 274, "终章  /  尾声" if shown.is_empty() else "第 %02d 章  /  %s" % [shown.id, shown.region], 16, GOLD)
	_text(38, 315, shown.get("title", "归来的人"), 24, IVORY)
	panel.draw_rect(Rect2(280, 236, 476, 1), Color("806334"))
	if reviewing:
		_text(280, 96, "回顾  /  " + shown.speaker, 20, GOLD)
		_text(280, 212, "对话   %02d / %02d" % [recap_page+1, shown.lines.size()], 16, MUTED)
		_text(280, 280, "已完成    " + shown.objective, 18, IVORY)
		_text(280, 325, "+%d 金币    %s" % [shown.gold, shown.get("decision", "奖励已领取")], 17, GOLD)
		return
	if chapter.is_empty():
		_text(280, 96, "结局  /  " + state.ending.title if state.has("ending") else "全篇完成", 21, GOLD)
		_text(280, 274, "全部章节奖励已领取", 18, JADE)
		if state.has("ending"): _text(280, 313, state.previous.decision, 17, GOLD)
		return
	_text(280, 96, "选择回应  /  额外奖励" if options[0].visible else (chapter.speaker if advance.visible else "章节目标"), 20, GOLD)
	if advance.visible:
		_text(280, 201, "对话   %02d / %02d" % [page+1, chapter.lines.size()], 16, MUTED)
		_text(280, 224, "跳过不影响目标进度，可重读", 15, MUTED)
	else:
		var hint := "已达成 · 可领奖" if not claim.disabled else "进行中 · 完成目标后领取"
		if options[0].visible and not selected: hint = "请选择一项 · 领取后锁定"
		if stipend.visible: hint = "待领取旅费  +%d" % state.sceneGold
		_text(280, 212, hint, 17, JADE if not claim.disabled else MUTED)
	_text(280, 260, "%s    %d / %d" % [chapter.objective, state.count, chapter.goal], 17, IVORY)
	panel.draw_rect(Rect2(280, 277, 146, 6), Color("55462d"))
	var ratio := clampf(float(state.count) / chapter.goal, 0, 1)
	panel.draw_rect(Rect2(280, 277, 146 * ratio, 6), JADE)
	_text(444, 286, "本章 +%d 金币" % chapter.gold, 17, GOLD)

func _paint_scene(shown: Dictionary) -> void:
	var frame := Rect2(14, 60, 756, 226)
	var crop := Vector2(art.get_width() * 0.91, art.get_width() * 0.91 / frame.size.aspect())
	var start := (art.get_size() - crop) * Vector2(pan, 0.48)
	panel.draw_texture_rect_region(art, frame, Rect2(start, crop))
	for i in 64:
		panel.draw_rect(Rect2(14, 126 + i * 2.5, 756, 2.5), Color(0.02, 0.03, 0.06, smoothstep(0, 47, i) * 0.9))
	panel.draw_rect(frame, Color("b99552"), false, 1)
	panel.draw_rect(Rect2(15, 61, 315, 39), Color("080b13ce"))
	_text(32, 88, "第 %02d 章   /   %s    ·    %s" % [shown.id, shown.title, shown.region], 17, GOLD)
	_text(42, 205, speaker, 22, GOLD)
	_text(35, 323, "回顾" if reviewing else "过场", 17, JADE)
	_text(94, 323, "%02d  /  %02d" % [(recap_page if reviewing else page) + 1, shown.lines.size()], 17, MUTED)
	if reviewing:
		_text(195, 323, shown.get("decision", "已完成 · " + shown.objective), 16, GOLD)
	else:
		if GameApp.story.has("sceneGold"):
			var status := "看完或跳过均可领" if _scene_due() else "已领取 · 重读不重复发放"
			_text(180, 323, "旅费 +%d  ·  %s" % [GameApp.story.sceneGold, status], 16, GOLD)
		else:
			_text(195, 323, "%s   %d/%d" % [shown.objective, GameApp.story.count, shown.goal], 16, IVORY)
