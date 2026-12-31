extends Control

const MU = preload("res://scripts/ui/mu_theme.gd")
const DESIGN := Vector2(800, 360)
const GOLD := Color("f5cf80")
const DIM := Color("b9ab95")
const EDGE := Color("846135")
const TASKS := {"kill":"击败怪物", "enhance":"尝试强化装备", "recycle":"回收装备", "event":"通关活动或组队副本", "guild":"战盟频道发言"}
var panel := Control.new()
var state := {}
var confirming := false
var notice := "正在获取任务…"
var claim := Button.new()
var skip := Button.new()
var season := Button.new()

func _ready() -> void:
	name = "ChainUI"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	panel.mouse_filter = MOUSE_FILTER_STOP
	panel.size = DESIGN
	add_child(panel)
	panel.draw.connect(_paint)
	resized.connect(_fit)
	_fit()
	var close := Button.new()
	close.text = "✕"
	MU.apply_close_button(close)
	close.position = Vector2(739, 10)
	close.size = Vector2(44,44)
	close.pressed.connect(queue_free)
	panel.add_child(close)
	season.text = "任务链赛季"
	season.position = Vector2(24, 290)
	season.size = Vector2(180, 48)
	season.add_theme_font_size_override("font_size", 16)
	season.pressed.connect(_open_season)
	panel.add_child(season)
	for b in [skip, claim]:
		b.position = Vector2(447 if b == skip else 620, 290)
		b.size = Vector2(156, 48)
		b.focus_mode = FOCUS_NONE
		b.add_theme_font_size_override("font_size", 16)
		b.add_theme_color_override("font_color", GOLD)
		b.add_theme_color_override("font_disabled_color", DIM)
		for key in ["normal", "hover", "pressed", "disabled"]:
			var box := StyleBoxFlat.new()
			box.bg_color = Color("241d17" if b == skip else "81451c") if key != "disabled" else Color("201f20")
			box.border_color = GOLD if key == "hover" else EDGE
			box.set_border_width_all(1)
			box.set_corner_radius_all(5)
			b.add_theme_stylebox_override(key,box)
		panel.add_child(b)
		b.hide()
	skip.pressed.connect(_skip)
	claim.pressed.connect(_claim)
	GameApp.chain_changed.connect(_update)
	if not GameApp.request_chain():
		notice = "连接服务器后查看任务链"

func _fit() -> void:
	panel.scale = Vector2.ONE * minf(1.38, minf((size.x-16)/DESIGN.x, (size.y-16)/DESIGN.y))
	panel.position = (size - DESIGN * panel.scale) / 2

func _claim() -> void:
	if confirming:
		_update(state)
	else:
		_submit("claim")

func _skip() -> void:
	if confirming:
		_submit("skip")
	else:
		confirming = true
		notice = "跳过不领奖，且失去今日连环额外奖励。"
		skip.text = "确认扣费 %d" % state.skip
		claim.text = "取消"
		claim.disabled = false
		panel.queue_redraw()

func _open_season() -> void:
	GameApp.request_chain("season")
	var ui := preload("res://scripts/ui/countseason_ui.gd").new()
	ui.kind = ui.Kind.CHAIN
	ui.name = "ChainSeasonBoard"
	get_parent().add_child(ui)

func _submit(action: String) -> void:
	if not GameApp.request_chain(action, state.date, int(state.done)+1):
		_update(state)
		notice = "未连接服务器"

func _update(data: Dictionary) -> void:
	confirming = false
	state = data
	notice = data.get("msg", "")
	panel.queue_redraw()
	var active: bool = data.get("rings") is Array and data.done < 10
	skip.visible = active
	claim.visible = active
	if not active:
		return
	var complete: bool = data.count >= data.rings[int(data.done)].target
	claim.text = "领取奖励" if complete else "进行中"
	claim.disabled = not complete
	skip.text = "跳过 · %d 金币" % data.skip
	skip.disabled = complete
	if notice.is_empty():
		notice = "持有金币  %d    ·    跳过本环无奖励" % data.gold

func _text(s: String, x: int, y: int, px: int, color := GOLD, width := -1) -> void:
	var font := MU.title_font() if px >= 22 else MU.body_font()
	panel.draw_string(font, Vector2(x,y),s,HORIZONTAL_ALIGNMENT_CENTER if width > 0 else HORIZONTAL_ALIGNMENT_LEFT,width,px,color)

func _paint() -> void:
	var frame := Rect2(Vector2.ZERO, DESIGN)
	panel.draw_rect(frame, Color("100f10"))
	panel.draw_rect(frame, EDGE, false, 2)
	panel.draw_rect(frame.grow(-6), Color("503c25"), false)
	_text("每日任务链", 27, 42, 26)
	_text("北京时 00:00 重置", 568, 37, 15, DIM)
	_text(notice, 28, 320, 16, GOLD if confirming else DIM)
	if not state.get("rings") is Array:
		return
	var n := int(state.done)
	var mask := int(state.skipped)
	_text("已完成  %d / 10" % n, 193, 38, 16, DIM)
	panel.draw_line(Vector2(62,90), Vector2(737,90), EDGE, 2)
	for i in 10:
		var pos := Vector2(62+75*i,90)
		var missed := (mask & (1 << i)) != 0
		var ink := DIM if i > n or missed else GOLD
		if i == n:
			panel.draw_arc(pos, 26, 0, TAU, 48, GOLD, 2, true)
		panel.draw_circle(pos, 21, Color("975421") if i == n else Color("28201b"))
		panel.draw_arc(pos, 21, 0, TAU, 48, ink if i <= n else EDGE, 1, true)
		_text(str(i+1), int(pos.x)-22, 97, 18, ink, 44)
		_text("跳过" if missed else ("已领" if i<n else ("当前" if i==n else TASKS[state.rings[i].kind].left(2))), int(pos.x)-32, 137, 14, ink, 64)
	for rect in [Rect2(24,156,455,116), Rect2(491,156,285,116)]:
		panel.draw_rect(rect, Color("211c18"))
		panel.draw_rect(rect, EDGE, false)
	_text("十环连奖", 512, 187, 19)
	_text("金币 +%d" % state.bonus, 512, 221, 24, DIM if mask else GOLD)
	_text("今日已跳环，额外奖励失效" if mask else ("额外奖励已发放" if n==10 else "不跳环，领取末环时额外获得"),512,252,15,DIM)
	if n == 10:
		_text("今日十环已结束", 48, 208, 24)
		_text("明日再来挑战", 48, 242, 16, DIM)
		return
	var r: Dictionary = state.rings[n]
	_text("第 %d 环  ·  %s" % [n+1,TASKS[r.kind]], 44, 194, 22)
	_text("%d / %d" % [state.count,r.target], 378, 192, 17)
	panel.draw_rect(Rect2(45,210,410,7), Color("080808"))
	panel.draw_rect(Rect2(45,210,410*float(state.count)/r.target,7), GOLD)
	_text("金币 +%d       经验 +%d" % [r.gold,r.exp], 44, 252, 18, MU.TEXT_MAIN)
