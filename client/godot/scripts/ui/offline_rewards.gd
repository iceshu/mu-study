extends Control

const CARD := Vector2(546, 368)
const CAP_MINUTES := 12 * 60
var close_button := Button.new()
var claim := Button.new()
var resume := Button.new()

func _init() -> void:
	name = "OfflineRewards"
	z_index = 32
	mouse_filter = Control.MOUSE_FILTER_STOP

func _ready() -> void:
	close_button.name = "Dismiss"
	MuTheme.apply_close_button(close_button)
	close_button.pressed.connect(hide)
	add_child(close_button)
	claim.name = "Claim"
	claim.text = "全部领取 · 立即入账"
	claim.size = Vector2(202, 50)
	claim.add_theme_font_size_override("font_size", 20)
	MuTheme.apply_chrome_button(claim, "primary")
	claim.pressed.connect(GameApp.claim_offline_rewards)
	add_child(claim)
	resume.text = "稍后领 · 原地挂机"
	resume.size = Vector2(202, 50)
	MuTheme.apply_chrome_button(resume, "secondary")
	resume.pressed.connect(func():
		if get_parent().resume_afk(): hide())
	add_child(resume)
	get_viewport().size_changed.connect(_layout)
	_layout()

func _layout() -> void:
	size = get_viewport_rect().size
	var origin := ((size - CARD) / 2).round()
	close_button.position = origin + Vector2(CARD.x - 52, 5)
	resume.position = origin + Vector2(49, 298)
	claim.position = origin + Vector2(295, 298)
	queue_redraw()

func _line(font: Font, text: String, center: Vector2, px: int, tint: Color) -> void:
	var start := (center - Vector2(font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x / 2, 0)).round()
	draw_string_outline(font, start, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 3, Color("100d0b"))
	draw_string(font, start, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, tint)

# Pending totals may span several logins and levels. Estimate a single
# full interval from the blended rate, not from time left on the balance.
func _estimate(total: int, minutes: int, interval: int) -> int:
	return roundi(float(total) * interval / maxi(minutes, 1))

func _cap_hint(reward: Dictionary) -> String:
	if reward.get("capped", false):
		return "满 10 分钟计奖 · 历史记录含封顶奖励，单次超出 12 小时不计奖"
	return "满 10 分钟计奖 · 单次上限 12 小时，多次可累计"

# The interval ended at login. Online time never fills the offline bar.
func _session_hint(minutes: int) -> String:
	if minutes < 0: return "每次离线单独计时，登录时结算"
	if minutes == 0: return "本次未新增收益 · 下方为此前待领奖励"
	if minutes >= CAP_MINUTES: return "本次已满 12 小时 · 下次离线重新计时"
	var left := CAP_MINUTES - minutes
	return "本次计奖 %d 小时 %02d 分 · 登录时距封顶还差 %d 小时 %02d 分" % [
		minutes / 60, minutes % 60, left / 60, left % 60]

func _draw() -> void:
	var reward: Dictionary = GameApp.offline_rewards
	if reward.is_empty(): return
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.01, 0.02, 0.05, 0.64))
	var origin := ((size - CARD) / 2).round()
	MuTheme.draw_panel(self, Rect2(origin, CARD))
	var body := MuTheme.body_font()
	var minutes := int(reward.minutes)
	var duration := "累计待领 %d 小时 %02d 分   ·   按等级基准收益的 40%% 计奖" % [minutes / 60, minutes % 60]
	var center := origin + Vector2(CARD.x / 2, 0)
	_line(MuTheme.title_font(), "离线收益", center + Vector2(0, 36), 24, MuTheme.GOLD_HI)
	var session := int(reward.get("sessionMinutes", -1))
	_line(body, _session_hint(session), center + Vector2(0, 65), 17, MuTheme.GOLD_HI)
	if session >= 0:
		var track := Rect2(origin + Vector2(49, 74), Vector2(448, 5))
		draw_rect(track, Color("493a2c"))
		track.size.x *= clampf(float(session) / CAP_MINUTES, 0, 1)
		draw_rect(track, MuTheme.GOLD_HI)
	_line(body, _cap_hint(reward), center + Vector2(0, 99), 14, MuTheme.TEXT_GOLD)
	_line(body, duration, center + Vector2(0, 126), 16, MuTheme.TEXT_MAIN)
	for i in 2:
		var p := origin + Vector2(150 + 246 * i, 136)
		var tint := Color("91e6ff") if i == 0 else Color("ffcf68")
		var box := Rect2(p - Vector2(101, 0), Vector2(202, 94))
		draw_rect(box, Color("0e101bc9"))
		draw_rect(box, Color("886335"), false, 1)
		MuTheme.draw_gold_corners(self, box, 8)
		_line(body, "经验" if i == 0 else "金币", p + Vector2(0, 26), 16, MuTheme.TEXT_MAIN)
		var total := int(reward.exp if i == 0 else reward.gold)
		_line(body, "+%d" % total, p + Vector2(0, 58), 25, tint)
		_line(body, "累计均值  +%d / 小时" % _estimate(total, minutes, 60), p + Vector2(0, 81), 14, MuTheme.TEXT_MAIN)
	var preview := "按均值估算 12 小时：%d 经验  ·  %d 金币" % [
		_estimate(int(reward.exp), minutes, CAP_MINUTES),
		_estimate(int(reward.gold), minutes, CAP_MINUTES)]
	_line(body, preview, center + Vector2(0, 253), 15, MuTheme.GOLD_HI)
	_line(body, "关闭后可点「离线收益」补领 · 死亡或交易中暂不可领", center + Vector2(0, 280), 15, MuTheme.TEXT_MAIN)
