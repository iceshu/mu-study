extends Control
## Non-modal HUD roster. A dismissed roster stays closed through HP updates.
const MuTheme = preload("res://scripts/ui/mu_theme.gd")
const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const Row = preload("res://scripts/ui/social_row.gd")
const ROW_HEIGHT := 52
var _loot := HBoxContainer.new()
var _list: VBoxContainer
var _leave: Button
var _title: Label
var _open := false
var _joined := false
var _chrome := true

func _ready() -> void:
	name = "PartyRoster"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 13 # Keep the allocation controls above the compact chat feed.
	theme = Theme.new()
	MuTheme.apply_widget_theme(theme)
	var panel := PanelContainer.new()
	panel.name = "PartyRosterPanel"
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_theme_stylebox_override("panel", PanelSkin.strip(4))
	add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	panel.add_child(col)
	var header := HBoxContainer.new()
	col.add_child(header)
	_title = Label.new()
	_title.size_flags_horizontal = SIZE_EXPAND_FILL
	_title.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	header.add_child(_title)
	var finder := Button.new()
	finder.name = "PartyFinderButton"
	finder.text = "找队伍"
	finder.tooltip_text = "查看当前地图的招募队伍；可发布或自动匹配"
	PanelSkin.chip(finder, true)
	finder.pressed.connect(func() -> void:
		set_open(false)
		# Keep the team entry point deterministic: this button is for ordinary teams,
		# while the dungeon board can switch to the 4–8 player raid queue.
		GameApp.lfg_ui.activity = "组队副本"
		GameApp.lfg_ui.reopen())
	header.add_child(finder)
	var dungeon := Button.new()
	dungeon.name = "PartyDungeonButton"
	dungeon.text = "副本"
	dungeon.tooltip_text = "查看副本人数、费用与出发条件"
	PanelSkin.chip(dungeon, true)
	dungeon.pressed.connect(func() -> void:
		set_open(false)
		GameApp.dungeon_ui.reopen())
	header.add_child(dungeon)
	var fire := Button.new()
	fire.name = "CampfireButton"
	fire.text = "篝火"
	fire.tooltip_text = "预览同图休息范围、经验与今日上限"
	PanelSkin.chip(fire, true)
	fire.pressed.connect(func() -> void:
		set_open(false)
		var ui := preload("res://scripts/ui/campfire.gd").new()
		get_parent().add_child(ui)
		ui.closed.connect(set_open.bind(true)))
	header.add_child(fire)
	_leave = Button.new()
	_leave.name = "LeavePartyButton"
	_leave.text = "离队"
	PanelSkin.chip(_leave, false, true)
	_leave.pressed.connect(func() -> void: GameApp.request_party_leave())
	header.add_child(_leave)
	var close := Button.new()
	close.text = "✕"
	PanelSkin.chip(close)
	close.pressed.connect(set_open.bind(false))
	header.add_child(close)
	col.add_child(_loot)
	for mode in ["free", "round", "roll", "random", "hybrid"]:
		var b := Button.new()
		b.name = mode
		b.text = {"free":"自由", "round":"轮流", "roll":"掷点", "random":"随机", "hybrid":"混合"}[mode]
		b.tooltip_text = {"free":"自由拾取", "round":"轮流分配", "roll":"需求优先于贪婪", "random":"附近合资格队员随机获得", "hybrid":"卓越、+7 以上、宝石和翅膀掷点，其余轮流"}[mode]
		b.add_theme_font_size_override("font_size", 15)
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.pressed.connect(GameApp.request_loot.bind({"mode":mode}))
		_loot.add_child(b)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	col.add_child(scroll)
	_list = VBoxContainer.new()
	_list.name = "PartyMemberList"
	_list.size_flags_horizontal = SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 0)
	scroll.add_child(_list)
	GameApp.party_changed.connect(refresh)
	get_viewport().size_changed.connect(_layout)
	refresh()

func set_open(on: bool) -> void:
	_open = on
	visible = _open and _chrome
	_layout()

func set_chrome_visible(on: bool) -> void:
	_chrome = on
	visible = _open and _chrome

func _input(event: InputEvent) -> void:
	if not PanelSkin.outside_press(self, event): return
	var chat := get_node_or_null("../ChatBox") as Control
	if chat and chat.get_global_rect().has_point(event.position): return
	set_open(false)

func _layout() -> void:
	var hud := get_parent()
	var safe := Rect2(Vector2.ZERO, get_viewport_rect().size)
	if hud.has_method("_safe_rect"): safe = hud._safe_rect()
	var small := safe.size.y < 520
	var count := clampi(_list.get_child_count(), 1, 2 if small else 4)
	size = Vector2(356 if small else 364, 52 + count * ROW_HEIGHT)
	if _loot.visible: size.y += 48
	position = Vector2(safe.position.x + 8, safe.end.y - size.y - 4 if small else safe.position.y + 214)
	get_child(0).size = size

func refresh() -> void:
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	var members: Array = GameApp.party_members
	var joined := not members.is_empty()
	if joined != _joined:
		_open = joined
		_joined = joined
	_title.text = "  队伍 · %d" % members.size() if joined else "  暂无队伍"
	_leave.visible = joined
	_loot.visible = joined
	for b in _loot.get_children():
		var active := str(b.name) == GameApp.loot_mode
		PanelSkin.chip(b, active)
		b.text = ("✓ " if active else "") + b.text.trim_prefix("✓ ")
		b.disabled = GameApp.my_account_id != GameApp.party_leader_id or active
	if not joined:
		var hint := Label.new()
		hint.text = "队伍入口：找队伍发布招募，或点击附近玩家发起组队"
		hint.tooltip_text = "副本队伍可从「找队伍」直接查看空位与等级门槛"
		hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hint.custom_minimum_size.y = 44
		_list.add_child(hint)
	for member in members:
		if member is Dictionary: _add_member(member)
	set_open(_open)

func _add_member(m: Dictionary) -> void:
	var id := int(m.get("accountId", 0))
	var hp := int(m.get("hp", 0))
	var cap := int(m.get("maxHp", 0))
	var leader := id > 0 and id == GameApp.party_leader_id
	var dead := cap > 0 and hp <= 0
	var low := hp > 0 and hp * 10 <= cap * 3
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = ROW_HEIGHT
	Row.band(row, leader, low)
	_list.add_child(row)
	row.add_spacer(false).size_flags_horizontal = SIZE_SHRINK_BEGIN
	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 0)
	info.size_flags_horizontal = SIZE_EXPAND_FILL
	info.size_flags_vertical = SIZE_SHRINK_CENTER
	if dead:
		info.modulate = Color("aaa7a2")
	row.add_child(info)
	var top := HBoxContainer.new()
	info.add_child(top)
	if leader:
		Row.crown(top)
	Row.cell(top, str(m.get("name", "?")), MuTheme.TEXT_GOLD if leader else MuTheme.TEXT_MAIN)
	var hp_text := "阵亡" if dead else "%d/%d" % [hp, cap]
	var value := Row.cell(top, hp_text, MuTheme.TEXT_WARN if low else MuTheme.TEXT_MAIN)
	value.size_flags_horizontal = SIZE_SHRINK_END
	value.clip_text = false
	value.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	var hp_bar := ProgressBar.new()
	hp_bar.name = "Health"
	hp_bar.custom_minimum_size.y = 7
	hp_bar.show_percentage = false
	hp_bar.max_value = maxi(cap, 1)
	hp_bar.value = hp
	hp_bar.mouse_filter = MOUSE_FILTER_IGNORE
	hp_bar.add_theme_stylebox_override("background", MuTheme._flat_box(Color("110e0b"), Color("624a34"), 1, 2, 0, 0))
	var fill := Color("ff5c39") if low else Color("c63840")
	hp_bar.add_theme_stylebox_override("fill", MuTheme._flat_box(fill, Color.TRANSPARENT, 0, 2, 0, 0))
	info.add_child(hp_bar)
	var detail := HBoxContainer.new()
	info.add_child(detail)
	var job := ServerRules.class_name_of(int(m.get("class", 0)))
	var level := "Lv%d" % int(m.level) if m.has("level") else ""
	Row.cell(detail, "%s %s" % [level, job], MuTheme.TEXT_SUB, 100)
	var map_label := str(m.get("mapId", ""))
	Row.cell(detail, map_label if not map_label.is_empty() else "未同步地图", MuTheme.TEXT_MUTED).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	if leader and GameApp.my_account_id > 0 and GameApp.my_account_id != id:
		var follow := Button.new()
		follow.name = "FollowLeaderButton"
		follow.text = "停止跟随" if GameApp.following else "跟随队长"
		follow.tooltip_text = "同地图自动寻路，移动或战斗时停止"
		PanelSkin.chip(follow, not GameApp.following, GameApp.following)
		follow.custom_minimum_size = Vector2(84, 44)
		follow.size_flags_vertical = SIZE_SHRINK_CENTER
		follow.pressed.connect(func() -> void: GameApp.request_follow(not GameApp.following))
		row.add_child(follow)
	elif GameApp.my_account_id > 0 and GameApp.my_account_id == GameApp.party_leader_id and id > 0 and not leader:
		var kick := Button.new()
		kick.name = "KickPartyButton_%d" % id
		kick.text = "踢"
		PanelSkin.chip(kick, false, true)
		kick.pressed.connect(func() -> void: GameApp.request_party_kick(id))
		kick.size_flags_vertical = SIZE_SHRINK_CENTER
		row.add_child(kick)
	elif GameApp.my_account_id > 0 and GameApp.my_account_id == GameApp.party_leader_id:
		var spacer := Control.new()
		spacer.custom_minimum_size.x = 44
		row.add_child(spacer)
