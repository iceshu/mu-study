# res://scripts/ui/mu_hud.gd
extends Control
const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")

const MuTheme = preload("res://scripts/ui/mu_theme.gd")

var hp_ratio: float = 0.88
var mp_ratio: float = 0.75
var exp_ratio: float = 0.62
## Absolute vitals (set_vitals stores the values it already receives; bars print current/max).
var _hp: float = 88.0
var _max_hp: float = 100.0
var _mp: float = 75.0
var active_skill_idx: int = 0
const EQUIP_KEYS := ["weapon", "helmet", "armor", "pants", "gloves", "boots", "wings", "shield", "ring"]
var _item_buttons: Array[Button] = []
var item_detail: Control
var _panel: String = ""
## Empty equip-slot → bag: only show items whose catalog slot matches this key ("" = all).
var bag_slot_filter: String = ""
var _npc_pending_seq: int = -1
var _npc_pending_id: int = -1
var _npc_generation: int = 0
var dialog_actions: VBoxContainer
var dialog_scroll: ScrollContainer
var _npc_text_scroll: ScrollContainer
var _npc_text_label: Label
var _dialog_payload: Dictionary = {}
var _dialog_npc_id: int = 0
var quest_tracker: Button
var quest_feedback := preload("res://scripts/ui/quest_float.gd").new()
var onboarding := preload("res://scripts/ui/onboarding.gd").new()
var errands := preload("res://scripts/ui/tracker_errands.gd").new()
var quest_log_button: Button
var _story_tab: Button
var _tracker_party_btn: Button
var _tracker_toggle_btn: Button
var _tracker_tab := "quest"
var _tracker_collapsed := false
var _quick_bar_buttons: Array[Button] = []
var _side_tabs: Array[Button] = []
var _npc_title: String = ""
var _npc_body: String = ""
var _npc_portrait: Texture2D = null
## Missing catalog greeting falls back to a neutral line (no NPC-specific copy).
const NPC_GREETING_FALLBACK := "你好。"
var _markers: Array = []
var _map_size := Vector2(100, 100)
var _map_meta: Dictionary = {}
var _map_poi_hits: Array = []
var _max_mp: float = 100.0
var _skill_flash: float = 0.0
## U12: gold-border flash after a skill cooldown reaches 0 (per 0-based slot).
var _skill_cd_end_flash: Array[float] = [0.0, 0.0, 0.0, 0.0]
## U12: previous remaining CD — detects the ready edge for the gold flash.
var _skill_cd_prev: Array[float] = [0.0, 0.0, 0.0, 0.0]
## U12 tests inject {remaining, total} per 0-based skill slot; empty = live map_world.
var _test_skill_cd: Dictionary = {}
const SKILL_CD_FLASH_SEC := 0.35
const SKILL_LOW_MANA_BORDER := Color(0.22, 0.55, 1.0)
## G9: low-MP number colour (MuTheme MP blue) and out-of-range border (MuTheme HP red).
const SKILL_LOW_MANA_TEXT := MuTheme.MP_LIGHT
const SKILL_OUT_OF_RANGE_BORDER := MuTheme.HP_LIGHT
## G9 tests inject per 0-based slot out-of-range bool; empty = live map_world.
var _test_skill_out_of_range: Dictionary = {}
## G9: last drawn per-slot state {grey, mp_text, red_border} (observable for tests).
var _skill_visual_state: Dictionary = {}
var _icon_cache: Dictionary = {}
const ICON_DIR := "res://assets/ui/skills/"
# Labels sit outside the fan, never over the artwork or neighboring circles.
const SKILL_LABEL_OFFSETS := [Vector2(0, 40), Vector2(-24, -32), Vector2(-12, -34), Vector2(0, -34)]

const SKILLS := [
	# skill_id below is the existing 1-based input slot, NOT a server skill id.
	# Skill names (including tooltips) must come from ServerRules, never this table.
	{ "color": Color(0.95, 0.45, 0.15), "kind": "skill", "skill_id": 1},
	{ "color": Color(0.35, 0.75, 1.0), "kind": "skill", "skill_id": 2},
	{ "color": Color(0.65, 0.25, 0.95), "kind": "skill", "skill_id": 3},
	{ "color": Color(0.25, 0.95, 0.45), "kind": "skill", "skill_id": 4},
	{ "name": "治疗药水", "color": Color(0.9, 0.15, 0.2), "kind": "potion", "potion": "hp"},
	{ "name": "魔力药水", "color": Color(0.15, 0.4, 0.95), "kind": "potion", "potion": "mp"},
]

# ---------------------------------------------------------------- 布局常量
# _draw 与触控按钮共用同一套常量，保证画出来的格子与按钮严格对齐。
const BAR_W := 560.0
const BAR_H := 74.0
const SLOT_SIZE := 52.0
const SLOT_GAP := 12.0
const MINIMAP_SIZE := 168.0
const MINIMAP_MARGIN := 16.0
## 右上小地图顶边距。返回登录已并入菜单面板，不再独占这一行。
const TOP_RIGHT_RESERVED := 12.0
const MAP_BANNER_H := 22.0
const FN_BTN_W := 92.0
const FN_BTN_H := 30.0
const FN_BTN_GAP := 8.0
const MENU_BTN_SIZE := 44.0
const MENU_ROW_H := 48.0
const MENU_ROW_GAP := 8.0
const MENU_ROWS := 4
const MENU_COLS := 5
const BAG_FOOTER_H := 44.0
const PING_H := 18.0
const PING_GREEN := Color(0.32, 0.92, 0.38)   ## < 80ms (Honor of Kings)
const PING_YELLOW := Color(1.0, 0.82, 0.18)  ## 80–150ms
const PING_RED := Color(0.95, 0.28, 0.25)    ## > 150ms
const PING_GREY := Color(0.62, 0.62, 0.64)   ## unavailable
## 技能盘右下角：对标奇迹觉醒，技能格整体靠右下角摆放（左下角是摇杆）。
const SKILL_RIGHT_MARGIN := 16.0
## 技能盘圆钮：攻击大圆 + 4 技能扇形 + 2 药水小圆（对标觉醒右下角布局）。
## 偏移以攻击键中心为原点（屏幕坐标，y 向下为正；技能在左上方扇形展开，药水在左侧）。
const ATK_R := 42.0
const SKILL_R := 27.0
const POT_R := 22.0
const SKILL_OFFSETS: Array[Vector2] = [Vector2(-100, -8), Vector2(-90, -64), Vector2(-48, -102), Vector2(8, -112)]
const POT_OFFSETS: Array[Vector2] = [Vector2(-150, -40), Vector2(-150, 8)]
## X13: pixels per skill-pad horizontal offset tier (左/中/右).
const SKILL_PAD_OFFSET_STEP := 48.0
const BOTTOM_BLOCK_H := 115.0  ## 底部点击屏蔽高度（与旧 _input 拦截区域一致）
## 左上 MU Origin 角色块：圆形头像 + 右侧 HP/MP 绝对数值。
const PORTRAIT_POS := Vector2(12, 12)
const PORTRAIT_D := 64.0
const VITALS_GAP := 8.0
const VITALS_BAR_W := 200.0
const VITALS_BAR_H := 18.0
const CLOSE_BTN_SIZE := 44.0
## U11 panel open/close motion (seconds) and press feedback scale.
const PANEL_OPEN_SEC := 0.12
const PANEL_CLOSE_SEC := 0.08
const BTN_PRESS_SCALE := 0.94

# ---------------------------------------------------------------- 触控 UI 节点
var _fn_buttons: Array[Button] = []      ## 菜单面板内：背包 / 装备 / 地图 / 排行
var _skill_aim: Node
var _skill_buttons: Array[Button] = []   ## 技能 / 药水快捷槽
var _dash_button: Button
var _attack_button: Button               ## 普攻大圆键
var _target_switch_button: Button        ## G8 切换目标（12 格内按距离轮换）
var _shield_minimap: Control             ## 小地图区域点击屏蔽
var _shield_bottom: Control              ## 底栏区域点击屏蔽
var _shield_panel: ColorRect             ## 面板打开时的全屏点击+压暗遮罩（U4 A）
var _travel := preload("res://scripts/ui/travel_ui.gd").new()
var _panel_host: Control                 ## U11：面板绘制+控件的缩放/淡入宿主（遮罩仍在其下）
var _panel_layer: Control                ## 面板绘制层：压在遮罩之上，保持面板清晰
var _panel_tween: Tween                  ## U11 open/close tween（可被开关打断）
var _panel_closing: bool = false         ## 关闭动画进行中：逻辑上仍算面板开着
var _btn_scale_tweens: Dictionary = {}   ## BaseButton -> Tween 松开回弹
var _close_button: Button                ## 面板右上角真实 ✕ 圆钮
var _portrait_button: Button             ## 左上头像：点击打开角色/装备面板
var _map_title: Label
var _reconnect_alpha := 0.0
var _title_map_id := ""
var _ping_label: Label                   ## 右上 PING: 23ms，地图名横幅下方、小地图左侧
var _fps_label: Label
var _fps_elapsed := 0.0
## Tests set this to simulate release/debug builds (null = use OS.is_debug_build()).
var _debug_build_override: Variant = null
var _auto_battle_button: Button
var _mount_button: Button
var _sprite_button: Button
var _quick_pet := Button.new()
var _pet_heal := Button.new()
var _pet_loot := Button.new()
var _pet_seconds := -1
var _quick_ride := Button.new()
var _sprint := Button.new()
var _jump := Button.new()
var _camera_height_button: Button
var _height_camera: CameraFollow
var _menu_button: Button                 ## 右上单一菜单钮
var _logout_button: Button               ## 菜单面板内「返回登录」
var _daily_button: Button
var _journey_button: Button
var _seven_button: Button
var _pass_button: Button
var _achievement_button: Button
var _friend_button: Button
var _friend_badge := Label.new()
var _mentor_button: Button
var _arena_button: Button
var _tower_button: Button
var _market_button: Button
var _boss_button: Button
var _invasion := preload("res://scripts/ui/invasion_banner.gd").new()
var _combo := preload("res://scripts/ui/combo_meter.gd").new()
var _contest := preload("res://scripts/ui/worldboss.gd").new()
var _event_button: Button                ## G1 菜单面板内「活动」（不进 _fn_buttons，保持旧测试的三项）
var _settings_button: Button             ## X1 菜单面板内「设置」（同样不进 _fn_buttons）
var _event_banner: Label                 ## G1 顶部活动状态条（1054）
var _scene_back_btn: Button = null       ## map.tscn UI/BackBtn，隐藏后仍用其 pressed 回登录
var _controller: Node = null             ## 缓存的 PlayerController
var _last_vp: Vector2 = Vector2.ZERO
var _test_vp: Vector2 = Vector2.ZERO     ## 验收脚本覆盖视口尺寸（844×390 等）
## Tests inject a fake DisplayServer safe area (screen coords) to simulate notches.
var _safe_area_override: Variant = null

var _kill_banner: Label
var _kill_banner_id := 0
var _kill_streak := 0
var _kill_streak_until_ms := 0
var _level_banner: PanelContainer
var _level_banner_id := 0
var _level_banner_title: Label
var _level_banner_sub: Label
var _level_banner_btn: Button
var _level_banner_action := "equip"
var _skill_badges: Array[Label] = []
var _login_skills_checked := false
var _notice_skills: Array[int] = []

# U14 modules (logic extracted; public API stays on this Control).
var _vitals
var _skill_pad
var _top_bar
var _offline_entry: Button
var _timed := preload("res://scripts/ui/timed_ui.gd").new()
var _offline_popup: Control
var _bag_panel
var _equip_panel
var _npc_dialog
var _red_dots

func show_kill_feedback() -> void:
	var now_ms := Time.get_ticks_msec()
	if now_ms <= _kill_streak_until_ms:
		_kill_streak += 1
	else:
		_kill_streak = 1
	_kill_streak_until_ms = now_ms + 8000
	if not is_instance_valid(_kill_banner):
		_kill_banner = Label.new()
		_kill_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_kill_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_kill_banner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var border := StyleBoxFlat.new()
		border.bg_color = Color(0.06, 0.035, 0.02, 0.92)
		border.border_color = MuTheme.GOLD
		border.set_border_width_all(1)
		_kill_banner.add_theme_stylebox_override("normal", border)
		add_child(_kill_banner)
	_kill_banner_id += 1
	var token := _kill_banner_id
	var text := "◆  击杀  ·  SLAIN  ◆"
	var col := MuTheme.TEXT_GOLD
	if _kill_streak >= 10:
		text = "★ 连斩 ×%d · 暗黑主宰 ★" % _kill_streak
		col = Color(1.0, 0.42, 0.25)
	elif _kill_streak >= 5:
		text = "◆ 连斩 ×%d · 势不可挡 ◆" % _kill_streak
		col = Color(1.0, 0.65, 0.22)
	elif _kill_streak >= 3:
		text = "◆ 连斩 ×%d · 嗜血收割 ◆" % _kill_streak
		col = MuTheme.GOLD_HI
	elif _kill_streak == 2:
		text = "◆ 连斩 ×2 · 双杀 ◆"
		col = MuTheme.GOLD_HI
	_kill_banner.text = text
	_kill_banner.add_theme_color_override("font_color", col)
	var bw := 268.0 if _kill_streak >= 2 else 240.0
	_kill_banner.size = Vector2(bw, 34)
	_kill_banner.position = Vector2((_vp().x - bw) * 0.5, 64)
	_kill_banner.show()
	await get_tree().create_timer(1.1 if _kill_streak >= 2 else 0.9, true, false, true).timeout
	if token == _kill_banner_id:
		_kill_banner.hide()

func guidance_toast(message: String) -> void:
	var strip := get_node_or_null("MuTopToast")
	if not strip or strip.is_queued_for_deletion():
		strip = preload("res://scenes/mu_top_toast.tscn").instantiate()
		add_child(strip)
		strip.z_index = 15 # below modal overlays; don't trigger the chrome blocker
		strip.get_node("Strip").mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.configure(message, 3.2)

func _add_skill_badge(button: Button, compact := false) -> void:
	var badge := Label.new()
	badge.name = "LearnBadge"
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge.custom_minimum_size = Vector2(22, 22)
	badge.add_theme_font_size_override("font_size", 14)
	badge.add_theme_color_override("font_color", Color.WHITE)
	var box := StyleBoxFlat.new()
	box.bg_color = Color("b43225")
	box.border_color = MuTheme.GOLD_HI
	box.set_border_width_all(1)
	box.set_corner_radius_all(11)
	badge.add_theme_stylebox_override("normal", box)
	button.add_child(badge)
	badge.set_anchors_preset(Control.PRESET_TOP_LEFT if compact else Control.PRESET_TOP_RIGHT)
	badge.position = Vector2(-9 if compact else button.size.x - 16, -7)
	_skill_badges.append(badge)

func _available_skills() -> Array[int]:
	var available: Array[int] = []
	if GameApp.skills_synced:
		for sid in ServerRules.class_skill_ids(GameApp.my_class):
			if GameApp.can_learn_class_skill(sid):
				available.append(sid)
	return available

func _refresh_skill_guide() -> void:
	var available := _available_skills()
	for badge in _skill_badges:
		badge.visible = not available.is_empty()
		badge.text = str(available.size())
	if not GameApp.skills_synced:
		return
	if not _login_skills_checked:
		# Login sends skill sync before the attribute packet carrying character level.
		if not GameApp.offline and not GameApp.latest_attrs.has("level"):
			return
		if _panel != "" or _has_blocking_overlay():
			return
		_login_skills_checked = true
		_show_banner(0, available)
	elif _level_banner_action == "skills" and _level_banner.visible:
		for sid in _notice_skills.duplicate():
			if sid not in available:
				_notice_skills.erase(sid)
		if _notice_skills.is_empty():
			_level_banner.hide()
		else:
			_update_skill_names()

func _update_skill_names() -> void:
	var names := PackedStringArray()
	for sid in _notice_skills:
		names.append(ServerRules.skill_name(sid))
	_level_banner_sub.text = "可学习：" + "、".join(names)

func show_level_up_banner(new_level: int) -> void:
	_show_banner(new_level, _available_skills())

func _show_banner(new_level: int, available: Array[int]) -> void:
	if not is_inside_tree():
		return
	if _level_banner_action != "skills" or not _level_banner.visible:
		_notice_skills.clear()
	for sid in available:
		if not GameApp.skill_notices_seen.has(sid):
			_notice_skills.append(sid)
			GameApp.skill_notices_seen[sid] = true
	if new_level == 0 and _notice_skills.is_empty():
		return
	if not is_instance_valid(_level_banner):
		_level_banner = PanelContainer.new()
		_level_banner.name = "LevelUpBanner"
		_level_banner.z_index = 14
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.10, 0.072, 0.060, 0.95)
		sb.border_color = MuTheme.GOLD_HI
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(8)
		sb.set_content_margin_all(10)
		_level_banner.add_theme_stylebox_override("panel", sb)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		_level_banner.add_child(row)
		var col_box := VBoxContainer.new()
		col_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col_box.add_theme_constant_override("separation", 2)
		row.add_child(col_box)
		_level_banner_title = Label.new()
		_level_banner_title.add_theme_font_size_override("font_size", MuTheme.FS_H2)
		_level_banner_title.add_theme_color_override("font_color", MuTheme.GOLD_HI)
		col_box.add_child(_level_banner_title)
		_level_banner_sub = Label.new()
		_level_banner_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_level_banner_sub.add_theme_font_size_override("font_size", MuTheme.FS_BODY)
		_level_banner_sub.add_theme_color_override("font_color", MuTheme.TEXT_MAIN)
		col_box.add_child(_level_banner_sub)
		_level_banner_btn = Button.new()
		_level_banner_btn.custom_minimum_size = Vector2(112, 44)
		_level_banner_btn.focus_mode = Control.FOCUS_NONE
		MuTheme.apply_chrome_button(_level_banner_btn, "primary")
		_level_banner_btn.pressed.connect(func() -> void:
			_level_banner.hide()
			if _level_banner_action == "skills":
				open_skills()
				get_node("SkillsPanel").focus_learnable()
			else:
				open_equip()
		)
		row.add_child(_level_banner_btn)
		var dismiss := Button.new()
		dismiss.name = "Dismiss"
		dismiss.text = "✕"
		MuTheme.apply_close_button(dismiss)
		dismiss.custom_minimum_size = Vector2(44, 44)
		dismiss.pressed.connect(_level_banner.hide)
		row.add_child(dismiss)
		add_child(_level_banner)
		# Wrapped labels initially measure at zero width. Shrink after layout settles.
		_level_banner.minimum_size_changed.connect(_level_banner.reset_size)
	_level_banner_id += 1
	var token := _level_banner_id
	_level_banner_title.text = "境界突破 · Lv.%d" % new_level if new_level > 0 else "新技能已解锁"
	if not _notice_skills.is_empty():
		_update_skill_names()
		_level_banner_action = "skills"
		_level_banner_btn.text = "打开技能面板"
	else:
		_level_banner_sub.text = "生命/魔力已回满 · 剩余 %d 点自由属性点可分配" % maxi(5, GameApp.free_points)
		_level_banner_action = "equip"
		_level_banner_btn.text = "立即加点"
	if new_level > 0:
		var goal: String = GameApp.quest_state.tracker_text()
		if goal.is_empty(): goal = "查看日常任务" if not GameApp.daily_state.is_empty() else "找酒吧老板接任务"
		guidance_toast("Lv.%d · 下一步：%s" % [new_level, goal])
	var bw := minf(470.0, _vp().x - 32.0)
	_level_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_level_banner.custom_minimum_size = Vector2(bw, 66)
	_level_banner.reset_size()
	_level_banner.position = Vector2((_vp().x - bw) * 0.5, 98.0)
	_level_banner.modulate = Color(1, 1, 1, 1)
	_level_banner.show()
	await get_tree().create_timer(8.0 if _level_banner_action == "skills" else 3.8, true, false, true).timeout
	if token == _level_banner_id and is_instance_valid(_level_banner):
		_level_banner.hide()

## X4: show death shade + countdown. killer_name empty → "你被击败".
func show_death_overlay(killer_name: String = "") -> void:
	if GameApp.dungeon_state.get("phase") == "run":
		return # Keep the arena visible while spectating.
	var ui := get_node_or_null("DeathReviveUI")
	if ui != null and ui.has_method("show_death"):
		ui.show_death(killer_name)

func hide_death_overlay() -> void:
	var ui := get_node_or_null("DeathReviveUI")
	if ui != null and ui.has_method("hide_death"):
		ui.hide_death()

func death_overlay() -> Control:
	return get_node_or_null("DeathReviveUI") as Control

func better_gear_prompt() -> Control:
	return get_node_or_null("BetterGearPrompt") as Control

func red_dots():
	return _red_dots


var _hud_phase2_done := false
var _pending_hud_phase2 := false
var _static_skills: Control
var _static_key: Array = []
## U8: last `_draw_static_skills` pass — true only for slots that actually painted a circle.
var _drawn_skill_slots: Array[bool] = [false, false, false, false]

## U8: empty skill slots (slot_skill_id == 0) are fully hidden — no button, no drawn circle.
func _skill_slot_filled(index: int) -> bool:
	return _skill_pad._skill_slot_filled(index)

## Pack filled skills into the leading fan positions so hiding empties leaves no hole.
func _skill_slot_offset(index: int) -> Vector2:
	return _skill_pad._skill_slot_offset(index)

func _skill_label_offset(index: int) -> Vector2:
	return _skill_pad._skill_label_offset(index)

func _draw_static_skills() -> void:
	_skill_pad._draw_static_skills()

func resume_afk() -> bool:
	var world := _map_world()
	if not world or not is_instance_valid(world._me) or world._me.hp <= 0 or GameApp.hp <= 0 or (not GameApp.offline and not GameApp.client.game_commands_enabled):
		GameApp.toast.emit("请在连接恢复并复活后再挂机")
		return false
	if not world._adventure.enabled:
		world._adventure.set_enabled(true)
	_sync_auto_battle_label(world)
	var settings := get_node_or_null("SettingsUI")
	if settings: settings.queue_free()
	return true

func _on_afk_report(state: Dictionary) -> void:
	var action: String = state.get("action", "")
	if action != "history" and not (action == "stop" and not state.get("history", []).is_empty()):
		return
	var report = get_node_or_null("AFKReport")
	if report == null:
		report = preload("res://scripts/ui/afk_report.gd").new()
		report.name = "AFKReport"
		add_child(report)
	report.present(state)

func _ready() -> void:
	GameApp.afk_report.connect(_on_afk_report)
	# O11 phase 1: stick (scene), skill pad, vitals helpers, portrait — keep first-frame cost low.
	_vitals = HudVitals.new(self)
	_skill_pad = HudSkillPad.new(self)
	_top_bar = HudTopBar.new(self)
	add_child(_timed)
	add_child(_contest)
	add_child(_invasion)
	GameApp.map_event_changed.connect(_sync_contest_lane)
	GameApp.invasion_changed.connect(_sync_contest_lane)
	_contest.visibility_changed.connect(_sync_invasion_lane)
	resized.connect(_sync_invasion_lane)
	_sync_invasion_lane()
	add_child(preload("res://scripts/ui/field_guide.gd").new())
	add_child(preload("res://scripts/ui/treasure_ui.gd").new())
	add_child(preload("res://scripts/ui/escort_ui.gd").new())
	# Bag/equip/npc panels + theme load move to phase 2 (O11).
	_static_skills = Control.new()
	_static_skills.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_static_skills.show_behind_parent = true
	add_child(_static_skills)
	_static_skills.draw.connect(_draw_static_skills)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(true)
	_build_touch_ui_core()
	add_child(preload("res://scripts/ui/achievement_banner.gd").new())
	var secret := preload("res://scripts/ui/secret_ui.gd").new()
	secret.name = "SecretBanner"
	secret.banner = true
	add_child(secret)
	GameApp.secret_changed.connect(_on_tower_changed)
	var tower := preload("res://scripts/ui/tower_ui.gd").new()
	tower.name = "TowerBanner"
	tower.banner = true
	add_child(tower)
	var trial := preload("res://scripts/ui/trial_ui.gd").new()
	trial.name = "TrialBanner"
	trial.banner = true
	add_child(trial)
	GameApp.trial_changed.connect(_on_tower_changed)
	GameApp.dungeon_changed.connect(_on_tower_changed)
	GameApp.tower_changed.connect(_on_tower_changed)
	var arena := preload("res://scripts/ui/arena_ui.gd").new()
	arena.name = "ArenaBanner"
	arena.banner = true
	add_child(arena)
	GameApp.arena_changed.connect(_on_tower_changed)
	_layout_touch_ui()
	if not resized.is_connected(_layout_touch_ui):
		resized.connect(_layout_touch_ui)
	if not child_entered_tree.is_connected(_on_hud_child_entered):
		child_entered_tree.connect(_on_hud_child_entered)
	if not child_exiting_tree.is_connected(_on_hud_child_exited):
		child_exiting_tree.connect(_on_hud_child_exited)
	_ensure_lowest_z()
	_hide_scene_back_button()
	# Phase 2 runs on the next _process tick so it stays out of map_world entry_timings["hud"].
	# Public open_*/show_* paths call _ensure_hud_phase2() if chrome is needed sooner.
	# Also defer once: SceneTree --script tests often await only one process_frame, which can
	# resume before this node's first _process; idle deferred still keeps phase2 off the entry path.
	_pending_hud_phase2 = true
	call_deferred("_ensure_hud_phase2")

func _ensure_hud_phase2() -> void:
	if _hud_phase2_done:
		_pending_hud_phase2 = false
		return
	_pending_hud_phase2 = false
	_build_hud_phase2()

func _build_hud_phase2() -> void:
	if _hud_phase2_done:
		return
	_hud_phase2_done = true
	if _bag_panel == null:
		_bag_panel = BagPanel.new(self)
	if _equip_panel == null:
		_equip_panel = EquipPanel.new(self)
	if _npc_dialog == null:
		_npc_dialog = NpcDialog.new(self)
	if theme == null:
		theme = MuTheme.load_theme()
	if _skill_aim == null:
		_skill_aim = preload("res://scripts/ui/skill_range_indicator.gd").new()
		_skill_aim.hud = self
		add_child(_skill_aim)
		for i in range(mini(4, _skill_buttons.size())):
			_skill_aim.bind_button(_skill_buttons[i], i)
	_build_touch_ui_secondary()
	GameApp.attr_sync.connect(func(_attrs: Dictionary):
		if not _login_skills_checked: _refresh_skill_guide())
	GameApp.skill_sync.connect(func(_skills: Array): _refresh_skill_guide())
	GameApp.learn_skill_result.connect(func(_result: Dictionary): _refresh_skill_guide())
	GameApp.exp_gain.connect(func(data: Dictionary):
		if data.get("leveledUp", false): _refresh_skill_guide())
	_npc_text_scroll = ScrollContainer.new()
	_npc_text_scroll.name = "NpcTextScroll"
	_npc_text_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_npc_text_scroll.visible = false
	if _panel_host:
		_panel_host.add_child(_npc_text_scroll)
	else:
		add_child(_npc_text_scroll)
	_npc_text_label = Label.new()
	_npc_text_label.name = "NpcTextLabel"
	_npc_text_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_npc_text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_npc_text_label.add_theme_font_size_override("font_size", MuTheme.FS_SMALL)
	_npc_text_label.add_theme_color_override("font_color", MuTheme.TEXT_MAIN)
	_npc_text_scroll.add_child(_npc_text_label)
	dialog_scroll = ScrollContainer.new()
	dialog_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	if _panel_host:
		_panel_host.add_child(dialog_scroll)
	else:
		add_child(dialog_scroll)
	dialog_actions = VBoxContainer.new()
	dialog_actions.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dialog_scroll.add_child(dialog_actions)
	quest_tracker = Button.new()
	quest_tracker.name = "QuestTracker"
	quest_tracker.custom_minimum_size.y = 44
	quest_tracker.add_theme_font_size_override("font_size", MuTheme.FS_TINY)
	quest_tracker.add_theme_color_override("font_color", MuTheme.TEXT_MAIN)
	quest_tracker.pressed.connect(func() -> void:
		if _tracker_tab == "story":
			open_story()
			return
		if _tracker_tab == "party":
			_open_quest_panel(0)
			return
		var world := get_tree().get_first_node_in_group("movement_authority")
		var id := GameApp.quest_state.tracked_id()
		if GameApp.quest_state.remote_ready(id):
			GameApp.send_quest_complete(id)
			return
		if world and world._adventure.navigate_quest(id): return
		_open_quest_panel(0)
	)
	add_child(quest_tracker)
	_wire_press_scale(quest_tracker)
	quest_log_button = Button.new()
	quest_log_button.name = "QuestLogButton"
	quest_log_button.text = "任务"
	quest_log_button.focus_mode = Control.FOCUS_NONE
	quest_log_button.custom_minimum_size = Vector2(46, 44)
	quest_log_button.add_theme_font_size_override("font_size", MuTheme.FS_SMALL)
	quest_log_button.pressed.connect(func() -> void:
		if _tracker_tab == "quest":
			_open_quest_panel(0)
		else:
			_tracker_tab = "quest"
			_tracker_collapsed = false
			_quest_changed()
	)
	add_child(quest_log_button)
	_wire_press_scale(quest_log_button)
	_tracker_party_btn = Button.new()
	_tracker_party_btn.name = "TrackerPartyTab"
	_tracker_party_btn.text = "队伍"
	_tracker_party_btn.focus_mode = Control.FOCUS_NONE
	_tracker_party_btn.custom_minimum_size = Vector2(46, 44)
	_tracker_party_btn.add_theme_font_size_override("font_size", MuTheme.FS_SMALL)
	_tracker_party_btn.pressed.connect(func() -> void:
		var roster := get_node_or_null("PartyRoster")
		if roster: roster.set_open(true)
	)
	add_child(_tracker_party_btn)
	_wire_press_scale(_tracker_party_btn)
	_story_tab = Button.new()
	_story_tab.text = "主线"
	_story_tab.focus_mode = Control.FOCUS_NONE
	_story_tab.add_theme_font_size_override("font_size", MuTheme.FS_SMALL)
	_story_tab.pressed.connect(func():
		_tracker_tab = "story"
		_tracker_collapsed = false
		_quest_changed()
		open_story()
	)
	add_child(_story_tab)
	GameApp.story_changed.connect(func():
		_quest_changed()
		_layout_quest_ui()
		_sync_panel_chrome_visibility()
	)
	_tracker_toggle_btn = Button.new()
	_tracker_toggle_btn.name = "TrackerCollapseBtn"
	_tracker_toggle_btn.text = "▼"
	_tracker_toggle_btn.focus_mode = Control.FOCUS_NONE
	_tracker_toggle_btn.custom_minimum_size = Vector2(44, 44)
	_tracker_toggle_btn.add_theme_font_size_override("font_size", MuTheme.FS_TINY)
	_tracker_toggle_btn.pressed.connect(func() -> void:
		_tracker_collapsed = not _tracker_collapsed
		_quest_changed()
	)
	add_child(_tracker_toggle_btn)
	_wire_press_scale(_tracker_toggle_btn)
	if not GameApp.story.is_empty(): _tracker_tab = "story"
	add_child(onboarding)
	add_child(errands)
	add_child(quest_feedback)
	GameApp.quest_state.auto_tracked.connect(_track_new_quest)
	GameApp.quest_state.changed.connect(_quest_changed)
	GameApp.quest_state.turned_in.connect(func(id: int):
		var old := get_node_or_null("QuestFanfare")
		if old: old.free()
		var banner := preload("res://scripts/ui/quest_fanfare.gd").new(id)
		banner.name = "QuestFanfare"
		add_child(banner))
	_quest_changed()
	_map_title = Label.new()
	_map_title.name = "MinimapTitle"
	_map_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_map_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_map_title.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	_map_title.add_theme_font_size_override("font_size", MuTheme.FS_SMALL)
	_map_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	add_child(_map_title)
	_refresh_map_title()
	_event_banner = preload("res://scripts/ui/event_banner.gd").new()
	add_child(_event_banner)
	var target_frame := preload("res://scripts/ui/target_frame.gd").new()
	add_child(_combo)
	_combo.fit(_safe_rect())
	add_child(target_frame)
	target_frame.visibility_changed.connect(_sync_contest_lane)
	add_child(preload("res://scripts/ui/death_revive_ui.gd").new())
	add_child(preload("res://scripts/ui/buff_bar.gd").new())
	add_child(preload("res://scripts/ui/better_gear_prompt.gd").new())
	add_child(preload("res://scripts/ui/party_roster.gd").new())
	var chat := preload("res://scripts/ui/chat_box.gd").new()
	chat.private_requested.connect(open_friends)
	add_child(chat)
	add_child(preload("res://scripts/ui/skill_levelup_float.gd").new())
	item_detail = preload("res://scripts/ui/item_detail.gd").new()
	item_detail.hud = self
	item_detail.z_index = 20
	add_child(item_detail)
	GameApp.inventory.changed.connect(_refresh_inventory)
	if not GameApp.ping_updated.is_connected(set_ping_ms):
		GameApp.ping_updated.connect(set_ping_ms)
	set_ping_ms(GameApp.last_rtt_ms)
	_layout_touch_ui()
	_red_dots = load("res://scripts/ui/red_dot_registry.gd").new(self)
	_red_dots.attach(self)
	_ensure_lowest_z()
	GameApp.journey_changed.connect(_refresh_journey)
	_refresh_journey()
	GameApp.offline_rewards_changed.connect(_refresh_offline_rewards)
	_refresh_offline_rewards()
	_refresh_skill_guide()

func _refresh_offline_rewards() -> void:
	if GameApp.offline_rewards.is_empty():
		if _offline_popup:
			_offline_popup.hide()
	elif not _offline_entry:
		_offline_entry = Button.new()
		_offline_entry.name = "OfflineEntry"
		_offline_entry.text = "离线收益"
		_offline_entry.size = Vector2(102, 44)
		MuTheme.apply_chrome_button(_offline_entry, "primary")
		_offline_entry.pressed.connect(_open_offline_rewards)
		add_child(_offline_entry)
		_layout_touch_ui()
	if GameApp.offline_popup_pending:
		_open_offline_rewards()
	_sync_panel_chrome_visibility()

func _open_offline_rewards() -> void:
	GameApp.offline_popup_pending = false
	if not _offline_popup:
		_offline_popup = preload("res://scripts/ui/offline_rewards.gd").new()
		add_child(_offline_popup)
		_wire_overlay_chrome(_offline_popup)
		_offline_popup.visibility_changed.connect(_welcome_back, CONNECT_DEFERRED)
	_offline_popup.show()
	_offline_popup.queue_redraw()

func _exit_tree() -> void:
	if GameApp.ping_updated.is_connected(set_ping_ms):
		GameApp.ping_updated.disconnect(set_ping_ms)

func _vp() -> Vector2:
	if _test_vp.x > 0.0 and _test_vp.y > 0.0:
		return _test_vp
	return get_viewport_rect().size

## Overridable wrapper around DisplayServer.get_display_safe_area() (screen coords).
func _display_safe_area() -> Rect2i:
	if _safe_area_override != null:
		return _safe_area_override as Rect2i
	return DisplayServer.get_display_safe_area()

## Safe area mapped into this HUD's viewport coordinate space.
## Scales window-local safe pixels by get_window().size → _vp().
func _safe_rect() -> Rect2:
	var vp := _vp()
	var win := get_window()
	var win_size := Vector2(win.size) if win != null else Vector2.ZERO
	if win_size.x <= 0.0 or win_size.y <= 0.0:
		return Rect2(Vector2.ZERO, vp)
	var safe_screen := _display_safe_area()
	var win_pos := Vector2(DisplayServer.window_get_position())
	var local_pos := Vector2(safe_screen.position) - win_pos
	var local_end := local_pos + Vector2(safe_screen.size)
	local_pos = local_pos.clamp(Vector2.ZERO, win_size)
	local_end = local_end.clamp(Vector2.ZERO, win_size)
	if local_end.x <= local_pos.x or local_end.y <= local_pos.y:
		return Rect2(Vector2.ZERO, vp)
	var scale := vp / win_size
	return Rect2(local_pos * scale, (local_end - local_pos) * scale)

func _portrait_origin() -> Vector2:
	return _vitals._portrait_origin()

func _attack_center() -> Vector2:
	return _skill_pad._attack_center()

func _refresh_map_title() -> void:
	_top_bar._refresh_map_title()


const FrameObserver = preload("res://scripts/game/frame_observer.gd")
var _sample_label: Label
var _icon_geometry: Dictionary = {}
var _redraw_elapsed := 0.0

func _process(delta: float) -> void:
	if _pet_seconds > 0: _refresh_pet_timer()
	if _pending_hud_phase2:
		_ensure_hud_phase2()
	var static_key := [_vp(), active_skill_idx, GameApp.my_class, GameApp.skill_levels_version, _skill_icon_path(0), _skill_icon_path(1), _skill_icon_path(2), _skill_icon_path(3)]
	if static_key != _static_key:
		_static_key = static_key
		_static_skills.queue_redraw()
	FrameObserver.sample()
	_fps_elapsed += delta
	if _fps_elapsed >= 0.5:
		_fps_elapsed = fmod(_fps_elapsed, 0.5)
		_refresh_fps()
	if _dash_button:
		var ctrl := _player_controller()
		var remaining := 0.0
		if ctrl and is_instance_valid(ctrl.map_world) and ctrl.map_world.has_method("dash_cooldown"):
			remaining = ctrl.map_world.dash_cooldown()
		_dash_button.modulate = Color(0.55, 0.55, 0.55) if remaining > 0.0 else Color.WHITE
	if _map_title != null:
		if _title_map_id != GameApp.map_id:
			_refresh_map_title()
		var banner: Rect2 = _minimap_circle_info(_minimap_rect(_vp()))["banner"]
		_map_title.position = banner.position + Vector2(3, 0)
		_map_title.size = banner.size - Vector2(6, 0)
	_skill_flash = maxf(0.0, _skill_flash - delta)
	var skill_cd_busy := false
	for i in range(4):
		var rem := _skill_cd_remaining(i)
		if _skill_slot_filled(i) and _skill_cd_prev[i] > 0.0 and rem <= 0.0:
			_skill_cd_end_flash[i] = SKILL_CD_FLASH_SEC
		_skill_cd_prev[i] = rem
		_skill_cd_end_flash[i] = maxf(0.0, _skill_cd_end_flash[i] - delta)
		if rem > 0.0 or _skill_cd_end_flash[i] > 0.0:
			skill_cd_busy = true
	# 视口尺寸变化（旋转屏幕 / 窗口缩放）时重新摆放触控按钮。
	if _vp() != _last_vp:
		_layout_touch_ui()
	# Class can change while this HUD lives; tooltips / empty-slot visibility follow the live mapping.
	var skill_vis_changed := false
	for i in range(_skill_buttons.size()):
		_skill_buttons[i].tooltip_text = _skill_display_name(i)
		if i < 4:
			var filled := _skill_slot_filled(i)
			_skill_buttons[i].disabled = not filled
			if _skill_buttons[i].visible != filled:
				_skill_buttons[i].visible = filled
				skill_vis_changed = true
	if skill_vis_changed:
		_layout_touch_ui()
	# Keep the banner up between a backoff timer expiring and the socket opening.
	var reconnecting := GameApp.session_state == GameApp.SessionState.RECONNECTING or (GameApp.client != null and GameApp.client.is_reconnecting())
	var alpha := move_toward(_reconnect_alpha, 1.0 if reconnecting else 0.0, delta / (0.12 if reconnecting else 0.16))
	if alpha != _reconnect_alpha:
		_reconnect_alpha = alpha
		queue_redraw()
	_redraw_elapsed += delta
	var excellent_open := _panel == "bag" or _panel == "equip"
	var auto_busy := _auto_adventure_enabled()
	if _redraw_elapsed >= 0.125 or _skill_flash > 0.0 or skill_cd_busy or excellent_open or auto_busy:
		_redraw_elapsed = 0.0
		queue_redraw()
		if _panel_layer != null and excellent_open:
			_panel_layer.queue_redraw()

func _auto_adventure_enabled() -> bool:
	var ctrl := _player_controller()
	if ctrl == null:
		return false
	var mw: Node = ctrl.get("map_world")
	if mw == null:
		return false
	var adv: Variant = mw.get("_adventure")
	return adv != null and bool(adv.get("enabled"))

func _input(event: InputEvent) -> void:
	if event is InputEventKey and _panel == "bag" and get_viewport().gui_get_focus_owner() is LineEdit:
		return
	var modal := get_node_or_null("AFKReport")
	if not modal:
		modal = get_node_or_null("SkillsPanel/RuneUI")
	if not modal:
		modal = get_node_or_null("SalvageUI")
	if not modal:
		modal = get_node_or_null("PresetUI")
	if not modal:
		modal = get_node_or_null("EquipCompare")
	if modal:
		if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
			modal.queue_free()
			get_viewport().set_input_as_handled()
		return
	var chat := get_node_or_null("ChatBox")
	if chat:
		chat.handle_outside(event)
		if event is InputEventKey and chat.wheel.visible:
			if event.keycode == KEY_ESCAPE and event.pressed:
				chat.wheel.hide()
				get_viewport().set_input_as_handled()
			return
		if event is InputEventKey and chat.is_expanded() and get_viewport().gui_get_focus_owner() is LineEdit: return
	if event is InputEventKey and event.pressed and not event.echo:
		var market := get_node_or_null("MarketUI")
		if market:
			if event.keycode == KEY_ESCAPE:
				market.queue_free()
				get_viewport().set_input_as_handled()
			return # Let search and price fields receive HUD shortcuts as text.
		match event.keycode:
			KEY_V: open_bag()
			KEY_I: open_equip()
			KEY_M: open_map()
			KEY_ESCAPE:
				if not dismiss_front():
					close_panel()
			KEY_Q:
				use_hp_potion()
			KEY_E:
				use_mp_potion()
			_:
				return
		get_viewport().set_input_as_handled()
		queue_redraw()

func arrive_at_npc(npc_id: int) -> void:
	if _panel != "" or _has_blocking_overlay(): return
	var title := "酒吧老板" if npc_id == 3 else "任务 NPC"
	var world := _map_world()
	if world:
		for entity in world._entities.values():
			if entity.kind == 2 and int(entity.get_meta("npc_tpl_id", entity.entity_id)) == npc_id:
				title = entity.display_name
				break
	show_npc_dialog(npc_id, title)
	request_npc_dialog(npc_id)

func request_npc_dialog(npc_id: int) -> void:
	_npc_dialog.request_npc_dialog(npc_id)

func _on_npc_frame(cmd: int, seq: int, payload: Variant) -> void:
	_npc_dialog._on_npc_frame(cmd, seq, payload)

func show_npc_dialog(npc_id: int, title: String) -> void:
	_ensure_hud_phase2()
	_npc_dialog.show_npc_dialog(npc_id, title)

## ==================== 面板开关（键盘与触控按钮共用同一套入口） ====================
## 背包 / 装备 / 地图：键盘 V/I/M 与菜单面板内按钮调用的是同一组函数。
func open_bag() -> void:
	_ensure_hud_phase2()
	_bag_panel.reset_filters()
	bag_slot_filter = ""
	toggle_panel("bag")

## B: empty equip slot → bag filtered to that part (weapon/shield/ring/…).
func open_bag_for_slot(slot_key: String) -> void:
	_ensure_hud_phase2()
	_bag_panel.reset_filters()
	bag_slot_filter = slot_key
	if item_detail:
		item_detail.close()
	open_panel("bag")

func open_equip() -> void:
	toggle_panel("equip")
	if _equip_panel:
		_equip_panel.refresh()
	if _red_dots:
		_red_dots.refresh()

func open_map() -> void:
	toggle_panel("map")

func _ui_prefetch() -> Node:
	return get_node_or_null("UiPrefetch")

func open_rank() -> void:
	_ensure_hud_phase2()
	close_panel()
	var existing := get_node_or_null("RankUI")
	if existing:
		existing.queue_free()
	var pref := _ui_prefetch()
	var ui: Control = pref.take_panel("rank") if pref else load("res://scripts/ui/rank_ui.gd").new()
	ui.name = "RankUI"
	ui.z_index = 22
	add_child(ui)
	_wire_overlay_chrome(ui)

func open_market(slot: int = -1) -> void:
	_ensure_hud_phase2()
	close_panel()
	if get_node_or_null("MarketUI"):
		return
	var ui = load("res://scripts/ui/market_ui.gd").new()
	ui.name = "MarketUI"
	ui.initial_slot = slot
	ui.z_index = 22
	add_child(ui)
	_wire_overlay_chrome(ui)

func open_mail() -> void:
	_ensure_hud_phase2()
	close_panel()
	if _red_dots:
		_red_dots.clear_on_open("mail")
	var existing := get_node_or_null("MailUI")
	if existing:
		existing.queue_free()
	var pref := _ui_prefetch()
	var ui: Control = pref.take_panel("mail") if pref else load("res://scripts/ui/mail_ui.gd").new()
	ui.name = "MailUI"
	ui.z_index = 22
	add_child(ui)
	_wire_overlay_chrome(ui)

func open_guild() -> void:
	_ensure_hud_phase2()
	close_panel()
	if _red_dots:
		_red_dots.clear_on_open("guild")
	var existing := get_node_or_null("GuildUI")
	if existing:
		existing.queue_free()
	var pref := _ui_prefetch()
	var ui: Control = pref.take_panel("guild") if pref else load("res://scripts/ui/guild_ui.gd").new()
	ui.name = "GuildUI"
	ui.z_index = 22
	add_child(ui)
	_wire_overlay_chrome(ui)

func open_skills() -> void:
	_ensure_hud_phase2()
	if _level_banner_action == "skills":
		_level_banner.hide()
	close_panel()
	var existing := get_node_or_null("SkillsPanel")
	if existing:
		existing.queue_free()
	var ui: Control = load("res://scripts/ui/skills_panel.gd").new()
	ui.name = "SkillsPanel"
	ui.z_index = 22
	add_child(ui)
	_wire_overlay_chrome(ui)

func open_menu() -> void:
	toggle_panel("menu")

## G1：活动日程页（1055），覆盖在 HUD 上，关闭即释放。
## X1: settings overlay (操作 / 画面 / 声音). Same overlay pattern as rank/mail.
func open_settings() -> Control:
	_ensure_hud_phase2()
	close_panel()
	var existing := get_node_or_null("SettingsUI")
	if existing:
		existing.free()
	var pref := _ui_prefetch()
	var ui: Control = pref.take_panel("settings", _height_camera) if pref else load("res://scripts/ui/settings_ui.gd").new(_height_camera)
	ui.z_index = 22
	add_child(ui)
	_wire_overlay_chrome(ui)
	return ui

func open_bosses() -> Control:
	close_panel()
	var ui := preload("res://scripts/ui/boss_ui.gd").new()
	ui.navigate.connect(func(goal: Dictionary) -> void:
		var world := _map_world()
		if world and world._adventure.navigate_boss(goal):
			ui.queue_free()
		else:
			GameApp.toast.emit("当前无法前往该刷新点")
	)
	add_child(ui)
	_wire_overlay_chrome(ui)
	return ui

func _on_tower_changed(_data: Dictionary) -> void:
	_refresh_map_title()
	_sync_panel_chrome_visibility()

var _online_toast: Button

func _show_online_friend(who: String) -> void:
	if who.is_empty(): return
	if is_instance_valid(_online_toast): _online_toast.queue_free()
	var same_map := true
	for row in GameApp.friend_state.get("rows", []):
		if row.name == who:
			same_map = row.get("map", GameApp.map_id) == GameApp.map_id
			break
	var invite := Button.new()
	_online_toast = invite
	invite.name = "OnlineFriend"
	invite.text = "好友 %s 上线了   ·   %s" % [who.left(10), "邀请组队" if same_map else "查看好友"]
	invite.clip_text = true
	# Presence is HUD chrome, not a modal (z >= 20 hides chat and controls).
	invite.z_index = 18
	PanelSkin.chip(invite, true, false)
	add_child(invite)
	invite.size = Vector2(344, 44)
	invite.add_theme_font_size_override("font_size", 15)
	var dismiss := Button.new()
	dismiss.text = "✕"
	PanelSkin.chip(dismiss)
	dismiss.position.x = 348
	invite.add_child(dismiss)
	dismiss.pressed.connect(invite.queue_free)
	_place_online_toast(_safe_rect())
	invite.pressed.connect(func():
		if same_map: GameApp.friend_action("invite", who)
		else: open_friends()
		invite.queue_free())
	invite.create_tween().tween_interval(7).finished.connect(invite.queue_free)

func _place_online_toast(safe: Rect2) -> void:
	if is_instance_valid(_online_toast):
		_online_toast.position = Vector2(safe.get_center().x - 196, safe.position.y + 74)

func _friend_alert(data: Dictionary) -> void:
	if data.has("onlineFriend"): _show_online_friend(data.onlineFriend)
	var count := 0
	for row in data.get("rows", []):
		count += int(row.get("unread", 0)) + int(row.kind == "request")
	_friend_badge.visible = count > 0
	_friend_badge.text = str(count) if count < 100 else "99+"
	_friend_button.text = "好友" if not count else "好友 · " + _friend_badge.text

func open_friends() -> Control:
	close_panel()
	var ui := preload("res://scripts/ui/friend_ui.gd").new()
	ui.name = "FriendUI"
	add_child(ui)
	_wire_overlay_chrome(ui)
	return ui

func open_mentor() -> Control:
	close_panel()
	var ui := preload("res://scripts/ui/mentor_ui.gd").new()
	ui.name = "MentorUI"
	add_child(ui)
	_wire_overlay_chrome(ui)
	return ui

func open_arena() -> Control:
	close_panel()
	var ui := preload("res://scripts/ui/arena_ui.gd").new()
	ui.name = "ArenaUI"
	add_child(ui)
	_wire_overlay_chrome(ui)
	return ui

func open_pass() -> Control:
	close_panel()
	var ui := preload("res://scripts/ui/pass_ui.gd").new()
	ui.name = "PassUI"
	add_child(ui)
	_wire_overlay_chrome(ui)
	return ui

func _refresh_journey() -> void:
	if GameApp.journey.is_empty(): return
	var state := GameApp.journey
	var ready: bool = (state.daily + state.guide).any(func(row): return row.ready)
	if _journey_button:
		_journey_button.text = ("回归礼包" if state.day else "新手引导") + ("  ◆" if ready else "")
	if int(state.start) > 0 and GameApp.journey_seen != int(state.start):
		call_deferred("_welcome_back")

func _welcome_back() -> void:
	var start := int(GameApp.journey.get("start", 0))
	if start == 0 or GameApp.journey_seen == start or not is_inside_tree(): return
	if _offline_popup and _offline_popup.visible: return
	GameApp.journey_seen = start
	open_journey()

const Journey = preload("res://scripts/ui/journey_ui.gd")

func open_journey(handbook := false) -> void:
	close_panel()
	if get_node_or_null("JourneyUI"): return
	var ui := Journey.new()
	ui.name = "JourneyUI"
	ui.travel.connect(_journey_travel)
	add_child(ui)
	if handbook: ui.show_handbook()
	_wire_overlay_chrome(ui)

func _journey_travel(step: int) -> void:
	match step:
		0:
			var world := _map_world()
			if not world or not world._adventure.navigate_to(world._adventure._monster_destination(1)):
				GameApp.toast.emit("请前往勇者大陆猎杀怪物")
		1: open_bag()
		2: open_skills()
		3: open_guild()
		4: open_market()
		5: open_tower()
		Journey.START:
			var world := _map_world()
			if not world or not world._adventure.navigate_quest(1):
				_open_quest_panel(1)
		Journey.GEAR: open_equip()
		Journey.MENTOR: open_mentor()
		Journey.DAILY: open_daily()
		Journey.WEEK: open_sevenday()

func open_sevenday() -> Control:
	close_panel()
	var ui := preload("res://scripts/ui/sevenday_ui.gd").new()
	ui.name = "SevenDayUI"
	add_child(ui)
	_wire_overlay_chrome(ui)
	return ui

func open_story() -> void:
	if has_node("StoryUI"): return
	close_panel()
	var ui := preload("res://scripts/ui/story_ui.gd").new()
	ui.name = "StoryUI"
	add_child(ui)
	_wire_overlay_chrome(ui)

func open_achievements() -> Control:
	close_panel()
	var ui := preload("res://scripts/ui/achievement_ui.gd").new()
	ui.name = "AchievementUI"
	add_child(ui)
	_wire_overlay_chrome(ui)
	return ui

func _next_pet() -> int:
	var collection: Dictionary = GameApp.sprites.get("pets",{}).get("collection",{})
	var levels: Array = collection.get("levels",[])
	var active := int(collection.get("active",0))
	for offset in levels.size():
		var i := (active + offset) % levels.size()
		if int(levels[i]) < 1 or i+1 == active: continue
		var away := false
		for trip in GameApp.sprites.get("expedition",{}).get("trips",[]):
			if int(trip.agent) == i+1: away = true
		if not away: return i+1
	return 0

func _refresh_pet_timer() -> void:
	var pets: Dictionary = GameApp.sprites.get("pets", {})
	var left := maxi(0, int(pets.get("heal_deadline_ticks", 0)) - Time.get_ticks_msec())
	var seconds := ceili(left / 1000.0)
	if seconds == _pet_seconds: return
	_pet_seconds = seconds
	_pet_heal.disabled = seconds > 0
	_pet_heal.text = "宠疗%d" % seconds if seconds else "宠疗"

func _pet_command(heal: bool) -> void:
	var p: Dictionary = GameApp.sprites.get("pets", {}).get("collection", {})
	var action := "pet_loot_off" if p.get("autoLoot", false) else "pet_loot_on"
	GameApp.sprite_action("pet_heal" if heal else action, int(p.get("active", 0)))

func _refresh_companion_keys(_data: Dictionary = {}) -> void:
	var pets: Dictionary = GameApp.sprites.get("pets", {})
	var loot := bool(pets.get("collection", {}).get("autoLoot", false))
	_pet_loot.text = "拾开" if loot else "拾关"
	_pet_loot.tooltip_text = "宠物自动拾取 · 独立于角色拾取"
	_top_bar._apply_menu_chrome_style(_pet_loot, loot)
	_pet_heal.tooltip_text = "宠物治疗 · 回复最大生命 %d%%" % int(pets.get("heal", 0))
	_refresh_pet_timer()
	var active := int(GameApp.sprites.get("pets",{}).get("collection",{}).get("active",0))
	_quick_pet.text = ("换宠" if _next_pet() else "收宠") if active else "唤宠"
	_pet_heal.visible = _quick_pet.visible and active > 0 and int(pets.get("heal", 0)) > 0
	_pet_loot.visible = _pet_heal.visible
	_quick_ride.text = "下骑" if int(GameApp.mounts.get("mount",0)) else "上骑"
	var stamina := int(GameApp.mounts.get("stamina", 0))
	var boosted := bool(GameApp.mounts.get("sprinting", false))
	_sprint.text = ("疾驰中" if boosted else "疾驰") + " · %d" % stamina
	_sprint.disabled = boosted or stamina < 40
	_jump.disabled = stamina < 20
	_show_ride_actions(_quick_ride.visible)

func _show_ride_actions(chrome: bool) -> void:
	_sprint.visible = chrome and int(GameApp.mounts.get("mount", 0)) > 0 and GameApp.mounts.has("stamina")
	_jump.visible = _sprint.visible and GameApp.map_id == "dungeon"

func _swap_pet() -> void:
	var id := _next_pet()
	var active := int(GameApp.sprites.get("pets",{}).get("collection",{}).get("active",0))
	if id: GameApp.sprite_action("pet_follow",id)
	elif active: GameApp.sprite_action("pet_rest",active)
	else: open_sprite().call("_select",5)

func _toggle_ride() -> void:
	var id := int(GameApp.mounts.get("equipped",0))
	if int(GameApp.mounts.get("mount",0)): GameApp.mount_action("dismiss")
	elif id: GameApp.mount_action("summon",id)
	else: open_mount()

func open_sprite() -> Control:
	close_panel()
	var ui := preload("res://scripts/ui/sprite_ui.gd").new()
	ui.name = "SpriteUI"
	add_child(ui)
	_wire_overlay_chrome(ui)
	return ui

func open_mount() -> Control:
	close_panel()
	var ui := preload("res://scripts/ui/mount_ui.gd").new()
	ui.name = "MountUI"
	add_child(ui)
	_wire_overlay_chrome(ui)
	return ui

func open_tower() -> Control:
	close_panel()
	var ui := preload("res://scripts/ui/tower_ui.gd").new()
	ui.name = "TowerUI"
	add_child(ui)
	_wire_overlay_chrome(ui)
	return ui

func open_daily() -> Control:
	close_panel()
	var ui: Control = preload("res://scripts/ui/daily_ui.gd").new()
	ui.z_index = 22
	add_child(ui)
	_wire_overlay_chrome(ui)
	return ui

func open_events() -> Control:
	close_panel()
	if _red_dots:
		_red_dots.clear_on_open("event")
	var ui: Control = preload("res://scripts/ui/event_ui.gd").new()
	ui.z_index = 22
	add_child(ui)
	_wire_overlay_chrome(ui)
	return ui

func _wire_overlay_chrome(ui: Control) -> void:
	if ui == null:
		return
	if not ui.tree_exited.is_connected(_sync_panel_chrome_visibility):
		ui.tree_exited.connect(_sync_panel_chrome_visibility)
	if not ui.visibility_changed.is_connected(_sync_panel_chrome_visibility):
		ui.visibility_changed.connect(_sync_panel_chrome_visibility)
	_sync_panel_chrome_visibility()

func _on_hud_child_entered(child: Node) -> void:
	if child is Control and (child as CanvasItem).z_index >= 20:
		call_deferred("_wire_overlay_chrome", child as Control)

func _on_hud_child_exited(_child: Node) -> void:
	call_deferred("_sync_panel_chrome_visibility")

func _has_blocking_overlay() -> bool:
	for c in get_children():
		if not (c is CanvasItem) or not is_instance_valid(c) or c.is_queued_for_deletion():
			continue
		if c == item_detail and not _is_detail_open():
			continue
		var ci := c as CanvasItem
		if ci.visible and ci.z_index >= 20:
			return true
	for n in ["RankUI", "MarketUI", "MailUI", "GuildUI", "SkillsPanel", "SettingsUI", "EventUI", "BossUI", "ShopUI", "QuestUI", "ChaosUI", "VaultUI"]:
		var node := get_node_or_null(n) as Control
		if node != null and is_instance_valid(node) and not node.is_queued_for_deletion() and node.visible:
			return true
	return false

## 打开指定面板；会隐藏顶部 HUD 铬层，避免盖住面板。
## U11：从 0.92 倍 / 透明过渡到 1 / 不透明（0.12s）；动画不锁输入。
func open_panel(name_: String) -> void:
	if name_.is_empty():
		close_panel()
		return
	if name_ != "bag":
		bag_slot_filter = ""
	_ensure_hud_phase2()
	_kill_panel_tween()
	_panel_closing = false
	_panel = name_
	_refresh_panels()
	_sync_panel_chrome_visibility()
	_begin_panel_open_anim()
	queue_redraw()

## 关闭当前面板（Esc / 再次点击同一个按钮）。
## U11：0.08s 缩放到 0.92 并淡出；逻辑 _panel 在动画结束后清空（关闭中仍挡铬层/遮罩）。
func close_panel() -> void:
	if item_detail:
		item_detail.close()
	if _panel == "":
		_sync_panel_chrome_visibility()
		return
	if _panel_closing:
		return
	_kill_panel_tween()
	_panel_closing = true
	_sync_panel_host_pivot()
	if _panel_host == null:
		_complete_panel_close()
		return
	var tw := create_tween()
	_panel_tween = tw
	tw.set_parallel(true)
	tw.tween_property(_panel_host, "scale", Vector2(0.92, 0.92), PANEL_CLOSE_SEC)
	tw.tween_property(_panel_host, "modulate:a", 0.0, PANEL_CLOSE_SEC)
	tw.chain().tween_callback(_complete_panel_close)

## 同名面板再次调用 = 关闭（与旧的键盘切换行为一致）。
func toggle_panel(name_: String) -> void:
	if _panel == name_:
		close_panel()
	else:
		open_panel(name_)

## A: detail layer first — Esc / outside tap close detail only; panel stays.
func _is_detail_open() -> bool:
	return item_detail != null and int(item_detail.selected) >= 0

func dismiss_front() -> bool:
	if is_instance_valid(_timed.overlay):
		_timed.overlay.queue_free()
		return true
	if not _is_detail_open():
		return false
	item_detail.close()
	return true

func _kill_panel_tween() -> void:
	if _panel_tween != null and is_instance_valid(_panel_tween):
		_panel_tween.kill()
	_panel_tween = null

func _sync_panel_host_pivot() -> void:
	if _panel_host == null or _panel == "":
		return
	var center := _panel_rect(_vp()).get_center()
	_panel_host.pivot_offset = center

func _reset_panel_host_transform() -> void:
	if _panel_host == null:
		return
	_panel_host.scale = Vector2.ONE
	_panel_host.modulate = Color(1, 1, 1, 1)
	_panel_host.pivot_offset = Vector2.ZERO

func _begin_panel_open_anim() -> void:
	if _panel_host == null:
		return
	_sync_panel_host_pivot()
	_panel_host.scale = Vector2(0.92, 0.92)
	_panel_host.modulate = Color(1, 1, 1, 0)
	var tw := create_tween()
	_panel_tween = tw
	tw.set_parallel(true)
	tw.tween_property(_panel_host, "scale", Vector2.ONE, PANEL_OPEN_SEC)
	tw.tween_property(_panel_host, "modulate:a", 1.0, PANEL_OPEN_SEC)
	tw.chain().tween_callback(func() -> void:
		if _panel_host == null:
			return
		_panel_host.scale = Vector2.ONE
		_panel_host.modulate = Color(1, 1, 1, 1)
		_panel_tween = null
	)

func _complete_panel_close() -> void:
	_panel_closing = false
	_panel_tween = null
	_panel = ""
	bag_slot_filter = ""
	_refresh_panels()
	_sync_panel_chrome_visibility()
	_reset_panel_host_transform()
	queue_redraw()

func _wire_press_scale(b: BaseButton) -> void:
	if b == null:
		return
	b.button_down.connect(_on_press_scale_down.bind(b))
	b.button_up.connect(_on_press_scale_up.bind(b))

func _kill_btn_scale_tween(b: BaseButton) -> void:
	if _btn_scale_tweens.has(b):
		var old: Variant = _btn_scale_tweens[b]
		if old is Tween and is_instance_valid(old):
			(old as Tween).kill()
		_btn_scale_tweens.erase(b)

func _on_press_scale_down(b: BaseButton) -> void:
	if not is_instance_valid(b):
		return
	_kill_btn_scale_tween(b)
	b.pivot_offset = b.size * 0.5
	b.scale = Vector2(BTN_PRESS_SCALE, BTN_PRESS_SCALE)

func _on_press_scale_up(b: BaseButton) -> void:
	if not is_instance_valid(b):
		return
	_kill_btn_scale_tween(b)
	b.pivot_offset = b.size * 0.5
	var tw := create_tween()
	_btn_scale_tweens[b] = tw
	# Quad ease-out rebound (no BACK overshoot) so scale settles exactly at 1.
	tw.tween_property(b, "scale", Vector2.ONE, 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func() -> void:
		if is_instance_valid(b):
			b.scale = Vector2.ONE
		_btn_scale_tweens.erase(b)
	)

## Potions and vitals are authoritative on the server, including shortcuts.
func use_hp_potion() -> void:
	_skill_pad.use_hp_potion()

func use_mp_potion() -> void:
	_skill_pad.use_mp_potion()

## X11: AFK button shows the configured leash radius while ON.
func _sync_auto_battle_label(world: Node = null) -> void:
	if _auto_battle_button == null:
		return
	if world == null and is_inside_tree():
		world = get_tree().get_first_node_in_group("movement_authority")
	var active: bool = world != null and world.get("_adventure") != null and bool(world._adventure.enabled)
	if active:
		_auto_battle_button.text = "挂机 ON · %d格" % int(world._adventure.radius)
	else:
		_auto_battle_button.text = "挂机 OFF"
	_top_bar._apply_menu_chrome_style(_auto_battle_button, active)

func _on_auto_params_changed() -> void:
	var world := get_tree().get_first_node_in_group("movement_authority") if is_inside_tree() else null
	if world != null and world.get("_adventure") != null and world._adventure.enabled:
		world._adventure.radius = GameApp.auto_radius
	_sync_auto_battle_label(world)

func _on_skill_pad_layout_changed() -> void:
	_layout_touch_ui()
	if _static_skills != null:
		_static_skills.queue_redraw()
	queue_redraw()

## ==================== 触控 UI ====================
## 构造真实的 Button 节点（背包 / 装备 / 地图 / 技能槽），
## 并用透明屏蔽层接管旧 _input 里的“点击 HUD 不落到世界”逻辑。
func _build_touch_ui_core() -> void:
	# Skill pad + portrait only (O11 phase 1). Stick lives in the map scene.
	# Skill-aim indicator is wired in phase 2 (script/scene cost).
	for i in range(SKILLS.size()):
		var b := Button.new()
		b.name = "SkillButton_%d" % i
		b.flat = true
		b.focus_mode = Control.FOCUS_NONE
		b.tooltip_text = _skill_display_name(i)
		if i < 4:
			var filled := _skill_slot_filled(i)
			b.disabled = not filled
			b.visible = filled
		else:
			b.pressed.connect(_on_skill_button_pressed.bind(i))
		add_child(b)
		_wire_press_scale(b)
		_skill_buttons.append(b)
	_attack_button = Button.new()
	_attack_button.name = "AttackButton"
	_attack_button.flat = true
	_attack_button.focus_mode = Control.FOCUS_NONE
	_attack_button.tooltip_text = "普攻"
	_attack_button.pressed.connect(_on_attack_button_pressed)
	add_child(_attack_button)
	_wire_press_scale(_attack_button)
	_dash_button = Button.new()
	_dash_button.name = "DashButton"
	_dash_button.text = ""
	_dash_button.tooltip_text = "突进"
	_dash_button.focus_mode = Control.FOCUS_NONE
	_dash_button.expand_icon = true
	var dash_icon: Texture2D = load("res://assets/ui/skills/skill_1.webp") as Texture2D
	if dash_icon:
		_dash_button.icon = dash_icon
	var dash_style := StyleBoxFlat.new()
	dash_style.bg_color = MuTheme.PANEL_BG
	dash_style.border_color = MuTheme.GOLD
	dash_style.set_border_width_all(2)
	dash_style.set_corner_radius_all(24)
	dash_style.content_margin_left = 6
	dash_style.content_margin_right = 6
	dash_style.content_margin_top = 6
	dash_style.content_margin_bottom = 6
	var dash_hover := dash_style.duplicate()
	dash_hover.bg_color = MuTheme.PANEL_TOP
	dash_hover.border_color = MuTheme.GOLD_HI
	var dash_pressed := dash_style.duplicate()
	dash_pressed.bg_color = MuTheme.INK
	_dash_button.add_theme_stylebox_override("normal", dash_style)
	_dash_button.add_theme_stylebox_override("hover", dash_hover)
	_dash_button.add_theme_stylebox_override("pressed", dash_pressed)
	_dash_button.add_theme_stylebox_override("focus", dash_style)
	_dash_button.pressed.connect(_on_dash_button_pressed)
	add_child(_dash_button)
	_wire_press_scale(_dash_button)
	_target_switch_button = Button.new()
	_target_switch_button.name = "TargetSwitchButton"
	_target_switch_button.text = "切换"
	_target_switch_button.tooltip_text = "切换目标"
	_target_switch_button.focus_mode = Control.FOCUS_NONE
	_target_switch_button.add_theme_font_size_override("font_size", MuTheme.FS_TINY)
	_target_switch_button.add_theme_constant_override("outline_size", 2)
	_target_switch_button.add_theme_color_override("font_outline_color", MuTheme.FONT_OUTLINE)
	_target_switch_button.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	_target_switch_button.add_theme_stylebox_override("normal", dash_style)
	_target_switch_button.add_theme_stylebox_override("hover", dash_hover)
	_target_switch_button.add_theme_stylebox_override("pressed", dash_pressed)
	_target_switch_button.add_theme_stylebox_override("focus", dash_style)
	_target_switch_button.pressed.connect(_skill_pad._on_target_switch_pressed)
	add_child(_target_switch_button)
	_wire_press_scale(_target_switch_button)
	_portrait_button = Button.new()
	_portrait_button.name = "PortraitButton"
	_portrait_button.flat = true
	_portrait_button.focus_mode = Control.FOCUS_NONE
	_portrait_button.tooltip_text = "角色 / 装备 (I)"
	_portrait_button.z_index = 12
	var portrait_empty := StyleBoxEmpty.new()
	for st in ["normal", "hover", "pressed", "focus", "disabled"]:
		_portrait_button.add_theme_stylebox_override(st, portrait_empty)
	_portrait_button.pressed.connect(open_equip)
	add_child(_portrait_button)
	_wire_press_scale(_portrait_button)

func _build_touch_ui() -> void:
	# Full build for callers that expect everything in one shot.
	if _skill_buttons.is_empty():
		_build_touch_ui_core()
	_ensure_hud_phase2()

func _build_touch_ui_secondary() -> void:
	# --- 屏蔽层：应在按钮之下只拦世界点击。phase2 后入队，需立刻抬高技能盘命中。
	_shield_minimap = _make_shield("ShieldMinimap")
	_shield_minimap.tooltip_text = "点击打开大地图 (M)"
	_shield_minimap.gui_input.connect(func(event: InputEvent) -> void:
		if _panel != "" or _has_blocking_overlay():
			return
		var clicked: bool = (event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT and (event as InputEventMouseButton).pressed) or (event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed)
		if clicked:
			open_map()
			get_viewport().set_input_as_handled()
	)
	_shield_bottom = _make_shield("ShieldBottom")
	_raise_skill_pad_hits()
	# U4 A: reuse U1 outside-tap shield as a visible dim; panel draws on _panel_layer above it.
	_shield_panel = ColorRect.new()
	_shield_panel.name = "ShieldPanel"
	_shield_panel.color = MuTheme.PANEL_SHADE
	_shield_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_shield_panel.visible = false
	add_child(_shield_panel)
	_shield_panel.gui_input.connect(_on_npc_panel_input)
	# U11: panel chrome + interactive panel controls share one host for scale/fade.
	# Shield stays a sibling underneath so outside-click / dim stacking (U1/U4) is unchanged.
	_panel_host = Control.new()
	_panel_host.name = "PanelHost"
	_panel_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel_host.z_index = 16
	add_child(_panel_host)
	_panel_layer = Control.new()
	_panel_layer.name = "PanelLayer"
	_panel_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel_layer.z_index = 0
	_panel_host.add_child(_panel_layer)
	_panel_host.add_child(_travel)
	_panel_layer.draw.connect(_on_panel_layer_draw)
	for i in range(80 + EQUIP_KEYS.size()):
		var item_button := Button.new()
		item_button.flat = true
		# PanelLayer paints the textured slots beneath these hit targets.
		var transparent := StyleBoxEmpty.new()
		for state in ["normal", "disabled", "hover", "pressed", "focus"]:
			item_button.add_theme_stylebox_override(state, transparent)
		item_button.focus_mode = Control.FOCUS_NONE
		item_button.clip_text = true
		item_button.add_theme_font_size_override("font_size", MuTheme.FS_SMALL)
		item_button.add_theme_color_override("font_color", MuTheme.TEXT_MAIN)
		item_button.add_theme_color_override("font_hover_color", MuTheme.TEXT_GOLD)
		item_button.add_theme_color_override("font_disabled_color", Color(0.90, 0.80, 0.50, 0.55))
		item_button.pressed.connect(_on_item_pressed.bind(i))
		item_button.gui_input.connect(_on_item_button_gui_input.bind(i))
		_panel_host.add_child(item_button)
		_wire_press_scale(item_button)
		_item_buttons.append(item_button)


	# --- 菜单面板内：背包 / 装备 / 技能 / 地图 / 排行 / 邮件 / 战盟 ---
	var labels := ["背包", "装备", "技能", "地图", "排行", "邮件", "战盟"]
	var keys := ["bag", "equip", "skills", "map", "rank", "mail", "guild"]
	for i in range(labels.size()):
		var b := Button.new()
		b.name = "FnButton_" + str(keys[i])
		b.text = str(labels[i])
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", MuTheme.FS_BODY)
		b.pressed.connect(_on_fn_button_pressed.bind(str(keys[i])))
		_panel_host.add_child(b)
		_wire_press_scale(b)
		_fn_buttons.append(b)
		if keys[i] == "skills": _add_skill_badge(b)
	_event_button = Button.new()
	_event_button.name = "FnButton_event"
	_event_button.text = "活动"
	_event_button.focus_mode = Control.FOCUS_NONE
	_event_button.add_theme_font_size_override("font_size", MuTheme.FS_BODY)
	_event_button.pressed.connect(open_events)
	_panel_host.add_child(_event_button)
	_wire_press_scale(_event_button)
	_daily_button = Button.new()
	_daily_button.name = "FnButton_daily"
	_daily_button.text = "日常"
	_daily_button.focus_mode = Control.FOCUS_NONE
	_daily_button.add_theme_font_size_override("font_size", MuTheme.FS_BODY)
	_daily_button.pressed.connect(open_daily)
	_panel_host.add_child(_daily_button)
	_wire_press_scale(_daily_button)
	_market_button = Button.new()
	_market_button.name = "FnButton_market"
	_market_button.text = "交易行"
	_market_button.focus_mode = Control.FOCUS_NONE
	_market_button.add_theme_font_size_override("font_size", MuTheme.FS_BODY)
	_market_button.pressed.connect(open_market)
	_panel_host.add_child(_market_button)
	_wire_press_scale(_market_button)
	_tower_button = Button.new()
	_tower_button.name = "FnButton_tower"
	_tower_button.text = "万魔塔"
	_tower_button.focus_mode = Control.FOCUS_NONE
	_tower_button.add_theme_font_size_override("font_size", MuTheme.FS_BODY)
	_tower_button.pressed.connect(open_tower)
	_panel_host.add_child(_tower_button)
	_wire_press_scale(_tower_button)
	_journey_button = Button.new()
	_journey_button.name = "JourneyEntry"
	_journey_button.text = "新手引导"
	_journey_button.pressed.connect(open_journey)
	_panel_host.add_child(_journey_button)
	PanelSkin.chip(_journey_button, true)
	_refresh_journey()
	_seven_button = Button.new()
	_seven_button.name = "FnButton_sevenday"
	_seven_button.text = "七日目标"
	_seven_button.focus_mode = Control.FOCUS_NONE
	_seven_button.pressed.connect(open_sevenday)
	_panel_host.add_child(_seven_button)
	_wire_press_scale(_seven_button)
	_pass_button = Button.new()
	_pass_button.name = "FnButton_pass"
	_pass_button.text = "通行证"
	_pass_button.focus_mode = Control.FOCUS_NONE
	_pass_button.pressed.connect(open_pass)
	_panel_host.add_child(_pass_button)
	_wire_press_scale(_pass_button)
	_achievement_button = Button.new()
	_achievement_button.name = "FnButton_achievement"
	_achievement_button.text = "成就"
	_achievement_button.focus_mode = Control.FOCUS_NONE
	_achievement_button.pressed.connect(open_achievements)
	_panel_host.add_child(_achievement_button)
	_wire_press_scale(_achievement_button)
	_friend_button = Button.new()
	_friend_button.name = "FnButton_friend"
	_friend_button.focus_mode = Control.FOCUS_NONE
	_friend_button.pressed.connect(open_friends)
	_panel_host.add_child(_friend_button)
	_wire_press_scale(_friend_button)
	_mentor_button = Button.new()
	_mentor_button.name = "FnButton_mentor"
	_mentor_button.text = "师徒"
	_mentor_button.focus_mode = Control.FOCUS_NONE
	_mentor_button.pressed.connect(open_mentor)
	_panel_host.add_child(_mentor_button)
	_wire_press_scale(_mentor_button)
	_arena_button = Button.new()
	_arena_button.name = "FnButton_arena"
	_arena_button.text = "竞技场"
	_arena_button.focus_mode = Control.FOCUS_NONE
	_arena_button.pressed.connect(open_arena)
	_panel_host.add_child(_arena_button)
	_wire_press_scale(_arena_button)
	_boss_button = Button.new()
	_boss_button.name = "FnButton_boss"
	_boss_button.text = "Boss"
	_boss_button.focus_mode = Control.FOCUS_NONE
	_boss_button.add_theme_font_size_override("font_size", MuTheme.FS_BODY)
	_boss_button.pressed.connect(open_bosses)
	_panel_host.add_child(_boss_button)
	_wire_press_scale(_boss_button)
	_settings_button = Button.new()
	_settings_button.name = "FnButton_settings"
	_settings_button.text = "设置"
	_settings_button.focus_mode = Control.FOCUS_NONE
	_settings_button.add_theme_font_size_override("font_size", MuTheme.FS_BODY)
	_settings_button.pressed.connect(open_settings)
	_panel_host.add_child(_settings_button)
	_wire_press_scale(_settings_button)
	_logout_button = Button.new()
	_logout_button.name = "LogoutButton"
	_logout_button.text = "返回登录" if GameApp.offline else "切换角色"
	_logout_button.focus_mode = Control.FOCUS_NONE
	_logout_button.add_theme_font_size_override("font_size", MuTheme.FS_BODY)
	_logout_button.pressed.connect(_on_logout_pressed)
	_panel_host.add_child(_logout_button)
	_wire_press_scale(_logout_button)

	# --- 右上：单一菜单钮（替代原来叠放的三个功能按钮） ---
	_menu_button = Button.new()
	_menu_button.name = "MenuButton"
	_menu_button.text = "菜单"
	_menu_button.focus_mode = Control.FOCUS_NONE
	_apply_menu_chrome_style(_menu_button)
	_menu_button.z_index = 12
	_menu_button.pressed.connect(open_menu)
	add_child(_menu_button)
	_wire_press_scale(_menu_button)
	_add_skill_badge(_menu_button, true)
	_menu_button.add_child(_friend_badge)
	_friend_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_friend_badge.position = Vector2(30, -5)
	_friend_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_friend_badge.custom_minimum_size = Vector2(19, 19)
	_friend_badge.add_theme_font_size_override("font_size", 13)
	var badge_box := StyleBoxFlat.new()
	badge_box.bg_color = Color("b43225")
	badge_box.set_corner_radius_all(10)
	_friend_badge.add_theme_stylebox_override("normal", badge_box)
	GameApp.friends_changed.connect(_friend_alert)
	_friend_alert(GameApp.friend_state)
	_mount_button = Button.new()
	_mount_button.name = "MountButton"
	_mount_button.text = "坐骑"
	_mount_button.z_index = 12
	_mount_button.focus_mode = Control.FOCUS_NONE
	_apply_menu_chrome_style(_mount_button)
	_mount_button.pressed.connect(open_mount)
	add_child(_mount_button)
	_wire_press_scale(_mount_button)
	_sprite_button = Button.new()
	_sprite_button.name = "SpriteButton"
	_sprite_button.text = "精灵"
	_sprite_button.z_index = 12
	_sprite_button.focus_mode = Control.FOCUS_NONE
	_apply_menu_chrome_style(_sprite_button)
	_sprite_button.pressed.connect(open_sprite)
	add_child(_sprite_button)
	_wire_press_scale(_sprite_button)
	for key in [_quick_pet,_quick_ride,_pet_heal,_pet_loot,_sprint,_jump]:
		key.focus_mode = Control.FOCUS_NONE
		key.z_index = 12
		_apply_menu_chrome_style(key)
		add_child(key)
		_wire_press_scale(key)
	_pet_heal.add_theme_font_size_override("font_size", 12)
	_pet_heal.add_theme_color_override("font_disabled_color", Color("ffcf90"))
	_pet_heal.pressed.connect(_pet_command.bind(true))
	_pet_loot.pressed.connect(_pet_command.bind(false))
	_quick_pet.pressed.connect(_swap_pet)
	_quick_ride.pressed.connect(_toggle_ride)
	_sprint.tooltip_text = "坐骑体力 · 消耗40，移速+25%持续3秒，休息每秒恢复10"
	_sprint.pressed.connect(func(): GameApp.mount_action("sprint"))
	_jump.text = "跳跃"
	_jump.tooltip_text = "消耗20体力，跨越相邻的独立矮石"
	_jump.pressed.connect(func(): GameApp.mount_action("jump"))
	GameApp.sprites_changed.connect(_refresh_companion_keys)
	GameApp.mounts_changed.connect(_refresh_companion_keys)
	_refresh_companion_keys()
	_auto_battle_button = Button.new()
	_auto_battle_button.name = "AutoBattleButton"
	_auto_battle_button.custom_minimum_size = Vector2(98, 44)
	_auto_battle_button.text = "挂机 OFF"
	_auto_battle_button.z_index = 12
	_auto_battle_button.pressed.connect(func() -> void:
		var world := get_tree().get_first_node_in_group("movement_authority")
		if world:
			world._adventure.set_enabled(not world._adventure.enabled)
			_sync_auto_battle_label(world)
	)
	if not GameApp.auto_params_changed.is_connected(_on_auto_params_changed):
		GameApp.auto_params_changed.connect(_on_auto_params_changed)
	if not GameApp.skill_pad_layout_changed.is_connected(_on_skill_pad_layout_changed):
		GameApp.skill_pad_layout_changed.connect(_on_skill_pad_layout_changed)
	add_child(_auto_battle_button)
	_wire_press_scale(_auto_battle_button)

	_camera_height_button = Button.new()
	_camera_height_button.name = "CameraHeightButton"
	_camera_height_button.focus_mode = Control.FOCUS_NONE
	_camera_height_button.tooltip_text = "镜头高度：近 → 中 → 远"
	_apply_menu_chrome_style(_camera_height_button)
	_camera_height_button.z_index = 12
	var world := get_parent().get_parent()
	_height_camera = world.get_node_or_null("CameraRig") as CameraFollow if world != null else null
	_camera_height_button.disabled = _height_camera == null
	_top_bar.ensure_pk_controls()
	_camera_height_button.pressed.connect(func() -> void:
		if is_instance_valid(_height_camera):
			_height_camera.cycle_height_preset())
	add_child(_camera_height_button)
	_wire_press_scale(_camera_height_button)
	if _height_camera:
		_height_camera.height_preset_changed.connect(_update_camera_height_label)
		_update_camera_height_label(_height_camera.height_preset_index)
	else:
		_camera_height_button.text = "中"

	# --- 右上：PING 标签（地图名横幅下方、圆形小地图左侧） ---
	_ping_label = _make_diagnostic_label("PingLabel")
	set_ping_ms(-1)
	_fps_label = _make_diagnostic_label("FPSLabel")
	_refresh_fps()

	# --- 面板右上角真实 ✕ 圆钮（金边暗底，最小 44×44） ---
	_close_button = Button.new()
	_close_button.name = "PanelCloseButton"
	_close_button.text = "✕"
	_close_button.focus_mode = Control.FOCUS_NONE
	_close_button.visible = false
	_close_button.add_theme_font_size_override("font_size", MuTheme.FS_H2)
	_apply_close_button_style(_close_button)
	_close_button.z_index = 20
	_close_button.pressed.connect(func() -> void:
		if not dismiss_front():
			close_panel())
	_panel_host.add_child(_close_button)
	_wire_press_scale(_close_button)

	# --- 底部中央快捷栏：角色 / 背包 / 任务 / 技能 / 系统（参考 MU 手游底栏） ---
	var qb_norm := StyleBoxFlat.new()
	qb_norm.bg_color = MuTheme.PANEL_BG
	qb_norm.border_color = MuTheme.GOLD_DIM
	qb_norm.set_border_width_all(2)
	qb_norm.set_corner_radius_all(22)
	var qb_hov := qb_norm.duplicate()
	qb_hov.bg_color = MuTheme.PANEL_TOP
	qb_hov.border_color = MuTheme.GOLD_HI
	var qb_defs := [
		["角色", "equip"],
		["背包", "bag"],
		["任务", "quest"],
		["技能", "skills"],
		["系统", "menu"],
	]
	for entry in qb_defs:
		var qb := Button.new()
		qb.name = "QuickBtn_" + str(entry[1])
		qb.text = str(entry[0])
		qb.focus_mode = Control.FOCUS_NONE
		qb.custom_minimum_size = Vector2(44, 44)
		qb.z_index = 12
		qb.add_theme_font_size_override("font_size", MuTheme.FS_TINY)
		qb.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
		qb.add_theme_color_override("font_hover_color", MuTheme.GOLD_HI)
		qb.add_theme_constant_override("outline_size", 2)
		qb.add_theme_color_override("font_outline_color", MuTheme.FONT_OUTLINE)
		qb.add_theme_stylebox_override("normal", qb_norm)
		qb.add_theme_stylebox_override("hover", qb_hov)
		qb.add_theme_stylebox_override("pressed", qb_hov)
		qb.add_theme_stylebox_override("focus", qb_norm)
		var action_key := str(entry[1])
		qb.pressed.connect(func() -> void:
			match action_key:
				"equip": open_equip()
				"bag": open_bag()
				"quest": _open_quest_panel(0)
				"skills": open_skills()
				"menu": open_menu()
		)
		add_child(qb)
		_wire_press_scale(qb)
		_quick_bar_buttons.append(qb)
		if action_key == "skills": _add_skill_badge(qb)

	# --- 模态面板左侧外挂竖向页签（角色 / 背包 / 技能，对齐参考图） ---
	for tab_def in [["角\n色", "equip"], ["背\n包", "bag"], ["技\n能", "skills"]]:
		var tb := Button.new()
		tb.name = "SideTab_" + str(tab_def[1])
		tb.text = str(tab_def[0])
		tb.focus_mode = Control.FOCUS_NONE
		tb.custom_minimum_size = Vector2(40, 62)
		tb.add_theme_font_size_override("font_size", MuTheme.FS_TINY)
		tb.visible = false
		var target_tab := str(tab_def[1])
		tb.pressed.connect(func() -> void:
			match target_tab:
				"equip":
					if _panel != "equip":
						open_equip()
				"bag":
					if _panel != "bag":
						open_bag()
				"skills":
					open_skills()
		)
		_panel_host.add_child(tb)
		_wire_press_scale(tb)
		_side_tabs.append(tb)

	_refresh_panels()

## Keep VirtualStick behind this HUD so ChatBox / buttons beat the stick zone.
## Tip is MOUSE_FILTER_IGNORE and does not steal hits.
func _ensure_lowest_z() -> void:
	var parent := get_parent()
	if parent == null or not (parent is Node):
		return
	var stick := parent.get_node_or_null("VirtualStick")
	if stick != null and stick != self:
		parent.move_child(stick, 0)
		var idx := 1 if parent.get_child_count() > 1 else 0
		if get_index() != idx:
			parent.move_child(self, idx)
		return
	if get_index() != 0:
		parent.move_child(self, 0)

func _apply_close_button_style(b: Button) -> void:
	MuTheme.apply_close_button(b)

func _apply_menu_chrome_style(b: Button) -> void:
	_top_bar._apply_menu_chrome_style(b)

func _apply_menu_row_style(b: Button, destructive: bool = false) -> void:
	if b in _fn_buttons or b == _event_button or b == _daily_button or b == _boss_button or b == _market_button or b == _pass_button or b == _seven_button or b == _achievement_button or b == _friend_button or b == _mentor_button or b == _arena_button or b == _tower_button or b == _settings_button or b == _logout_button:
		PanelSkin.chip(b, false, destructive)
		return
	var kind := "destructive" if destructive else "secondary"
	b.add_theme_stylebox_override("normal", MuTheme.button_box(kind))
	b.add_theme_stylebox_override("focus", MuTheme.button_box(kind))
	b.add_theme_stylebox_override("hover", MuTheme.button_box("hover"))
	b.add_theme_stylebox_override("pressed", MuTheme.button_box("pressed"))
	b.add_theme_color_override("font_color", MuTheme.TEXT_GOLD if destructive else MuTheme.TEXT_MAIN)
	b.add_theme_color_override("font_hover_color", MuTheme.GOLD_HI)
	b.add_theme_color_override("font_pressed_color", MuTheme.TEXT_MAIN)

func _hide_scene_back_button() -> void:
	var parent := get_parent()
	if parent == null:
		return
	var back := parent.get_node_or_null("BackBtn")
	if back is Button:
		_scene_back_btn = back
		_scene_back_btn.visible = false

func _on_logout_pressed() -> void:
	if is_instance_valid(_scene_back_btn):
		_scene_back_btn.pressed.emit()
		return
	GameApp.characters("leave")

# Tap outside the panel rect closes any open panel; taps inside must not.
# X6: taps on the map disc convert to tiles and start auto_adventure navigation.
func _on_npc_panel_input(event: InputEvent) -> void:
	if _panel == "":
		return
	var tapped := false
	var pos := Vector2.ZERO
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		tapped = true
		pos = event.position
	elif event is InputEventScreenTouch and event.pressed:
		tapped = true
		pos = event.position
	if not tapped:
		return
	var rect := _panel_rect(_vp())
	if not rect.has_point(pos):
		if dismiss_front():
			return
		close_panel()
		return
	if _panel == "map":
		_try_map_panel_click(pos)

func _try_map_panel_click(pos: Vector2) -> bool:
	var panel_rect := _panel_rect(_vp())
	var map_rect: Rect2 = panel_rect.grow(-6.0)
	var tile: Vector2i = _top_bar.minimap_pos_to_tile(map_rect, pos)
	if tile.x < 0:
		var rows: Array = _top_bar.compute_map_atlas_layout(panel_rect).get("rows", [])
		for hit in rows:
			var r: Rect2 = hit.get("rect", Rect2())
			if r.has_point(pos):
				tile = hit.get("tile", Vector2i(-1, -1))
				break
	if tile.x < 0:
		return false
	var world: Node = _map_world()
	if world == null or world.get("_adventure") == null:
		return false
	var started := bool(world._adventure.navigate_to_tile(tile))
	if started and _panel_layer:
		_panel_layer.queue_redraw()
	return started

func _map_world() -> Node:
	var node: Node = get_parent()
	while node != null:
		if node.get("_adventure") != null and node.has_method("is_blocked"):
			return node
		node = node.get_parent()
	return null

## Test/helper: pixel on the open map panel for a tile (viewport space).
func map_panel_pos_for_tile(tile: Vector2i) -> Vector2:
	var map_rect: Rect2 = _panel_rect(_vp()).grow(-6.0)
	return _top_bar.tile_to_minimap_pos(map_rect, tile)

## 透明 Control：只吃鼠标事件，不参与绘制。
func _make_shield(shield_name: String) -> Control:
	var c := Control.new()
	c.name = shield_name
	c.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(c)
	return c

## phase2 的底栏/小地图屏蔽层后入队，会盖住技能盘；抬高命中层避免突进/普攻静默吞点击。
func _raise_skill_pad_hits() -> void:
	for b in _skill_buttons:
		if b != null and is_instance_valid(b):
			b.move_to_front()
	if _attack_button:
		_attack_button.move_to_front()
	if _dash_button:
		_dash_button.move_to_front()
	if _target_switch_button:
		_target_switch_button.move_to_front()
	if _portrait_button:
		_portrait_button.move_to_front()
	for qb in _quick_bar_buttons:
		if qb != null and is_instance_valid(qb) and qb.visible:
			qb.move_to_front()

func _on_dash_button_pressed() -> void:
	var ctrl := _player_controller()
	if ctrl == null:
		_show_dash_tip("角色控制器未就绪")
		return
	ctrl.trigger_mu_skill(5)

func _show_dash_tip(msg: String) -> void:
	var world := _map_world()
	if world != null and world.has_method("show_tip"):
		world.show_tip(msg)
		return
	GameApp.toast.emit(msg)

## 按视口尺寸摆放按钮与屏蔽层（_draw 用的也是同一组常量）。
func _update_camera_height_label(index: int) -> void:
	_top_bar._update_camera_height_label(index)

func _layout_touch_ui() -> void:
	var vp := _vp()
	_last_vp = vp
	var safe := _safe_rect()
	_combo.fit(safe)
	_place_online_toast(safe)
	if _offline_entry:
		_offline_entry.position = Vector2(safe.get_center().x - 51, safe.position.y + 68)
	# On short-width screens keep the row below the centered target frame.
	var row_y := safe.position.y + (68.0 if safe.size.x < 1220.0 else TOP_RIGHT_RESERVED)
	var fn_x := safe.end.x - MINIMAP_SIZE - MINIMAP_MARGIN - FN_BTN_W - 8.0
	var ping_y := row_y + MENU_BTN_SIZE
	if _ping_label:
		_ping_label.position = Vector2(fn_x, ping_y)
		_ping_label.size = Vector2(FN_BTN_W, PING_H)
	if _fps_label:
		_fps_label.position = Vector2(fn_x - 76.0, ping_y)
		_fps_label.size = Vector2(70.0, PING_H)
	if _menu_button:
		_menu_button.size = Vector2(MENU_BTN_SIZE, MENU_BTN_SIZE)
		_menu_button.position = Vector2(fn_x + FN_BTN_W - MENU_BTN_SIZE, row_y)
		_mount_button.size = _menu_button.size
		_mount_button.position = _menu_button.position + Vector2(0, 66)
		_sprite_button.size = _menu_button.size
		_sprite_button.position = _mount_button.position - Vector2(MENU_BTN_SIZE + 4, 0)
		_quick_pet.size = _menu_button.size
		_quick_ride.size = _menu_button.size
		_quick_pet.position = _sprite_button.position - Vector2(MENU_BTN_SIZE + 4, 0)
		# Fit the entire row clear of short-screen chat, emotes and quest card.
		if safe.size.y < 520 and _quick_pet.position.x < safe.position.x + 692:
			_quick_pet.position = safe.position + Vector2(342, 180)
		_quick_ride.position = _quick_pet.position - Vector2(MENU_BTN_SIZE + 4, 0)
		_pet_loot.size = _menu_button.size
		_pet_heal.size = _menu_button.size
		_pet_loot.position = _quick_ride.position - Vector2(MENU_BTN_SIZE + 4, 0)
		_pet_heal.position = _pet_loot.position - Vector2(MENU_BTN_SIZE + 4, 0)
		_sprint.size = Vector2(104, MENU_BTN_SIZE)
		_sprint.position = _pet_heal.position - Vector2(108, 0)
		_jump.size = _menu_button.size
		_jump.position = _sprint.position - Vector2(MENU_BTN_SIZE + 4, 0)
		_sync_auto_battle_label()
		_auto_battle_button.size = _auto_battle_button.custom_minimum_size
		_auto_battle_button.position = _menu_button.position - Vector2(_auto_battle_button.size.x + 4, 0)
		_camera_height_button.size = _menu_button.size
		_camera_height_button.position = _auto_battle_button.position - Vector2(_camera_height_button.size.x + 4, 0)
		var pk_size: Vector2 = _top_bar.pk_button.custom_minimum_size
		_top_bar.layout_pk_controls(_camera_height_button.position - Vector2(pk_size.x + 4, 0), pk_size)
	_layout_menu_items()
	# 右下角技能盘（与 _draw 的圆钮坐标一致）：攻击大圆 + 技能扇形 + 药水小圆
	var atk_c := _attack_center()
	var pad_s := GameApp.skill_pad_scale
	var hit_s := GameApp.touch_button_scale
	var atk_r := ATK_R * pad_s
	var skill_r := SKILL_R * pad_s
	var pot_r := POT_R * pad_s
	if _dash_button:
		_dash_button.position = atk_c + Vector2(-96, 6) * pad_s
		_dash_button.size = Vector2(52, 46) * hit_s
	if _target_switch_button:
		# Above the attack rect (top y -42), right of skill 4 (8,-112 r27): touches neither
		# the attack button rect nor skill 4's drawn circle; stays inside the safe area (+62).
		_target_switch_button.position = atk_c + Vector2(14, -88) * pad_s
		_target_switch_button.size = Vector2(46, 44) * hit_s
	if _attack_button:
		_attack_button.position = atk_c - Vector2(atk_r, atk_r)
		_attack_button.size = Vector2(atk_r * 2.0, atk_r * 2.0)
	for i in range(4):
		var b: Button = _skill_buttons[i]
		var filled := _skill_slot_filled(i)
		b.visible = filled
		b.disabled = not filled
		if not filled:
			continue
		var c := atk_c + _skill_slot_offset(i)
		var hit_size := Vector2(skill_r * 2.0, skill_r * 2.0) * hit_s
		b.position = c - hit_size * 0.5
		b.size = hit_size
	for j in range(2):
		var pb: Button = _skill_buttons[4 + j]
		var pc := atk_c + POT_OFFSETS[j] * pad_s
		pb.position = pc - Vector2(pot_r, pot_r)
		pb.size = Vector2(pot_r * 2.0, pot_r * 2.0)
	# 屏蔽层
	if _shield_minimap:
		_shield_minimap.position = Vector2(safe.end.x - MINIMAP_SIZE - MINIMAP_MARGIN, safe.position.y + TOP_RIGHT_RESERVED)
		_shield_minimap.size = Vector2(MINIMAP_SIZE, MINIMAP_SIZE)
	if _shield_bottom:
		_shield_bottom.position = Vector2(safe.position.x, safe.end.y - BOTTOM_BLOCK_H)
		_shield_bottom.size = Vector2(safe.size.x, BOTTOM_BLOCK_H)
	if _shield_panel:
		_shield_panel.position = Vector2.ZERO
		_shield_panel.size = vp
	if _panel_host:
		_panel_host.position = Vector2.ZERO
		_panel_host.size = vp
		if _panel != "":
			_sync_panel_host_pivot()
	if _panel_layer:
		_panel_layer.position = Vector2.ZERO
		_panel_layer.size = vp
	if _portrait_button:
		_portrait_button.position = _portrait_origin()
		_portrait_button.size = Vector2(PORTRAIT_D, PORTRAIT_D)
	if not _quick_bar_buttons.is_empty():
		var qb_w := 44.0
		var qb_gap := 8.0
		var total_qb := float(_quick_bar_buttons.size()) * qb_w + float(_quick_bar_buttons.size() - 1) * qb_gap
		var qb_x := safe.position.x + (safe.size.x - total_qb) * 0.5
		var qb_y := safe.end.y - 60.0
		var clear_chat := qb_x >= safe.position.x + 318.0
		var clear_skills := qb_x + total_qb <= _skill_cluster_rect(vp).position.x - 10.0
		var qb_fit := safe.size.x >= 760.0 and clear_chat and clear_skills
		for idx in range(_quick_bar_buttons.size()):
			var qb := _quick_bar_buttons[idx]
			qb.position = Vector2(qb_x + float(idx) * (qb_w + qb_gap), qb_y)
			qb.size = Vector2(qb_w, 44.0)
			qb.visible = qb_fit and (_panel == "") and not _has_blocking_overlay()
	_place_close_button()
	if _hud_phase2_done:
		_layout_quest_ui()
		_refresh_inventory()
		_sync_panel_chrome_visibility()
		if _panel == "":
			call_deferred("_raise_skill_pad_hits")
		if _equip_panel:
			_equip_panel.refresh()

## Overridable via _debug_build_override so tests can simulate release mode.
func _is_debug_build() -> bool:
	return _top_bar._is_debug_build()

func _debug_labels_visible() -> bool:
	return _top_bar._debug_labels_visible()

func safe_quick_bar_fits() -> bool:
	if _quick_bar_buttons.is_empty():
		return false
	var vp := _vp()
	var safe := _safe_rect()
	var total_qb := float(_quick_bar_buttons.size()) * 44.0 + float(_quick_bar_buttons.size() - 1) * 8.0
	var qb_x := safe.position.x + (safe.size.x - total_qb) * 0.5
	return safe.size.x >= 760.0 and qb_x >= safe.position.x + 318.0 and (qb_x + total_qb) <= _skill_cluster_rect(vp).position.x - 10.0

## Pause the ticker while another HUD prompt occupies its lane.
func announcement_lane_free(rect: Rect2) -> bool:
	for prompt in [_invasion, _contest, _kill_banner, _offline_entry, _level_banner, _online_toast, get_node_or_null("TargetFrame")]:
		if is_instance_valid(prompt) and prompt.visible and rect.intersects(prompt.get_global_rect()):
			return false
	return true

## 面板打开时：隐藏顶部按钮 / 调试文字 / 药水按钮，避免盖在面板上。
## 由 open_panel / close_panel / _layout_touch_ui 调用；_refresh_panels 末尾也会同步一次。
func _sync_contest_lane() -> void:
	var target := get_node_or_null("TargetFrame") as Control
	_contest.visible = _contest.chrome and not _contest.boss.is_empty() and GameApp.boss_contest.get("live", false) and not (target and target.visible)

	_sync_invasion_lane()

func _sync_invasion_lane() -> void:
	var target := get_node_or_null("TargetFrame") as Control
	_invasion.visible = _contest.chrome and (not GameApp.invasion.is_empty() or not GameApp.map_event.is_empty())
	if _invasion.visible:
		_invasion.fit(_safe_rect(), _contest.visible or (target != null and target.visible))

func _sync_panel_chrome_visibility() -> void:
	if not is_inside_tree() or is_queued_for_deletion():
		return
	var show_chrome := (_panel == "") and not _has_blocking_overlay()
	if show_chrome and not _login_skills_checked and GameApp.skills_synced:
		call_deferred("_refresh_skill_guide")
	if is_instance_valid(_online_toast): _online_toast.visible = show_chrome
	_combo.chrome = show_chrome
	_combo.visible = show_chrome and _combo.remaining > 0
	_contest.chrome = show_chrome
	_sync_contest_lane()
	_timed.visible = show_chrome and not GameApp.timed_rows.is_empty()
	var arena := get_node_or_null("ArenaBanner") as Control
	if arena:
		arena.visible = show_chrome and GameApp.arena_state.get("active", false)
	var secret := get_node_or_null("SecretBanner") as Control
	if secret:
		secret.visible = show_chrome and int(GameApp.secret_state.get("tier", 0)) > 0
	var trial := get_node_or_null("TrialBanner") as Control
	if trial:
		trial.visible = show_chrome and int(GameApp.trial_state.get("wave", 0)) > 0
	var banner := get_node_or_null("TowerBanner") as Control
	if banner:
		banner.visible = show_chrome and int(GameApp.tower_state.get("floor", 0)) > 0
	if _offline_entry:
		_offline_entry.visible = show_chrome and not GameApp.offline_rewards.is_empty()
	var show_debug := show_chrome and _debug_labels_visible()
	var roster := get_node_or_null("PartyRoster")
	if roster: roster.set_chrome_visible(show_chrome)
	var chat_box := get_node_or_null("ChatBox") as CanvasItem
	if chat_box != null:
		chat_box.visible = show_chrome
	if _fps_label:
		_fps_label.visible = show_debug
	if _ping_label:
		_ping_label.visible = show_debug
	if _auto_battle_button:
		_auto_battle_button.visible = show_chrome
	if _menu_button:
		_menu_button.visible = show_chrome
		_mount_button.visible = show_chrome
		_sprite_button.visible = show_chrome
		_quick_pet.visible = show_chrome
		_pet_heal.visible = show_chrome and int(GameApp.sprites.get("pets", {}).get("heal", 0)) > 0
		_pet_loot.visible = _pet_heal.visible
		_quick_ride.visible = show_chrome
		_show_ride_actions(show_chrome)
	if _camera_height_button:
		_camera_height_button.visible = show_chrome
	if quest_tracker:
		quest_tracker.visible = show_chrome and not _tracker_collapsed
	if quest_log_button:
		quest_log_button.visible = show_chrome
		_story_tab.visible = show_chrome and not GameApp.story.is_empty()
	if _tracker_party_btn:
		_tracker_party_btn.visible = show_chrome
	if _tracker_toggle_btn:
		_tracker_toggle_btn.visible = show_chrome
		_sync_guidance()
	if not _quick_bar_buttons.is_empty():
		var qb_fit := false
		if show_chrome and safe_quick_bar_fits():
			qb_fit = true
		for qb in _quick_bar_buttons:
			if qb:
				qb.visible = qb_fit
	_top_bar.set_pk_chrome_visible(show_chrome)
	var target_frame := get_node_or_null("TargetFrame")
	if target_frame != null and target_frame.has_method("set_chrome_visible"):
		target_frame.set_chrome_visible(show_chrome)
	var buff_bar := get_node_or_null("BuffBar")
	if buff_bar != null and buff_bar.has_method("set_chrome_visible"):
		buff_bar.set_chrome_visible(show_chrome)
	# Death overlay stays above chrome; keep it in front while a panel is open too.
	var death_ui := get_node_or_null("DeathReviveUI")
	if death_ui != null and death_ui.visible:
		death_ui.move_to_front()
	# 药水快捷槽在技能盘末尾两格（index 4/5）。
	if _skill_buttons.size() >= 6:
		_skill_buttons[4].visible = show_chrome
		_skill_buttons[5].visible = show_chrome
	# 面板外遮罩必须拦住点击并压暗背景：抬高到铬层之上；面板宿主（绘制+控件）在遮罩之上。
	var panel_open := not _panel.is_empty()
	if _shield_panel:
		_shield_panel.z_index = 15 if panel_open else 0
		if panel_open and not show_chrome:
			_shield_panel.move_to_front()
			if _panel_host:
				_panel_host.z_index = 16
				_panel_host.move_to_front()
			if _panel_layer:
				_panel_layer.queue_redraw()
			if _npc_text_scroll:
				_npc_text_scroll.visible = (_panel == "npc") and (_dialog_payload.get("teleports", []).is_empty() or _panel_rect(_vp()).size.y < 260.0)
				if _npc_text_scroll.visible:
					_npc_text_scroll.move_to_front()
			if dialog_scroll and dialog_scroll.visible:
				dialog_scroll.move_to_front()
			# 面板内可点控件必须压在遮罩之上（宿主内相对顺序）。
			for b in _item_buttons:
				if b and b.visible:
					b.move_to_front()
			for b in _fn_buttons:
				if b and b.visible:
					b.move_to_front()
			if _event_button and _event_button.visible:
				_event_button.move_to_front()
			if _daily_button and _daily_button.visible:
				_daily_button.move_to_front()
			if _market_button and _market_button.visible:
				_market_button.move_to_front()
			if _tower_button and _tower_button.visible:
				_tower_button.move_to_front()
			if _seven_button and _seven_button.visible:
				_seven_button.move_to_front()
			if _pass_button and _pass_button.visible:
				_pass_button.move_to_front()
			if _achievement_button and _achievement_button.visible:
				_achievement_button.move_to_front()
			if _mentor_button and _mentor_button.visible:
				_mentor_button.move_to_front()
				_friend_button.move_to_front()
			if _arena_button and _arena_button.visible:
				_arena_button.move_to_front()
			if _boss_button and _boss_button.visible:
				_boss_button.move_to_front()
			if _settings_button and _settings_button.visible:
				_settings_button.move_to_front()
			if _logout_button and _logout_button.visible:
				_logout_button.move_to_front()
			if _close_button and _close_button.visible:
				_close_button.move_to_front()
			for tb in _side_tabs:
				if tb and tb.visible:
					tb.move_to_front()
		else:
			if _npc_text_scroll:
				_npc_text_scroll.visible = false
			if _panel_host:
				_panel_host.z_index = 0
			if _panel_layer:
				_panel_layer.queue_redraw()
			call_deferred("_raise_skill_pad_hits")
	_layout_side_tabs()
	_sync_map_tip_visibility()

## Tip 在 map.tscn UI 下，由 map_world 管生命周期；面板开闭时同步显隐。
func _sync_map_tip_visibility() -> void:
	if not is_inside_tree():
		return
	var world = get_tree().get_first_node_in_group("movement_authority")
	if world != null and world.has_method("sync_tip_visibility"):
		world.sync_tip_visibility()
		return
	# Standalone HUD (unit tests): still hide a sibling Tip if present.
	var tip := get_parent().get_node_or_null("Tip") if get_parent() else null
	if tip is CanvasItem:
		(tip as CanvasItem).visible = (_panel == "")

## 面板打开时同步按钮外观 + 屏蔽层可见性。
func _refresh_panels() -> void:
	for b in _fn_buttons:
		_apply_menu_row_style(b, false)
	if _event_button:
		_apply_menu_row_style(_event_button, false)
	if _daily_button:
		_apply_menu_row_style(_daily_button, false)
	if _market_button:
		_apply_menu_row_style(_market_button, true)
	if _tower_button:
		_apply_menu_row_style(_tower_button, true)
	if _mentor_button:
		_apply_menu_row_style(_mentor_button, true)
		_apply_menu_row_style(_friend_button, true)
	if _arena_button:
		_apply_menu_row_style(_arena_button, true)
	if _achievement_button:
		_apply_menu_row_style(_achievement_button)
	if _seven_button:
		_apply_menu_row_style(_seven_button)
	if _pass_button:
		_apply_menu_row_style(_pass_button)
	if _boss_button:
		_apply_menu_row_style(_boss_button, false)
	if _settings_button:
		_apply_menu_row_style(_settings_button, false)
	if _logout_button:
		_apply_menu_row_style(_logout_button, true)
	if _menu_button:
		_apply_menu_chrome_style(_menu_button)
	_layout_menu_items()
	_layout_side_tabs()
	_place_close_button()
	_layout_quest_ui()
	if _shield_panel:
		_shield_panel.visible = (_panel != "")
	_sync_panel_close_button_visibility()
	_refresh_inventory()
	_sync_panel_chrome_visibility()
	if _equip_panel:
		_equip_panel.refresh()

func _layout_side_tabs() -> void:
	if _side_tabs.is_empty():
		return
	var show_tabs := (_panel == "bag" or _panel == "equip")
	var safe := _safe_rect()
	var rect := _panel_rect(_vp())
	var detail_open := _is_detail_open()
	var fits_left := show_tabs and not detail_open and rect.position.x - 42.0 >= safe.position.x + 2.0
	var keys: Array[String] = ["equip", "bag", "skills"]
	for i in range(_side_tabs.size()):
		var tb := _side_tabs[i]
		if tb == null:
			continue
		tb.visible = fits_left
		if not fits_left:
			continue
		var active: bool = (_panel == keys[i])
		tb.position = Vector2(rect.position.x - 38.0, rect.position.y + 52.0 + float(i) * 66.0)
		tb.size = Vector2(40.0, 62.0)
		var st := MuTheme.tab_style(active)
		tb.add_theme_stylebox_override("normal", st)
		tb.add_theme_stylebox_override("hover", st)
		tb.add_theme_stylebox_override("pressed", st)
		tb.add_theme_stylebox_override("focus", st)
		tb.add_theme_color_override("font_color", MuTheme.GOLD_HI if active else MuTheme.TEXT_MUTED)
		tb.move_to_front()

func _layout_menu_items() -> void:
	var rect := _panel_rect(_vp())
	var items: Array[Button] = []
	items.append_array(_fn_buttons)
	if _event_button:
		items.append(_event_button)
	if _daily_button:
		items.append(_daily_button)
	if _seven_button:
		items.append(_seven_button)
	if _pass_button:
		items.append(_pass_button)
	if _boss_button:
		items.append(_boss_button)
	if _market_button:
		items.append(_market_button)
	if _tower_button:
		items.append(_tower_button)
	if _mentor_button:
		items.append(_mentor_button)
		items.append(_friend_button)
	if _arena_button:
		items.append(_arena_button)
	if _achievement_button:
		items.append(_achievement_button)
	if _settings_button:
		items.append(_settings_button)
	if _logout_button:
		items.append(_logout_button)
	var open := (_panel == "menu")
	if _journey_button:
		_journey_button.visible = open
		_journey_button.position = rect.position + Vector2(104, 9)
		_journey_button.size = Vector2(148, 44)
	for i in range(items.size()):
		var b: Button = items[i]
		var cell := _menu_item_rect(rect, i)
		if i == items.size() - 1:
			cell.size.x = rect.end.x - 20.0 - cell.position.x
		b.position = cell.position
		b.size = cell.size
		b.visible = open
		if open:
			b.move_to_front()
	if _red_dots:
		_red_dots.refresh()

## 详情弹层打开时隐藏面板 ✕，避免压住详情框右上角宝石；弹层关闭后恢复。
func _sync_panel_close_button_visibility() -> void:
	if _close_button == null:
		return
	var detail_open := item_detail != null and int(item_detail.selected) >= 0
	_close_button.visible = (_panel != "") and not detail_open
	if _close_button.visible:
		_close_button.move_to_front()
	_layout_side_tabs()

func _place_close_button() -> void:
	if _close_button == null:
		return
	var vp := _vp()
	var safe := _safe_rect()
	var prect := _panel_rect(vp)
	_travel.fit(prect, _panel == "map")
	_close_button.size = Vector2(CLOSE_BTN_SIZE, CLOSE_BTN_SIZE)
	# Inset from the panel corner so the frame scrollwork / corner gem stay visible.
	# Previous (+8, -10) sat on the corner and covered the red/green gems.
	var inset := 8.0 if _panel == "menu" else 16.0
	var cpos := Vector2(
		prect.position.x + prect.size.x - CLOSE_BTN_SIZE - inset,
		prect.position.y + inset
	)
	cpos.x = clampf(cpos.x, safe.position.x, maxf(safe.position.x, safe.end.x - CLOSE_BTN_SIZE))
	cpos.y = clampf(cpos.y, safe.position.y, maxf(safe.position.y, safe.end.y - CLOSE_BTN_SIZE))
	_close_button.position = cpos
	if _close_button.visible:
		_close_button.move_to_front()
	_layout_side_tabs()

func _menu_item_rect(rect: Rect2, index: int) -> Rect2:
	var top := 64.0
	var n := float(MENU_ROWS)
	var avail := maxf(44.0, rect.size.y - top - 16.0)
	var h := minf(MENU_ROW_H, (avail - (n - 1.0) * MENU_ROW_GAP) / n)
	h = maxf(44.0, h)
	var col_w := (rect.size.x - 40.0 - MENU_ROW_GAP * (MENU_COLS - 1)) / MENU_COLS
	var row := index / MENU_COLS
	var col := index % MENU_COLS
	return Rect2(rect.position + Vector2(20.0 + float(col) * (col_w + MENU_ROW_GAP), top + float(row) * (h + MENU_ROW_GAP)), Vector2(col_w, h))

func _menu_button_rect() -> Rect2:
	if _menu_button == null:
		return Rect2()
	return Rect2(_menu_button.position, _menu_button.size)

func _track_new_quest(id: int) -> void:
	if GameApp.quest_state.definition(id).get("autoComplete", false): return
	_tracker_tab = "quest"
	_tracker_collapsed = false

func _quest_changed() -> void:
	_npc_dialog._quest_changed()
	_position_tracker()

func _open_quest_panel(id: int) -> void:
	_npc_dialog._open_quest_panel(id)

func _rebuild_dialog_actions() -> void:
	_npc_dialog._rebuild_dialog_actions()

func _layout_quest_ui() -> void:
	_npc_dialog._layout_quest_ui()
	_position_tracker()

func chat_expanded() -> bool:
	var chat := get_node_or_null("ChatBox")
	return chat != null and chat.is_expanded()

func _sync_guidance() -> void:
	if not onboarding.is_inside_tree(): return
	onboarding.sync()
	if errands.is_inside_tree(): errands.sync()
	if _safe_rect().size.y < 520:
		# Leave the stick to the left and chat/emotes to the right.
		var y := quest_tracker.get_rect().end.y + 5
		if onboarding.visible: y = onboarding.get_rect().end.y + 4
		if errands.visible: y = errands.get_rect().end.y + 4
		_timed.position = Vector2(quest_tracker.position.x, y)
	else:
		_timed.position = _tracker_toggle_btn.position + Vector2(52, 0)

func _position_tracker() -> void:
	# The short landscape stick occupies x=24..180, y=70..226.
	var safe := _safe_rect()
	if quest_tracker and safe.size.y < 520:
		var left := safe.position.x + 188.0
		quest_log_button.position.x = left
		_story_tab.position.x = left + 48
		_tracker_party_btn.position.x = left + (72 if GameApp.story.is_empty() else 96)
		_tracker_toggle_btn.position.x = left + 144
		quest_tracker.position.x = left
	if quest_tracker:
		_sync_guidance()

func _vitals_block_rect(vp: Vector2) -> Rect2:
	return _vitals._vitals_block_rect(vp)

func _minimap_rect(_vp_size: Vector2) -> Rect2:
	return _top_bar._minimap_rect(_vp_size)

func _skill_cluster_rect(_vp_size: Vector2) -> Rect2:
	return _skill_pad._skill_cluster_rect(_vp_size)

func _panel_rect(_vp_size: Vector2) -> Rect2:
	var safe := _safe_rect()
	var panel_size := Vector2(minf(460.0, safe.size.x - 24.0), minf(390.0, safe.size.y - 24.0))
	if _panel == "bag":
		panel_size = Vector2(minf(460.0, safe.size.x - 24.0), minf(390.0, safe.size.y - 8.0))
	if _panel == "map":
		panel_size = Vector2(minf(680.0, safe.size.x - 24.0), minf(440.0, safe.size.y - 20.0))
	if _panel == "equip":
		# G3 block ends ~y376; live-attrs footer from y384 needs ~4×FS_SMALL rows.
		panel_size = Vector2(minf(460.0, safe.size.x - 24.0), minf(480.0, safe.size.y - 24.0))
	if _panel == "menu":
		var menu_h := 64.0 + float(MENU_ROWS) * MENU_ROW_H + float(MENU_ROWS - 1) * MENU_ROW_GAP + 20.0
		panel_size = Vector2(minf(590.0, safe.size.x - 24.0), minf(menu_h, safe.size.y - 24.0))
	var pos := safe.position + (safe.size - panel_size) * 0.5
	pos.x = clampf(pos.x, safe.position.x + 8.0, maxf(safe.position.x + 8.0, safe.end.x - panel_size.x - 8.0))
	pos.y = clampf(pos.y - 20.0, safe.position.y + 8.0, maxf(safe.position.y + 8.0, safe.end.y - panel_size.y - 8.0))
	# NIGHT_QUEUE #90: at short viewports (844x390) the centered dialog covers the HP bar.
	# Keep NPC dialog below the vitals block with a small margin; shrink height to stay on-screen.
	if _panel == "npc":
		var vitals: Rect2 = _vitals_block_rect(_vp_size)
		var clear_top: float = vitals.end.y + 4.0
		if pos.y < clear_top:
			pos.y = clear_top
			var max_h: float = maxf(120.0, safe.end.y - 8.0 - pos.y)
			panel_size.y = minf(panel_size.y, max_h)
	var rect := Rect2(pos, panel_size)
	if item_detail != null:
		var dock: Dictionary = item_detail.bag_detail_dock(rect)
		if not dock.is_empty():
			return dock.bag
	return rect

func _bag_cell(rect: Rect2) -> float:
	return _bag_panel._bag_cell(rect)

func _bag_rect(rect: Rect2, index: int) -> Rect2:
	return _bag_panel._bag_rect(rect, index)

func _equip_rect(rect: Rect2, index: int) -> Rect2:
	return _equip_panel._equip_rect(rect, index)

func _item_text(item: Dictionary) -> String:
	return _bag_panel._item_text(item)

func _refresh_inventory() -> void:
	_bag_panel._refresh_inventory()

func _on_item_pressed(index: int) -> void:
	_bag_panel._on_item_pressed(index)

func _on_item_button_gui_input(event: InputEvent, index: int) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.double_click and mb.button_index == MOUSE_BUTTON_LEFT:
			_bag_panel._on_item_double_clicked(index)
			accept_event()

func _on_fn_button_pressed(key: String) -> void:
	match key:
		"bag": open_bag()
		"equip": open_equip()
		"skills": open_skills()
		"map": open_map()
		"rank": open_rank()
		"mail": open_mail()
		"guild": open_guild()

func _on_skill_button_pressed(index: int) -> void:
	_skill_pad._on_skill_button_pressed(index)

## 普攻与挂机共用地图的目标优先级和出手门控，不绕过冷却或攻击前摇。
func _on_attack_button_pressed() -> void:
	_skill_pad._on_attack_button_pressed()

## 触控施法入口：与键盘 1~4 / Space 走完全相同的 PlayerController.trigger_mu_skill()。
## 药水槽则调用与键盘 Q（红药）及 E（蓝药）相同入口。
func cast_skill(index: int) -> void:
	_skill_pad.cast_skill(index)

## 找到场景里的 PlayerController（键盘技能与触控技能共用同一个实例）。
func _player_controller() -> Node:
	if is_instance_valid(_controller):
		return _controller
	var tree := get_tree()
	if tree == null or tree.root == null:
		return null
	var stack: Array[Node] = [tree.root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is PlayerController:
			_controller = n
			return _controller
		for child in n.get_children():
			stack.push_back(child)
	return null

func _make_diagnostic_label(label_name: String) -> Label:
	return _top_bar._make_diagnostic_label(label_name)

func fps_color(fps: int) -> Color:
	return _top_bar.fps_color(fps)

func _refresh_fps() -> void:
	_top_bar._refresh_fps()

func ping_color(rtt_ms: int) -> Color:
	return _top_bar.ping_color(rtt_ms)

func set_ping_ms(rtt_ms: int) -> void:
	_top_bar.set_ping_ms(rtt_ms)

## Injected pong: payload is the client's send timestamp (Time.get_ticks_msec()).
func apply_pong(sent_ms: int) -> void:
	_top_bar.apply_pong(sent_ms)

func set_vitals(hp: float, max_hp: float, mp: float, max_mp: float, experience_ratio: float = 0.0) -> void:
	_vitals.set_vitals(hp, max_hp, mp, max_mp, experience_ratio)

## 技能槽显示名：技能槽映射到服务端真实技能（server/configs/skills.yaml），
## 药水槽保持本地名字。
func _skill_display_name(index: int) -> String:
	return _skill_pad._skill_display_name(index)

# Resolve artwork from the very same live slot mapping used by request_skill.
func _skill_icon_path(index: int) -> String:
	return _skill_pad._skill_icon_path(index)

# Circular UV-mapped polygon clips square artwork without changing touch targets.
func _draw_round_icon(path: String, center: Vector2, radius: float) -> void:
	_skill_pad._draw_round_icon(path, center, radius)

func _draw_round_icon_on(canvas: Control, path: String, center: Vector2, radius: float) -> void:
	_skill_pad._draw_round_icon_on(canvas, path, center, radius)

func notify_skill(skill_id: int) -> void:
	_skill_pad.notify_skill(skill_id)

## U12: remaining cooldown seconds for a 0-based skill slot (test inject or map_world).
func _skill_cd_remaining(index: int) -> float:
	return _skill_pad._skill_cd_remaining(index)

func _skill_cd_total(index: int) -> float:
	return _skill_pad._skill_cd_total(index)

## U12: >1s → integer (ceil); <1s → one decimal. Exactly 1.0 shows "1".
func format_skill_cd_text(remaining: float) -> String:
	return _skill_pad.format_skill_cd_text(remaining)

func skill_cd_text(index: int) -> String:
	return _skill_pad.skill_cd_text(index)

func _skill_mana_insufficient(index: int) -> bool:
	return _skill_pad._skill_mana_insufficient(index)

func skill_shows_low_mana(index: int) -> bool:
	return _skill_pad.skill_shows_low_mana(index)

func skill_low_mana_text(index: int) -> String:
	return _skill_pad.skill_low_mana_text(index)

func skill_out_of_range(index: int) -> bool:
	return _skill_pad.skill_out_of_range(index)

## Clockwise remaining-CD pie (from 12 o'clock). fraction=1 → full cover.
func _draw_cooldown_sweep(center: Vector2, radius: float, fraction: float) -> void:
	_skill_pad._draw_cooldown_sweep(center, radius, fraction)

func _draw_skill_runtime_overlays(font: Font) -> void:
	_skill_pad._draw_skill_runtime_overlays(font)

func spend_mp(amount: float) -> bool:
	return _vitals.spend_mp(amount)

func _vitals_bar_width(_vp_size: Vector2) -> float:
	return _vitals._vitals_bar_width(_vp_size)

func _hp_bar_rect(vp: Vector2) -> Rect2:
	return _vitals._hp_bar_rect(vp)

func _mp_bar_rect(vp: Vector2) -> Rect2:
	return _vitals._mp_bar_rect(vp)

func _vitals_label(kind: String) -> String:
	return _vitals._vitals_label(kind)

func _player_portrait_path() -> String:
	return _vitals._player_portrait_path()

func _player_portrait_tex() -> Texture2D:
	return _vitals._player_portrait_tex()

func _minimap_circle_info(rect: Rect2) -> Dictionary:
	return _top_bar._minimap_circle_info(rect)

func _draw_player_block(vp: Vector2, font: Font) -> void:
	_vitals._draw_player_block(vp, font)

## Each marker: {x, y, kind, self}; coordinates are grid tiles.
func set_minimap_entities(entities: Array, map_size: Vector2 = Vector2(100, 100)) -> void:
	_top_bar.set_minimap_entities(entities, map_size)

func show_nav_arrival() -> void:
	_top_bar.guide.arrived_until = Time.get_ticks_msec() + 1800
	queue_redraw()

func set_map_overlay_meta(meta: Dictionary) -> void:
	_map_meta = meta.duplicate(true)
	queue_redraw()
	if _panel_layer and _panel == "map":
		_panel_layer.queue_redraw()

func _draw_mu_orb(center: Vector2, radius: float, ratio: float, fill_dark: Color, fill_bright: Color, rim_glow: Color, label_text: String, font: Font) -> void:
	draw_circle(center, radius + 3.0, Color(0.025, 0.035, 0.08, 0.96))
	draw_circle(center, radius, Color(0.06, 0.045, 0.05, 0.94))
	var fill_r := radius - 2.5
	var clamped := clampf(ratio, 0.0, 1.0)
	if clamped > 0.01:
		var water_top := center.y + fill_r - fill_r * 2.0 * clamped
		var pts := PackedVector2Array()
		var cols := PackedColorArray()
		var steps := 36
		for s in range(steps + 1):
			var a := float(s) * TAU / float(steps)
			var py := clampf(center.y + sin(a) * fill_r, water_top, center.y + fill_r)
			var px := center.x + cos(a) * fill_r
			pts.append(Vector2(px, py))
			var t := clampf((py - water_top) / maxf(fill_r * 2.0, 1.0), 0.0, 1.0)
			cols.append(fill_bright.lerp(fill_dark, t))
		if pts.size() >= 3:
			draw_polygon(pts, cols)
		var wave_dx := sqrt(maxf(0.0, fill_r * fill_r - (water_top - center.y) * (water_top - center.y)))
		if wave_dx > 3.0:
			draw_line(Vector2(center.x - wave_dx * 0.88, water_top), Vector2(center.x + wave_dx * 0.88, water_top), rim_glow, 1.6)
	# Glass specular arc & sculpted dragon-claw crystal orb bezel (fallback to gold arcs)
	draw_arc(center + Vector2(-radius * 0.14, -radius * 0.14), radius * 0.62, PI * 1.15, PI * 1.65, 16, Color(1.0, 1.0, 1.0, 0.36), 2.2)
	var orb_tex := MuTheme.chrome_tex("orb_frame.png")
	if orb_tex != null:
		var side := 2.0 * radius / 0.72
		draw_texture_rect(orb_tex, Rect2(center - Vector2(side, side) * 0.5, Vector2(side, side)), false)
	else:
		draw_arc(center, radius + 0.8, 0.0, TAU, 48, MuTheme.GOLD, 2.2)
		draw_arc(center, radius - 2.0, 0.0, TAU, 48, MuTheme.GOLD_DIM, 1.0)
	if font:
		draw_string_outline(font, Vector2(center.x - radius, center.y + 4.0), label_text, HORIZONTAL_ALIGNMENT_CENTER, radius * 2.0, MuTheme.FS_TINY, 2, MuTheme.FONT_OUTLINE)
		draw_string(font, Vector2(center.x - radius, center.y + 4.0), label_text, HORIZONTAL_ALIGNMENT_CENTER, radius * 2.0, MuTheme.FS_TINY, Color.WHITE)

func _draw() -> void:
	var vp := _vp()
	var safe := _safe_rect()
	var cx := safe.position.x + safe.size.x * 0.5
	var by := safe.end.y
	var font := MuTheme.body_font()
	if font == null:
		font = ThemeDB.fallback_font

	
	# 1. 底部通栏绿色分段经验条（全宽贴底边 + EXP 徽标 + 10 段刻度）
	var exp_left := safe.position.x + 42.0
	var exp_w := maxf(160.0, safe.size.x - 84.0)
	var exp_rect := Rect2(exp_left, by - 12.0, exp_w, 9.0)
	draw_rect(Rect2(safe.position.x + 4.0, by - 15.0, safe.size.x - 8.0, 15.0), Color(0.02, 0.035, 0.085, 0.88))
	draw_rect(exp_rect.grow(1.5), Color(0.03, 0.05, 0.11, 0.94))
	MuTheme.draw_bar(self, exp_rect, exp_ratio, "exp")
	for seg in range(1, 10):
		var sx := exp_rect.position.x + exp_rect.size.x * (float(seg) / 10.0)
		draw_line(Vector2(sx, exp_rect.position.y + 1.0), Vector2(sx, exp_rect.end.y - 1.0), Color(0.04, 0.05, 0.09, 0.72), 1.2)
	if font:
		draw_string_outline(font, Vector2(safe.position.x + 8.0, by - 3.0), "EXP", HORIZONTAL_ALIGNMENT_LEFT, 34.0, MuTheme.FS_TINY, 2, Color(0.02, 0.03, 0.08, 0.96))
		draw_string(font, Vector2(safe.position.x + 8.0, by - 3.0), "EXP", HORIZONTAL_ALIGNMENT_LEFT, 34.0, MuTheme.FS_TINY, MuTheme.TEXT_GOLD)
		var need_exp := ServerRules.exp_to_next(GameApp.level)
		var cur_exp := mini(int(GameApp.exp), need_exp)
		var pct := int(round(exp_ratio * 100.0))
		var exp_text := "Lv.%d  ·  %d / %d (%d%%)" % [GameApp.level, cur_exp, need_exp, pct]
		draw_string_outline(font, Vector2(exp_rect.position.x, exp_rect.position.y - 4.0), exp_text, HORIZONTAL_ALIGNMENT_CENTER, exp_rect.size.x, MuTheme.FS_TINY, 2, Color(0.02, 0.03, 0.08, 0.96))
		draw_string(font, Vector2(exp_rect.position.x, exp_rect.position.y - 4.0), exp_text, HORIZONTAL_ALIGNMENT_CENTER, exp_rect.size.x, MuTheme.FS_TINY, MuTheme.TEXT_MAIN)
	# Bottom-center quick bar sculpted dragon-wing tray + classic MU HP/MP crystal orbs when visible
	if _panel == "" and not _has_blocking_overlay() and safe_quick_bar_fits():
		var total_qb := float(_quick_bar_buttons.size()) * 44.0 + float(_quick_bar_buttons.size() - 1) * 8.0
		var qb_r := Rect2(cx - total_qb * 0.5 - 8.0, by - 64.0, total_qb + 16.0, 48.0)
		var tray_tex := MuTheme.chrome_tex("bottom_tray.png")
		if tray_tex != null:
			var tray_r := Rect2(qb_r.position - Vector2(22.0, 6.0), qb_r.size + Vector2(44.0, 12.0))
			draw_texture_rect(tray_tex, tray_r, false)
		else:
			draw_rect(qb_r, Color(0.035, 0.055, 0.135, 0.82), true)
			draw_rect(qb_r, Color(0.76, 0.60, 0.24, 0.78), false, 1.2)
		var orb_r := 20.0
		var left_orb_c := Vector2(qb_r.position.x - orb_r - 24.0, qb_r.position.y + qb_r.size.y * 0.5)
		var right_orb_c := Vector2(qb_r.end.x + orb_r + 24.0, qb_r.position.y + qb_r.size.y * 0.5)
		if left_orb_c.x - orb_r * 1.4 >= safe.position.x + 210.0 and right_orb_c.x + orb_r * 1.4 <= _skill_cluster_rect(vp).position.x - 6.0:
			_draw_mu_orb(left_orb_c, orb_r, hp_ratio, Color(0.45, 0.04, 0.05, 0.96), Color(0.95, 0.18, 0.14, 0.96), Color(1.0, 0.58, 0.45, 0.9), "%d%%" % int(round(hp_ratio * 100.0)), font)
			_draw_mu_orb(right_orb_c, orb_r, mp_ratio, Color(0.04, 0.12, 0.48, 0.96), Color(0.18, 0.52, 1.0, 0.96), Color(0.55, 0.86, 1.0, 0.9), "%d%%" % int(round(mp_ratio * 100.0)), font)

	# Auto-adventure rotating cog banner above quick bar when enabled
	if _panel == "" and not _has_blocking_overlay() and _auto_adventure_enabled() and font:
		var pill_w := 176.0
		var pill_r := Rect2(cx - pill_w * 0.5, by - 96.0, pill_w, 24.0)
		draw_rect(pill_r, Color(0.05, 0.04, 0.03, 0.88), true)
		draw_rect(pill_r, MuTheme.GOLD, false, 1.2)
		var gear_c := Vector2(pill_r.position.x + 16.0, pill_r.get_center().y)
		var spin := float(Time.get_ticks_msec()) * 0.004
		draw_circle(gear_c, 5.0, MuTheme.GOLD_DIM)
		draw_circle(gear_c, 2.5, Color(0.05, 0.04, 0.03))
		for t_i in range(6):
			var ang := spin + float(t_i) * TAU / 6.0
			draw_line(gear_c + Vector2(cos(ang), sin(ang)) * 4.5, gear_c + Vector2(cos(ang), sin(ang)) * 7.2, MuTheme.GOLD_HI, 2.0)
		var stop_hint := "挂机中 · 再点挂机停止"
		var hint_pos := pill_r.position + Vector2(24, 17)
		draw_string_outline(font, hint_pos, stop_hint, HORIZONTAL_ALIGNMENT_CENTER, pill_w - 30.0, MuTheme.FS_TINY, 2, MuTheme.FONT_OUTLINE)
		draw_string(font, hint_pos, stop_hint, HORIZONTAL_ALIGNMENT_CENTER, pill_w - 30.0, MuTheme.FS_TINY, MuTheme.TEXT_GOLD)

	# 3. 左上角色块：圆形头像 + 等级 + HP/MP 绝对数值（左下让给虚拟摇杆）
	_draw_player_block(vp, font)

	var atk_c := _attack_center()
	if _skill_flash > 0.0 and _skill_slot_filled(active_skill_idx):
		draw_circle(atk_c + _skill_slot_offset(active_skill_idx), SKILL_R * GameApp.skill_pad_scale - 2.0, Color(0.04, 0.06, 0.14, 0.45))
	# U12: cooldown clockwise sweep + remaining text + low-mana grey/blue + CD-end gold flash.
	_draw_skill_runtime_overlays(font)

	# 5. 右上功能按钮由真实 Button 节点提供（见 _build_touch_ui），这里只画小地图。
	_draw_minimap(_minimap_rect(vp))
	if _reconnect_alpha > 0.0:
		var banner := Rect2(cx - 164, safe.position.y + 16, 328, 48)
		draw_rect(banner, Color(0.04, 0.03, 0.025, 0.94 * _reconnect_alpha))
		draw_rect(banner, Color(MuTheme.GOLD_DIM, _reconnect_alpha), false, 2)
		draw_string(font, banner.position + Vector2(0, 32), "连接中断  ·  正在重连…", HORIZONTAL_ALIGNMENT_CENTER,
			banner.size.x, 22, Color(MuTheme.GOLD_HI, _reconnect_alpha))
	if _skill_flash > 0.0:
		draw_string(font, Vector2(cx - 100, by - 122), "施放: " + _skill_display_name(active_skill_idx), HORIZONTAL_ALIGNMENT_LEFT, 250, MuTheme.FS_BODY, MuTheme.TEXT_GOLD)
	# U4: panel chrome is drawn on _panel_layer above the dim ColorRect shield.
	if _panel_layer:
		_panel_layer.queue_redraw()

func _on_panel_layer_draw() -> void:
	if _panel == "" or _panel_layer == null:
		return
	_draw_panel_on(_panel_layer, _vp())

func _draw_minimap(rect: Rect2) -> void:
	_top_bar._draw_minimap(rect)

func _draw_minimap_on(canvas: Control, rect: Rect2) -> void:
	_top_bar._draw_minimap_on(canvas, rect)

func _draw_panel_on(canvas: Control, vp: Vector2) -> void:
	var rect := _panel_rect(vp)
	var font := MuTheme.body_font()
	if font == null:
		font = ThemeDB.fallback_font
	if _panel == "map":
		if _travel.expanded:
			return
		MuTheme.draw_panel(canvas, rect)
		_draw_minimap_on(canvas, rect.grow(-6.0))
		_top_bar.draw_map_atlas_chrome(canvas, rect)
		return
	if _panel == "menu":
		PanelSkin.draw_window(canvas, rect)
		MuTheme.draw_title(canvas, rect.position + Vector2(20, 37), "菜单", rect.size.x - 76)
		return
	MuTheme.draw_panel(canvas, rect, _panel == "bag")
	canvas.draw_rect(Rect2(rect.position + Vector2(10, 44), Vector2(rect.size.x - 20, 1)), MuTheme.GOLD, true)
	var title := "背包"
	if _panel == "equip":
		title = "装备"
	elif _panel == "npc":
		title = _npc_title
	MuTheme.draw_title(canvas, rect.position + Vector2(32, 34), title, rect.size.x - CLOSE_BTN_SIZE - 56)
	var sel_idx: int = item_detail.selected if item_detail else -1
	if _panel == "bag":
		for y in range(5):
			for x in range(8):
				var idx: int = y * 8 + x + _bag_panel.page * 40
				if idx >= GameApp.inventory.capacity:
					continue
				var bag_item: Dictionary = GameApp.inventory.bag.get(idx, {})
				MuTheme.draw_slot(canvas, _bag_rect(rect, idx), MuTheme.item_quality_kind(bag_item), idx == sel_idx)
			# P2-2 empty hint drawn once after loop via bag_empty_hint flag
		var footer := Rect2(rect.position + Vector2(12, rect.size.y - BAG_FOOTER_H + 2.0), Vector2(rect.size.x - 24, BAG_FOOTER_H - 10.0))
		canvas.draw_rect(footer, MuTheme.PANEL_BG)
		canvas.draw_rect(footer, MuTheme.GOLD_DIM, false, 1.2)
		var footer_y := footer.position.y + 13.0
		var footer_right: String = "背包 %d/%d" % [GameApp.inventory.bag.size(), GameApp.inventory.capacity]
		if not bag_slot_filter.is_empty():
			var part := bag_slot_filter
			for i in range(EQUIP_KEYS.size()):
				if EQUIP_KEYS[i] == bag_slot_filter:
					part = ["武器", "头盔", "铠甲", "护腿", "手套", "靴子", "翅膀", "盾牌", "戒指"][i]
					break
			footer_right = "筛选 · %s" % part
		var inv = GameApp.inventory
		var footer_color := MuTheme.TEXT_SUB
		if inv.excellent_every > 0:
			var counter := "卓越保底 %d/%d" % [inv.excellent_misses, inv.excellent_every]
			if inv.excellent_misses + 1 >= inv.excellent_every:
				counter = "下件必卓越 %d/%d" % [inv.excellent_misses, inv.excellent_every]
			footer_right = counter if bag_slot_filter.is_empty() else "%s · 卓越%d/%d" % [footer_right.trim_prefix("筛选 · "), inv.excellent_misses, inv.excellent_every]
			footer_color = Color("70ff9c")
		# Stack balances left of the recycle and expansion actions.
		var text_width := footer.size.x - 288.0
		canvas.draw_string(font, Vector2(footer.position.x + 10, footer_y), "金币 %d" % GameApp.inventory.gold, HORIZONTAL_ALIGNMENT_LEFT, text_width, MuTheme.FS_SMALL, MuTheme.TEXT_GOLD)
		canvas.draw_string(font, Vector2(footer.position.x + 10, footer_y + 17), footer_right, HORIZONTAL_ALIGNMENT_LEFT, text_width, 13, footer_color)
	elif _panel == "equip":
		var cls := ServerRules.class_name_of(GameApp.my_class)
		if not cls.is_empty():
			canvas.draw_string(font, rect.position + Vector2(rect.size.x * 0.32, 34), "Lv.%d  %s" % [GameApp.level, cls], HORIZONTAL_ALIGNMENT_RIGHT, rect.size.x * 0.50, MuTheme.FS_SMALL, MuTheme.TEXT_SUB)
		for i in range(EQUIP_KEYS.size()):
			var eq_item: Dictionary = GameApp.inventory.equip.get(EQUIP_KEYS[i], {})
			MuTheme.draw_slot(canvas, _equip_rect(rect, i), MuTheme.item_quality_kind(eq_item), 80 + i == sel_idx, EQUIP_KEYS[i])
	elif _panel == "npc":
		if _npc_dialog.draw_teleport_preview(canvas, rect, font):
			return
		if _npc_portrait != null:
			var side := minf(128, rect.size.x * 0.32)
			var portrait_rect := Rect2(rect.position + Vector2(20, 56), Vector2.ONE * side)
			canvas.draw_rect(portrait_rect.grow(3.0), Color(0.10, 0.075, 0.062, 0.96))
			canvas.draw_texture_rect(_npc_portrait, portrait_rect, false)
			canvas.draw_rect(portrait_rect, MuTheme.GOLD, false, 2.0)
			canvas.draw_rect(portrait_rect.grow(3.0), MuTheme.GOLD_DIM, false, 1.0)
		if _npc_text_scroll == null:
			for line in _npc_text_layout(rect.size.x):
				canvas.draw_string(font, rect.position + line.position, line.text, HORIZONTAL_ALIGNMENT_LEFT, line.width, MuTheme.FS_SMALL, MuTheme.TEXT_MAIN)

# Re-measure each character against the current row width, so overflow continues
# below the square portrait at full width, preserving explicit paragraph breaks.
func _npc_text_layout(panel_width: float) -> Array[Dictionary]:
	return _npc_dialog._npc_text_layout(panel_width)

