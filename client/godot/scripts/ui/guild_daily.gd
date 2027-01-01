extends VBoxContainer

signal navigate(tab: String)
signal donate(gold: int)
const MU = preload("res://scripts/ui/mu_theme.gd")
const Row = preload("res://scripts/ui/social_row.gd")
const PanelSkin =  preload("res://scripts/ui/hud_panel_style.gd")
const Clock = preload("res://scripts/net/guild_clock.gd")
var countdown := Label.new()
var rows := VBoxContainer.new()
var quick: Button
var last_second := -1

func _ready() -> void:
	countdown.add_theme_color_override("font_color", MU.TEXT_GOLD)
	countdown.add_theme_font_size_override("font_size", 15)
	countdown.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(countdown)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	rows.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.add_child(rows)

func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	if not is_visible_in_tree() or now / 1000 == last_second:
		return
	last_second = now / 1000
	var times := PackedStringArray()
	var deadlines: Dictionary = GameApp._social_handler.guild_clock.deadlines
	for key in deadlines:
		var left := maxi(0, ceili((deadlines[key] - now) / 1000.0))
		times.append(key + ("结束 " if key == "拍卖" else "重置 ") + Clock.duration(left))
	countdown.text = "    ·    ".join(times) if times.size() else "战盟日常    /    每日 00:00 重置"

func _row(title: String, detail: String, action: String, tab: String, done := false) -> Button:
	var line := HBoxContainer.new()
	rows.add_child(line)
	Row.band(line, tab == "chat")
	Row.cell(line, "  " + title, MU.TEXT_GOLD, 92)
	Row.cell(line, detail, MU.TEXT_OK if done else MU.TEXT_MAIN)
	var button := Button.new()
	button.text = action
	button.custom_minimum_size.x = 140
	button.add_theme_font_size_override("font_size", 15)
	PanelSkin.chip(button, not done)
	line.add_child(button)
	if tab != "":
		button.pressed.connect(func(): navigate.emit(tab))
	return button

static func progress_of(data: Dictionary, member: Dictionary) -> Dictionary:
	var counts := {}
	if data.get("donateOptions", []).size() and data.get("donateDailyMax", 0) > 0:
		counts.donate = int(data.donateDailyMax) - int(member.get("donateLeft", data.donateDailyMax))
	if data.has("raid"):
		counts.raid = int(member.get("raidHits", 0))
	if data.has("guildMap"):
		counts.map = int(member.get("captures", 0))
	if data.has("feast"):
		counts.feast = int(member.get("feasted", false))
	return counts

static func completed(counts: Dictionary) -> int:
	return counts.values().filter(func(value): return value > 0).size()

func render(data: Dictionary, welcome: bool) -> void:
	last_second = -1
	quick = null
	for child in rows.get_children():
		rows.remove_child(child)
		child.queue_free()
	if welcome:
		_row("欢迎入盟", "先读公告，认识新盟友", "去打招呼", "chat")
	var me := {}
	for member in data.get("members", []):
		if member.accountId == GameApp.my_account_id:
			me = member
	if me.is_empty():
		return
	var counts := progress_of(data, me)
	if counts.has("donate"):
		var gold := int(data.donateOptions.min())
		quick = _row("金币捐献", "今日 %d / %d 次" % [counts.donate, data.donateDailyMax], "捐 %d 金币" % gold, "", counts.donate > 0)
		quick.disabled = gold <= 0 or int(me.get("donateLeft", 0)) <= 0
		if quick.disabled:
			quick.text = "今日已满"
		quick.pressed.connect(func(): donate.emit(gold))
	if counts.has("raid"):
		var raid: Dictionary = data.raid
		var boss := "已击败" if raid.damage >= raid.hp else str(raid.boss)
		_row("远征首领", "%s   ·   今日 %d / %d 次" % [boss, counts.raid, raid.daily], "远征", "raid", counts.raid > 0)
	if counts.has("map"):
		_row("战图占领", "今日 %d / %d 次" % [counts.map, data.guildMap.daily], "查看战图", "map", counts.map > 0)
	if counts.has("feast"):
		_row("战盟宴会", "已赴宴" if counts.feast else ("正在举行" if data.feast.open else "等待盟主开宴"), "前往宴会", "feast", counts.feast > 0)
	if data.get("lots", []).size():
		_row("战利品", "拍卖行 · %d 件拍品" % data.lots.size(), "查看拍卖", "auction")
	_row("今日活跃", "%d / %d 项参与   ·   每项首次计入" % [completed(counts), counts.size()], "成员活跃榜", "members")
