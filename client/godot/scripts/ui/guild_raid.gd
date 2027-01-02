extends VBoxContainer

signal request(day: String, hit: int)

const MU = preload("res://scripts/ui/mu_theme.gd")
const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
var attack: Button
var health: ProgressBar
var rewards: HBoxContainer
var board: ScrollContainer

func _ready() -> void:
	add_theme_constant_override("separation", 7)
	resized.connect(_fit)

func _fit() -> void:
	if is_instance_valid(board):
		board.visible = size.y > 285

func _text(parent: Control, caption: String, color: Color, fs := 15) -> Label:
	var label := Label.new()
	label.text = caption
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_size_override("font_size", fs)
	parent.add_child(label)
	return label

func _icon(parent: Control, tex: Texture2D, width: int) -> void:
	var icon := TextureRect.new()
	icon.texture = tex
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(width, width)
	parent.add_child(icon)

func render(tab: String, data: Dictionary) -> void:
	visible = tab == "raid"
	if not visible:
		return
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var raid: Dictionary = data.get("raid", {})
	var members: Array = data.get("members", []).duplicate()
	var me := {}
	for row in members:
		if int(row.accountId) == GameApp.my_account_id:
			me = row
	if me.is_empty() or raid.is_empty():
		_text(self, "请先加入战盟" if me.is_empty() else "本周远征未开放", MU.TEXT_SUB)
		return
	var mine := int(me.get("raidDamage", 0))
	var hits := int(me.get("raidHits", 0))
	var left := int(raid.hp) - int(raid.damage)
	var hero := HBoxContainer.new()
	hero.add_theme_constant_override("separation", 12)
	add_child(hero)
	_icon(hero, preload("res://assets/ui/portraits/boss_32.png"), 80)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = SIZE_EXPAND_FILL
	hero.add_child(info)
	var title := HBoxContainer.new()
	info.add_child(title)
	_text(title, raid.boss, MU.TEXT_GOLD, 20)
	title.add_spacer(false)
	_text(title, "阶段 %d / 3   ·   伤害 %d%%" % [raid.phase, raid.scale] if left > 0 else "本周已讨伐", MU.TEXT_SUB)
	health = ProgressBar.new()
	health.max_value = raid.hp
	health.value = left
	health.custom_minimum_size.y = 24
	health.show_percentage = false
	var track := PanelSkin.face(false)
	track.bg_color = Color("200e10")
	health.add_theme_stylebox_override("background", track)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color("a33125")
	fill.set_corner_radius_all(4)
	health.add_theme_stylebox_override("fill", fill)
	info.add_child(health)
	var hp := _text(health, "%d / %d" % [left, raid.hp], MU.TEXT_MAIN)
	hp.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	hp.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var supply: Dictionary = data.get("supply", {})
	var boost := 0
	for tech in supply.get("skills", []):
		if tech.active:
			boost += int(tech.get("raid", 0))
	for peer in supply.get("partners", []):
		if peer.state == "allied":
			boost += int(supply.pactRaid)
	var effect := "   ·   联盟与科技 +%d%%" % boost if boost else ""
	_text(info, "全盟伤害 %d   ·   击破资金 +%d" % [raid.damage, raid.funds] + effect, MU.TEXT_SUB)
	rewards = HBoxContainer.new()
	rewards.add_theme_constant_override("separation", 8)
	add_child(rewards)
	for tier in raid.tiers:
		var earned := mine >= int(tier.damage)
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", PanelSkin.face(earned))
		card.size_flags_horizontal = SIZE_EXPAND_FILL
		rewards.add_child(card)
		var line := HBoxContainer.new()
		line.alignment = BoxContainer.ALIGNMENT_CENTER
		card.add_child(line)
		_icon(line, load("res://assets/ui/icons/item_%d.png" % tier.tpl), 36)
		var pair := VBoxContainer.new()
		line.add_child(pair)
		_text(pair, tier.name, MU.TEXT_MAIN)
		var gap := int(tier.damage) - mine
		var status := "已寄出" if earned else ("未达成" if left <= 0 else "差 %d" % gap)
		_text(pair, "%d · %s" % [tier.damage, status], MU.TEXT_OK if earned else MU.TEXT_GOLD, 14)
		var progress := ProgressBar.new()
		progress.show_percentage = false
		progress.max_value = tier.damage
		progress.value = mine
		progress.custom_minimum_size = Vector2(108, 4)
		var base := StyleBoxFlat.new()
		base.bg_color = Color("46392c")
		progress.add_theme_stylebox_override("background", base)
		var bar := StyleBoxFlat.new()
		bar.bg_color = MU.TEXT_OK if earned else MU.GOLD_HI
		progress.add_theme_stylebox_override("fill", bar)
		pair.add_child(progress)
	board = ScrollContainer.new()
	board.size_flags_vertical = SIZE_EXPAND_FILL
	add_child(board)
	var ranks := VBoxContainer.new()
	ranks.size_flags_horizontal = SIZE_EXPAND_FILL
	board.add_child(ranks)
	_text(ranks, "本周贡献榜", MU.TEXT_GOLD)
	members.sort_custom(func(a, b): return a.get("raidDamage", 0) > b.get("raidDamage", 0))
	for row in members:
		var rank := HBoxContainer.new()
		ranks.add_child(rank)
		var ink := MU.TEXT_GOLD if row == me else MU.TEXT_MAIN
		_text(rank, "%02d    %s" % [rank.get_index(), row.name], ink)
		rank.add_spacer(false)
		_text(rank, str(int(row.get("raidDamage", 0))), ink)
	_fit()
	var footer := HBoxContainer.new()
	add_child(footer)
	var summary := VBoxContainer.new()
	footer.add_child(summary)
	_text(summary, "我的贡献  %d     今日出征  %d / %d" % [mine, hits, raid.daily], MU.TEXT_GOLD, 16)
	_text(summary, "每周一 00:00 重置   ·   达标奖励自动寄至邮箱", MU.TEXT_MUTED, 13)
	footer.add_spacer(false)
	attack = Button.new()
	attack.custom_minimum_size = Vector2(132, 46)
	attack.disabled = left <= 0 or hits >= int(raid.daily)
	attack.text = "已击破" if left <= 0 else ("今日已用完" if attack.disabled else "出  征")
	PanelSkin.chip(attack, not attack.disabled)
	attack.pressed.connect(func(): request.emit(raid.day, hits + 1))
	footer.add_child(attack)
