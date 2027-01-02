extends Control

const MU = preload("res://scripts/ui/mu_theme.gd")
const STYLE = preload("res://scripts/ui/hud_panel_style.gd")
const SIZE := Vector2(808, 362)
const BRASS := Color("967141")
const PIPS := [[], [4], [0,8], [0,4,8], [0,2,6,8], [0,2,4,6,8], [0,2,3,5,6,8]]
var panel := Control.new()
var state := {}
var selected := 0
var bets: Array[Button] = []
var roll := Button.new()
var balance: Label
var progress: Label
var result: Label
var rules: Label
var preview: Label
var nets: Array[Label] = []
var recap: Label
var history: Array[Label] = []

func _ready() -> void:
	name = "DiceUI"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	panel.size = SIZE
	panel.draw.connect(_table)
	add_child(panel)
	resized.connect(_fit)
	_fit()
	_label("酒馆骰局", Rect2(18, 6, 120, 44), 23, MU.TEXT_GOLD)
	progress = _label("", Rect2(136, 6, 262, 44), 16, MU.TEXT_SUB)
	balance = _label("", Rect2(400, 6, 232, 44), 16, MU.TEXT_MAIN)
	var season := Button.new()
	season.name = "DiceSeason"
	season.text = "赛季榜"
	STYLE.chip(season, true)
	season.position = Vector2(638, 7)
	season.size = Vector2(102, 44)
	season.pressed.connect(_open_season)
	panel.add_child(season)
	var close := Button.new()
	MU.apply_close_button(close)
	close.position = Vector2(752, 7)
	close.size = Vector2(44, 44)
	close.pressed.connect(queue_free)
	panel.add_child(close)
	_label("我 方", Rect2(46, 74, 120, 32), 18, MU.TEXT_GOLD)
	_label("酒馆老板", Rect2(232, 74, 120, 32), 18, MU.TEXT_MAIN)
	_label("VS", Rect2(163, 137, 72, 42), 24, BRASS)
	result = _label("等待开局", Rect2(25, 213, 348, 44), 19, MU.TEXT_SUB)
	var outcomes := ["点大胜  41.7%", "同点平  16.7%", "点小负  41.7%"]
	var colors := [MU.TEXT_OK, MU.TEXT_SUB, MU.TEXT_WARN]
	for i in 3:
		var x := 400 + i * 129
		_label(outcomes[i], Rect2(x, 65, 118, 26), 15, MU.TEXT_MAIN)
		nets.append(_label("", Rect2(x, 89, 118, 32), 21, colors[i]))
		var b := Button.new()
		b.position = Vector2(x, 154)
		b.size = Vector2(118, 46)
		b.pressed.connect(_select.bind(i))
		panel.add_child(b)
		bets.append(b)
	preview = _label("", Rect2(388, 122, 400, 30), 16, MU.TEXT_GOLD)
	STYLE.chip(roll, true)
	roll.position = Vector2(400, 208)
	roll.size = Vector2(376, 54)
	roll.add_theme_font_size_override("font_size", 20)
	roll.pressed.connect(_roll)
	panel.add_child(roll)
	_label("今日近局  ·  最新在左    点数：我方 : 老板", Rect2(24, 270, 350, 28), 15, MU.TEXT_SUB)
	recap = _label("", Rect2(400, 270, 376, 28), 15, MU.TEXT_GOLD)
	for i in 3:
		history.append(_label("", Rect2(20 + 256 * i, 298, 256, 30), 15, MU.TEXT_MAIN))
	rules = _label("", Rect2(10, 328, 788, 30), 15, MU.TEXT_MUTED)
	GameApp.dice_changed.connect(_refresh)
	_refresh({"msg":"等待服务器…"})
	GameApp.dice_action("info")

func _open_season() -> void:
	if not panel.visible: return
	const Board = preload("res://scripts/ui/countseason_ui.gd")
	var board := Board.new()
	board.kind = Board.Kind.DICE
	panel.hide()
	board.tree_exited.connect(panel.show)
	add_child(board)

func _fit() -> void:
	var k := minf(1.42, minf((size.x - 20) / SIZE.x, (size.y - 20) / SIZE.y))
	panel.scale = Vector2.ONE * k
	panel.position = (size - SIZE * k) * 0.5

func _label(text: String, rect: Rect2, px: int, color: Color) -> Label:
	var l := Label.new()
	l.position = rect.position
	l.size = rect.size
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", color)
	panel.add_child(l)
	return l

func _table() -> void:
	panel.draw_style_box(MU._flat_box(Color("151310"), BRASS, 2, 12), Rect2(Vector2.ZERO, SIZE))
	panel.draw_line(Vector2(20, 56), Vector2(788, 56), BRASS)
	panel.draw_style_box(MU._flat_box(Color("251f16"), Color("594326"), 1, 7), Rect2(16, 298, 776, 30))
	for i in 3:
		panel.draw_style_box(MU._flat_box(Color("251f16"), Color("594326"), 1, 7), Rect2(400 + 129 * i, 65, 118, 57))
	panel.draw_style_box(MU._flat_box(Color("0a0b0c"), Color("594326"), 1, 9), Rect2(20, 68, 358, 196))
	_die(Vector2(106, 158), int(state.get("mine", 0)), Color("ffdf94"))
	_die(Vector2(292, 158), int(state.get("npc", 0)), Color("f4e9d4"))

func _die(center: Vector2, n: int, face: Color) -> void:
	panel.draw_arc(center, 53, 0, TAU, 64, Color("594326"), 1.5, true)
	var box := Rect2(center - Vector2(36,36), Vector2(72,72))
	panel.draw_style_box(MU._flat_box(face if n else Color("211e19"), BRASS, 2, 12), box)
	for p in PIPS[n]:
		var offset := Vector2(p % 3 - 1, floori(p / 3.0) - 1) * 20
		panel.draw_circle(center + offset, 6, Color("392410"))

func _refresh(data: Dictionary) -> void:
	state = data
	panel.queue_redraw()
	var valid := int(data.get("daily", 0)) > 0
	balance.text = "金币  %d" % data.gold if valid else ""
	progress.text = "今日剩余 %d / %d 局    连胜 %d" % [maxi(0, data.daily - data.played), data.daily, data.streak] if valid else ""
	rules.text = "连胜第 2 局起多赢 %d%%（向下取整） · 平保连胜，负清零 · 每局耗 1 次，北京时间零点重置" % data.bonus if valid else ""
	var recent: Array = data.get("recent", [])
	var total := 0
	for i in history.size():
		var item := history[i]
		item.add_theme_color_override("font_color", MU.TEXT_MUTED)
		item.text = "暂无记录" if i == 0 else "—"
		if i < recent.size():
			var r: Dictionary = recent[i]
			var net := int(r.delta)
			total += net
			var outcome := "胜 %+d" % net if net > 0 else ("负 %d" % net if net < 0 else "平 0")
			item.text = "#%d  %d:%d  押%d  %s" % [r.round, r.mine, r.npc, r.wager, outcome]
			item.add_theme_color_override("font_color", MU.TEXT_OK if net > 0 else (MU.TEXT_WARN if net < 0 else MU.TEXT_SUB))
	recap.text = "所列 %d 局  ·  净金币 %s" % [mini(recent.size(), history.size()), "%+d" % total if total else "0"] if recent else "掷骰后显示最近三局与净金币"
	result.text = data.get("msg", "")
	var color := MU.TEXT_SUB
	if data.has("delta"):
		var d := int(data.delta)
		result.text = "平局  ·  退还押注" if d == 0 else ("胜利  ·  +%d 金币" % d if d > 0 else "落败  ·  %d 金币" % d)
		color = MU.TEXT_OK if d > 0 else (MU.TEXT_WARN if d < 0 else MU.TEXT_SUB)
	elif result.text.is_empty():
		result.text = "静候开局"
	result.add_theme_color_override("font_color", color)
	_select(selected)

func _select(i: int) -> void:
	selected = i
	var valid := int(state.get("daily", 0)) > 0
	var done: bool = valid and state.played >= state.daily
	for j in 3:
		STYLE.chip(bets[j], j == i)
		bets[j].disabled = not valid or done
		bets[j].text = "%d" % state.wagers[j] if valid else "—"
	preview.text = ""
	for net in nets: net.text = "—"
	if valid and not done:
		var wager := int(state.wagers[i])
		var extra := floori(wager * state.bonus / 100.0) if state.streak > 0 else 0
		nets[0].text = "+%d" % (wager + extra)
		nets[1].text = "0"
		nets[2].text = "-%d" % wager
		preview.text = "本局净金币  ·  胜时含连胜奖励 +%d" % extra if extra else "本局净金币  ·  尚无连胜加成"
	elif done:
		preview.text = "北京时间零点恢复次数"
	roll.disabled = true
	if not valid:
		roll.text = "暂不可用"
	elif done:
		roll.text = "今日次数已用完"
	elif state.gold < state.wagers[i]:
		roll.text = "还差 %d 金币" % (state.wagers[i] - state.gold)
	else:
		roll.text = "掷骰  ·  押 %d 金币" % state.wagers[i]
		roll.disabled = false

func _roll() -> void:
	if roll.disabled: return
	roll.disabled = true
	roll.text = "结算中…"
	for b in bets: b.disabled = true
	GameApp.dice_action("roll", state.day, int(state.played) + 1, int(state.wagers[selected]))
