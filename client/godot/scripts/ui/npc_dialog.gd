# res://scripts/ui/npc_dialog.gd
extends RefCounted
class_name NpcDialog

## Extracted from mu_hud.gd (U14). Holds a back-ref to the HUD Control; behavior unchanged.
const QuestProgress = preload("res://scripts/ui/quest_progress.gd")
var _tracker_progress: Control
var hud: Control
var teleport_preview_idx: int = 0

func _init(p_hud: Control) -> void:
	hud = p_hud

func request_npc_dialog(npc_id: int) -> void:
	if GameApp.offline or GameApp.client == null or not GameApp.client.is_open():
		return # The offline body is already visible, including on send failure.
	if not GameApp.client.frame_received.is_connected(_on_npc_frame):
		GameApp.client.frame_received.connect(_on_npc_frame)
	hud._npc_pending_id = npc_id
	hud._npc_pending_seq = GameApp.client.send_cmd(1032, {"npcId": npc_id})
	var generation = hud._npc_generation
	await hud.get_tree().create_timer(4.0).timeout
	if generation == hud._npc_generation:
		hud._npc_pending_seq = -1 # Late replies must not replace the fallback.

func _on_npc_frame(cmd: int, seq: int, payload: Variant) -> void:
	if cmd != 1033 or seq != hud._npc_pending_seq or hud._panel != "npc":
		return
	hud._npc_pending_seq = -1
	if not (payload is Dictionary) or not payload.get("ok", false):
		return
	if int(payload.get("npcId", -1)) != hud._npc_pending_id:
		return
	hud._dialog_payload = payload.duplicate(true)
	GameApp.quest_state.set_npc_quests(payload.get("questIds", []))
	var lines: Variant = payload.get("text", [])
	if lines is Array and not lines.is_empty():
		var text = PackedStringArray()
		for line in lines:
			text.append(str(line))
		hud._npc_body = "\n".join(text)
	_rebuild_dialog_actions()
	hud.queue_redraw()

const NPC_SUBTITLES := {
	1: "勇者大陆 · 军械铁匠",
	2: "勇者大陆 · 军需与私人金库",
	3: "勇者大陆 · 反抗军情报枢纽",
	4: "勇者大陆 · 古法阵守门人",
	5: "勇者大陆 · 混沌炼金匠师",
	6: "勇者大陆 · 圣战大天使使者",
	7: "勇者大陆 · 深渊裂隙守望者",
	8: "仙踪林 · 精灵边境哨兵",
	9: "冰风谷 · 雪原入口哨卫",
	10: "地下城 · 古陵前哨向导",
	9201: "冰风谷 · 远征军武器匠",
	9202: "冰风谷 · 雪原补给掌柜",
	9203: "冰风谷 · 传送魔导士",
	9401: "死亡沙漠 · 沙海向导",
	9501: "天空之城 · 云端向导",
	9301: "亚特兰蒂斯 · 海沟向导",
}

func show_npc_dialog(npc_id: int, title: String) -> void:
	hud._npc_generation += 1
	hud._npc_pending_seq = -1
	hud._dialog_npc_id = npc_id
	hud._dialog_payload = {}
	GameApp.quest_state.set_npc_quests([])
	_rebuild_dialog_actions()
	var sub := str(NPC_SUBTITLES.get(npc_id, ""))
	hud._npc_title = "%s  ·  %s" % [title, sub] if not sub.is_empty() and not title.ends_with(sub) else title
	hud._npc_body = str(ServerRules.NPC_GREETINGS.get(npc_id, hud.NPC_GREETING_FALLBACK))
	hud._npc_portrait = null
	var path := "res://assets/ui/portraits/npc_%d.png" % npc_id
	if ResourceLoader.exists(path):
		if not hud._icon_cache.has(path):
			hud._icon_cache[path] = load(path)
		hud._npc_portrait = hud._icon_cache[path]
	hud.open_panel("npc")

func _tracker_tab_style(active: bool) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color("573817ef") if active else Color("181511e0")
	s.expand_margin_top = -6
	s.expand_margin_bottom = -6
	s.border_color = MuTheme.GOLD if active else Color(0.55, 0.44, 0.20, 0.65)
	s.set_border_width_all(1)
	s.corner_radius_top_left = 4
	s.corner_radius_top_right = 4
	s.content_margin_left = 6
	s.content_margin_right = 6
	s.content_margin_top = 2
	s.content_margin_bottom = 2
	return s

func _apply_tracker_card_style() -> void:
	if hud.quest_tracker == null:
		return
	var s := StyleBoxFlat.new()
	s.bg_color = Color("181511eb")
	# Leave room for the progress strip without enlarging the hit area.
	var inset := 2 if _tracker_progress or "\n" in hud.quest_tracker.text else 6
	s.expand_margin_top = -inset
	s.expand_margin_bottom = -inset
	s.border_color = Color(0.68, 0.54, 0.22, 0.78)
	s.set_border_width_all(1)
	if hud._tracker_tab == "quest":
		s.border_width_left = 3
		s.border_color = MuTheme.GOLD_HI
	s.corner_radius_bottom_left = 5
	s.corner_radius_bottom_right = 5
	s.corner_radius_top_right = 5
	s.content_margin_left = 10
	s.content_margin_right = 10
	s.content_margin_top = 2
	s.content_margin_bottom = 2
	var hov := s.duplicate()
	hov.bg_color = Color(0.16, 0.10, 0.05, 0.82)
	hov.border_color = MuTheme.GOLD_HI
	hud.quest_tracker.add_theme_stylebox_override("normal", s)
	hud.quest_tracker.add_theme_stylebox_override("hover", hov)
	hud.quest_tracker.add_theme_stylebox_override("pressed", hov)
	hud.quest_tracker.add_theme_stylebox_override("focus", s)
	hud.quest_tracker.alignment = HORIZONTAL_ALIGNMENT_LEFT
	hud.quest_tracker.clip_text = true
	if hud.quest_log_button:
		var q_active: bool = (hud._tracker_tab == "quest")
		hud.quest_log_button.add_theme_stylebox_override("normal", _tracker_tab_style(q_active))
		hud.quest_log_button.add_theme_stylebox_override("hover", _tracker_tab_style(true))
		hud.quest_log_button.add_theme_stylebox_override("pressed", _tracker_tab_style(true))
		hud.quest_log_button.add_theme_color_override("font_color", MuTheme.TEXT_GOLD if q_active else MuTheme.TEXT_MUTED)
	if hud._story_tab:
		var active: bool = hud._tracker_tab == "story"
		hud._story_tab.add_theme_stylebox_override("normal", _tracker_tab_style(active))
		hud._story_tab.add_theme_stylebox_override("hover", _tracker_tab_style(true))
		hud._story_tab.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	if hud._tracker_party_btn:
		var p_active: bool = (hud._tracker_tab == "party")
		hud._tracker_party_btn.add_theme_stylebox_override("normal", _tracker_tab_style(p_active))
		hud._tracker_party_btn.add_theme_stylebox_override("hover", _tracker_tab_style(true))
		hud._tracker_party_btn.add_theme_stylebox_override("pressed", _tracker_tab_style(true))
		hud._tracker_party_btn.add_theme_color_override("font_color", MuTheme.TEXT_GOLD if p_active else MuTheme.TEXT_MUTED)
	if hud._tracker_toggle_btn:
		hud._tracker_toggle_btn.add_theme_stylebox_override("normal", _tracker_tab_style(false))
		hud._tracker_toggle_btn.add_theme_stylebox_override("hover", _tracker_tab_style(true))
		hud._tracker_toggle_btn.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
		hud._tracker_toggle_btn.text = "▶" if hud._tracker_collapsed else "▼"

var _shown_quest := 0

func _quest_changed() -> void:
	if hud.quest_tracker:
		if _tracker_progress:
			_tracker_progress.queue_free()
			_tracker_progress.hide()
			_tracker_progress = null
		hud.quest_log_button.text = "任务" if GameApp.story.is_empty() else "支线"
		if hud._tracker_tab == "story" and not GameApp.story.is_empty():
			var ch = GameApp.story.chapter
			if ch == null:
				hud.quest_tracker.text = "◆ 暮钟之誓 · 全篇完成"
			else:
				var task := str(ch.objective).split(" (")[0]
				hud.quest_tracker.text = ""
				_tracker_progress = QuestProgress.new(hud.quest_tracker, null, 0, true, ch)
				_tracker_progress.route.text = "目标达成 · 点击领奖" if GameApp.story.count >= ch.goal else task
		elif hud._tracker_tab == "party":
			var members: Array = GameApp.party_members if "party_members" in GameApp and GameApp.party_members is Array else []
			if members.is_empty():
				hud.quest_tracker.text = "◆ 当前暂无队伍\n点击附近玩家发起组队"
			else:
				hud.quest_tracker.text = "◆ 队伍成员 (%d 人)" % members.size()
		else:
			hud.quest_tracker.text = "◆ 暂无任务 · 点击接取任务"
			var state: QuestState = GameApp.quest_state
			var id := state.tracked_id()
			_shown_quest = id
			if id:
				hud.quest_tracker.text = ""
				_tracker_progress = QuestProgress.new(hud.quest_tracker, state, id, true)
				_tracker_progress.route.text = hud._top_bar.guide.route_text
		var show_chrome: bool = (hud._panel == "") and not (hud.has_method("_has_blocking_overlay") and hud._has_blocking_overlay())
		_apply_tracker_card_style()
		hud.quest_tracker.size.y = hud.quest_tracker.get_combined_minimum_size().y
		hud.quest_tracker.visible = show_chrome and not hud._tracker_collapsed
	_rebuild_dialog_actions()

func update_route(text: String) -> void:
	if hud._tracker_tab != "quest": return
	# Movement can change the nearest task without a quest sync.
	var id := GameApp.quest_state.tracked_id()
	if id != _shown_quest:
		_quest_changed()
	if _tracker_progress:
		_tracker_progress.route.text = text

func _open_quest_panel(id: int) -> void:
	hud.close_panel()
	if hud._red_dots:
		hud._red_dots.clear_on_open("quest")
	var existing := hud.get_node_or_null("QuestUI")
	if existing != null:
		existing.queue_free()
	var pref = hud.get_node_or_null("UiPrefetch") if hud else null
	var ui: Control = pref.take_panel("quest") if pref else load("res://scripts/ui/quest_ui.gd").new()
	if ui == null:
		ui = load("res://scripts/ui/quest_ui.gd").new()
	ui.name = "QuestUI"
	ui.z_index = 22
	ui.visible = true
	ui.modulate = Color(1, 1, 1, 1)
	hud.add_child(ui)
	if hud.has_method("_wire_overlay_chrome"):
		hud._wire_overlay_chrome(ui)
	ui.open_quest(id)

func _apply_dragon_cta_style(b: Button) -> void:
	hud._apply_menu_row_style(b, false)
	var tex := MuTheme.chrome_tex("btn_enter_dragon.png")
	if tex == null:
		return
	var sb := StyleBoxTexture.new()
	sb.texture = tex
	sb.texture_margin_left = 48.0
	sb.texture_margin_right = 48.0
	sb.texture_margin_top = 12.0
	sb.texture_margin_bottom = 12.0
	sb.content_margin_left = 24.0
	sb.content_margin_right = 24.0
	sb.content_margin_top = 6.0
	sb.content_margin_bottom = 6.0
	var hov := sb.duplicate() as StyleBoxTexture
	hov.modulate_color = Color(1.16, 1.12, 1.04)
	var prs := sb.duplicate() as StyleBoxTexture
	prs.modulate_color = Color(0.84, 0.82, 0.86)
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("focus", sb)
	b.add_theme_stylebox_override("hover", hov)
	b.add_theme_stylebox_override("pressed", prs)
	b.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	b.add_theme_color_override("font_hover_color", MuTheme.GOLD_HI)

func _rebuild_dialog_actions() -> void:
	if hud.dialog_actions == null: return
	for child in hud.dialog_actions.get_children():
		hud.dialog_actions.remove_child(child)
		child.queue_free()
	if hud._dialog_npc_id == 3 and GameApp.map_id == "lorencia":
		var escort := Button.new()
		escort.name = "EscortButton"
		escort.text = "商队押镖"
		escort.custom_minimum_size = Vector2(88, 44)
		hud._apply_menu_row_style(escort, false)
		hud.dialog_actions.add_child(escort)
		escort.pressed.connect(func():
			hud.close_panel()
			GameApp.escort_action("info"))
	if ServerRules.NPC_SHOPS.has(hud._dialog_npc_id) and (hud._dialog_payload.is_empty() or (hud._dialog_payload.get("kind", "") == "shop" and hud._dialog_payload.get("hasShop", false))):
		var shop_button = Button.new()
		shop_button.text = "商店"
		shop_button.custom_minimum_size = Vector2(88, 44)
		hud._apply_menu_row_style(shop_button, false)
		hud.dialog_actions.add_child(shop_button)
		shop_button.pressed.connect(func() -> void:
			var quotes: Array = hud._dialog_payload.get("quotes", [])
			GameApp.shop_npc_id = hud._dialog_npc_id
			var shop = ShopUI.new()
			shop.name = "ShopUI"
			shop.z_index = 22
			hud.close_panel()
			hud.add_child(shop)
			if hud.has_method("_wire_overlay_chrome"):
				hud._wire_overlay_chrome(shop)
			shop.open_shop(int(ServerRules.NPC_SHOPS[GameApp.shop_npc_id]), quotes)
			shop.visibility_changed.connect(shop.queue_free, CONNECT_ONE_SHOT)
		)
	var recipes: Array = hud._dialog_payload.get("conversions", [])
	if not recipes.is_empty():
		var convert := Button.new()
		convert.name = "ConvertButton"
		convert.text = "材料转换"
		convert.custom_minimum_size = Vector2(100, 44)
		hud._apply_menu_row_style(convert, false)
		hud.dialog_actions.add_child(convert)
		convert.pressed.connect(func():
			var ui = preload("res://scripts/ui/conversion_ui.gd").new()
			ui.name = "ConversionUI"
			ui.npc_id = hud._dialog_npc_id
			ui.recipes = recipes
			hud.close_panel()
			hud.add_child(ui)
			hud._wire_overlay_chrome(ui))
	if hud._dialog_payload.get("kind", "") == "chaos":
		var combine = Button.new()
		combine.text = "合成"
		combine.custom_minimum_size = Vector2(88,44)
		hud._apply_menu_row_style(combine, false)
		hud.dialog_actions.add_child(combine)
		combine.pressed.connect(func() -> void:
			var id = hud._dialog_npc_id
			hud.close_panel()
			var ui = preload("res://scripts/ui/chaos_ui.gd").new()
			ui.name = "ChaosUI"
			ui.z_index = 22
			ui.npc_id = id
			hud.add_child(ui)
			if hud.has_method("_wire_overlay_chrome"):
				hud._wire_overlay_chrome(ui))
	if bool(hud._dialog_payload.get("hasVault", false)):
		var vault_button = Button.new()
		vault_button.name = "VaultButton"
		vault_button.text = "仓库"
		vault_button.custom_minimum_size = Vector2(88, 44)
		hud._apply_menu_row_style(vault_button, false)
		hud.dialog_actions.add_child(vault_button)
		var vault_npc := int(hud._dialog_npc_id)
		vault_button.pressed.connect(func() -> void:
			hud.close_panel()
			var ui = preload("res://scripts/ui/vault_ui.gd").new()
			ui.name = "VaultUI"
			ui.z_index = 22
			hud.add_child(ui)
			if hud.has_method("_wire_overlay_chrome"):
				hud._wire_overlay_chrome(ui)
			ui.open_vault(vault_npc)
		)
	var event_id := str(hud._dialog_payload.get("eventId", ""))
	if not event_id.is_empty():
		var enter = Button.new()
		enter.name = "EventEnterButton"
		enter.text = "进入 %s" % GameApp.event_name(event_id)
		enter.custom_minimum_size = Vector2(88, 44)
		_apply_dragon_cta_style(enter)
		hud.dialog_actions.add_child(enter)
		var event_npc := int(hud._dialog_npc_id)
		enter.pressed.connect(func() -> void:
			hud.close_panel()
			GameApp.request_event_enter(event_id, event_npc)
		)
		# 卡隆 also offers the solo arena outside the scheduled event window.
		if event_id == "devilsquare" and GameApp.map_id == "lorencia":
			var tower := Button.new()
			tower.name = "TowerEntry"
			tower.text = "万魔塔"
			tower.custom_minimum_size = Vector2(88, 44)
			_apply_dragon_cta_style(tower)
			hud.dialog_actions.add_child(tower)
			tower.pressed.connect(hud.open_tower)
	var teleports: Array = hud._dialog_payload.get("teleports", [])
	teleport_preview_idx = clampi(teleport_preview_idx, 0, maxi(teleports.size() - 1, 0))
	for idx in range(teleports.size()):
		var destination: Dictionary = teleports[idx]
		var button = Button.new()
		button.text = "%s · Lv%d · %d 金币" % [str(destination.get("name", "")), int(destination.get("minLevel", 0)), int(destination.get("fee", 0))]
		button.custom_minimum_size = Vector2(88, 44)
		_apply_dragon_cta_style(button)
		hud.dialog_actions.add_child(button)
		var map_id = str(destination.get("mapId", ""))
		var preview_i := idx
		button.mouse_entered.connect(func() -> void:
			teleport_preview_idx = preview_i
			if hud._panel_layer:
				hud._panel_layer.queue_redraw()
		)
		button.focus_entered.connect(func() -> void:
			teleport_preview_idx = preview_i
			if hud._panel_layer:
				hud._panel_layer.queue_redraw()
		)
		button.pressed.connect(func() -> void:
			hud.close_panel()
			GameApp.request_teleport(map_id)
		)
	for raw_id in hud._dialog_payload.get("questIds", []):
		var id = int(raw_id)
		var button = Button.new()
		button.text = "任务 · %s · %s" % [GameApp.quest_state.definition(id).get("name", str(id)), GameApp.quest_state.status_text(id)]
		if GameApp.quest_state.guide_offer == id:
			button.text = "▶ 引导 · " + button.text
		button.custom_minimum_size = Vector2(88, 44)
		_apply_dragon_cta_style(button)
		hud.dialog_actions.add_child(button)
		button.pressed.connect(func() -> void: _open_quest_panel(id))
	_layout_quest_ui()

func _layout_quest_ui() -> void:
	if hud.quest_tracker:
		var vp: Vector2 = hud._vp()
		var vitals: Rect2 = hud._vitals_block_rect(vp)
		var base_y: float = vitals.end.y + (36.0 if vp.y >= 520.0 else 4.0)
		var card_x: float = vitals.position.x
		var tab_h: float = 44.0
		if hud.get("quest_log_button") != null:
			hud.quest_log_button.position = Vector2(card_x, base_y)
			hud.quest_log_button.size = Vector2(70 if GameApp.story.is_empty() else 46, tab_h)
			hud._story_tab.position = Vector2(card_x + 48, base_y)
			hud._story_tab.size = Vector2(46, tab_h)
		if hud._tracker_party_btn != null:
			hud._tracker_party_btn.position = Vector2(card_x + (72 if GameApp.story.is_empty() else 96), base_y)
			hud._tracker_party_btn.size = hud.quest_log_button.size
		if hud._tracker_toggle_btn != null:
			hud._tracker_toggle_btn.position = Vector2(card_x + 144.0, base_y)
			hud._tracker_toggle_btn.size = Vector2(44.0, tab_h)
		hud.quest_tracker.position = Vector2(card_x, base_y + tab_h + 1.0)
		hud.quest_tracker.size = Vector2(188.0, 44.0)
		_apply_tracker_card_style()
	if hud.dialog_actions:
		var is_npc: bool = hud._panel == "npc"
		hud.dialog_scroll.visible = is_npc
		var rect: Rect2 = hud._panel_rect(hud._vp())
		var side: float = minf(128.0, rect.size.x * 0.32) if hud._npc_portrait != null else 0.0
		var layout_font: Font = MuTheme.body_font()
		if layout_font == null:
			layout_font = ThemeDB.fallback_font
		var teleports: Array = hud._dialog_payload.get("teleports", [])
		var has_preview: bool = is_npc and not teleports.is_empty() and rect.size.y >= 260.0
		var text_bottom: float = 192.0 if has_preview else 56.0
		if not has_preview:
			for line in _npc_text_layout(rect.size.x):
				text_bottom = maxf(text_bottom, line.position.y + layout_font.get_descent(MuTheme.FS_SMALL) + 8.0)
		var action_count: int = int(hud.dialog_actions.get_child_count())
		var needed_actions_h: float = float(action_count) * 48.0 if action_count > 0 else 0.0
		var actions_top: float = rect.size.y - 12.0
		var actions_h: float = 0.0
		if action_count > 0:
			var avail_below_text: float = maxf(0.0, rect.size.y - 12.0 - (text_bottom + 8.0))
			var min_actions_h: float = minf(needed_actions_h, maxf(48.0, rect.size.y * 0.40))
			var max_actions_h: float = maxf(48.0, avail_below_text if has_preview else rect.size.y - 116.0)
			actions_h = clampf(maxf(avail_below_text, min_actions_h), minf(48.0, needed_actions_h), max_actions_h)
			if avail_below_text >= needed_actions_h:
				actions_h = minf(needed_actions_h, actions_h)
			actions_top = maxf(text_bottom + 8.0 if has_preview else 108.0, rect.size.y - 12.0 - actions_h)
		hud.dialog_scroll.position = rect.position + Vector2(20, actions_top)
		hud.dialog_scroll.size = Vector2(rect.size.x - 40, maxf(0.0, rect.size.y - actions_top - 12.0))
		if hud.get("_npc_text_scroll") != null:
			var ts: ScrollContainer = hud._npc_text_scroll as ScrollContainer
			var tl: Label = hud._npc_text_label as Label
			ts.visible = is_npc and not has_preview
			var text_x: float = 20.0 + side + 16.0 if side > 0.0 else 20.0
			var text_h: float = maxf(48.0, minf(actions_top - 64.0, rect.size.y - 84.0))
			ts.position = rect.position + Vector2(text_x, 56.0)
			# Do not feed the scroll container's previous minimum back into its child
			# when switching from the wider atlas to an NPC with a portrait.
			var text_w := maxf(80.0, rect.size.x - text_x - 28.0)
			ts.size = Vector2(text_w, text_h)
			if tl != null:
				var px := GameApp.reading_size(MuTheme.FS_SMALL)
				if tl.get_theme_font_size("font_size") != px:
					tl.add_theme_font_size_override("font_size", px)
				if tl.text != str(hud._npc_body):
					tl.text = str(hud._npc_body)
					ts.scroll_vertical = 0

# Re-measure each character against the current row width, so overflow continues
# below the square portrait at full width, preserving explicit paragraph breaks.
func _npc_text_layout(panel_width: float) -> Array[Dictionary]:
	var lines: Array[Dictionary] = []
	var remaining = hud._npc_body
	var y = 80.0
	var side = minf(128, panel_width * 0.32) if hud._npc_portrait != null else 0.0
	var font = MuTheme.body_font()
	if font == null:
		font = ThemeDB.fallback_font
	while not remaining.is_empty():
		var beside = side > 0 and y - font.get_ascent(MuTheme.FS_SMALL) < 56 + side
		var x = 20 + side + 16 if beside else 20.0
		var width = panel_width - x - 20
		var text = ""
		var consumed = 0
		for character in remaining:
			if character == "\n":
				consumed += 1
				break
			if not text.is_empty() and font.get_string_size(text + character, HORIZONTAL_ALIGNMENT_LEFT, -1, MuTheme.FS_SMALL).x > width:
				break
			text += character
			consumed += 1
		lines.append({"text": text, "position": Vector2(x, y), "width": width})
		remaining = remaining.substr(consumed)
		y += 28.0
	return lines

const TELEPORT_BIOMES := {
	"lorencia": {"bg": Color(0.11, 0.14, 0.09), "accent": Color(0.76, 0.62, 0.30), "drops": ["祝福宝石", "灵魂宝石", "龙王套装", "卓越长剑"]},
	"noria": {"bg": Color(0.08, 0.16, 0.11), "accent": Color(0.45, 0.88, 0.56), "drops": ["祝福宝石", "玛雅之石", "精灵翼羽", "卓越之弓"]},
	"devias": {"bg": Color(0.10, 0.15, 0.22), "accent": Color(0.55, 0.84, 1.0), "drops": ["灵魂宝石", "冰之指环", "女神铠甲", "卓越法杖"]},
	"dungeon": {"bg": Color(0.14, 0.09, 0.11), "accent": Color(0.95, 0.45, 0.38), "drops": ["生命宝石", "玛雅武器", "卓越护腿", "恶魔卷轴"]},
	"raklion": {"bg": Color(0.09, 0.14, 0.24), "accent": Color(0.45, 0.92, 1.0), "drops": ["创造宝石", "冰霜巨剑", "大天使残片", "卓越首饰"]},
	"kanturu_ruins": {"bg": Color("342132"), "accent": Color("ffb95c"), "drops": ["治疗药水", "魔法药水", "金币"]},
	"icarus": {"bg": Color("183968"), "accent": Color("bdeaff"), "drops": ["治疗药水", "金币"]},
	"tarkan": {"bg": Color("482311"), "accent": Color("ffc46a"), "drops": ["治疗药水", "金币"]},
	"atlans": {"bg": Color("08204a"), "accent": Color("48ffe4"), "drops": ["罗马短剑", "圆盾", "治疗药水"]},
	"calmness": {"bg": Color(0.08, 0.16, 0.18), "accent": Color(0.42, 0.96, 0.82), "drops": ["生命宝石", "灵魂宝石", "卓越双翼", "高阶防具"]},
	"elbeland": {"bg": Color(0.11, 0.12, 0.20), "accent": Color(0.68, 0.64, 1.0), "drops": ["创造宝石", "幻术秘典", "卓越法袍", "祝福宝石"]},
	"darkforest": {"bg": Color(0.07, 0.13, 0.10), "accent": Color(0.42, 0.86, 0.48), "drops": ["卓越武器", "灵魂宝石", "暗林护符", "高阶手甲"]},
	"crywolf": {"bg": Color(0.16, 0.12, 0.10), "accent": Color(1.0, 0.62, 0.28), "drops": ["狼魂徽记", "卓越头盔", "创造宝石", "祝福宝石"]},
	"kanturu": {"bg": Color(0.18, 0.13, 0.08), "accent": Color(1.0, 0.78, 0.32), "drops": ["再生原石", "卓越巨剑", "神鹰之羽", "灵魂宝石"]},
	"kalima": {"bg": Color(0.08, 0.11, 0.19), "accent": Color(0.48, 0.76, 1.0), "drops": ["昆顿印记", "卓越神兵", "祝福宝石", "灵魂宝石"]},
	"karutan": {"bg": Color(0.17, 0.12, 0.09), "accent": Color(0.96, 0.64, 0.28), "drops": ["卓越防具", "创造宝石", "祝福宝石", "高阶戒指"]},
	"loren": {"bg": Color(0.19, 0.09, 0.08), "accent": Color(1.0, 0.42, 0.26), "drops": ["罗兰战旗", "卓越极品", "创造宝石", "灵魂宝石"]},
}

func draw_teleport_preview(canvas: Control, rect: Rect2, font: Font) -> bool:
	var teleports: Array = hud._dialog_payload.get("teleports", [])
	if teleports.is_empty() or rect.size.y < 260.0:
		return false
	var idx := clampi(teleport_preview_idx, 0, teleports.size() - 1)
	var dest: Dictionary = teleports[idx]
	var mid := str(dest.get("mapId", "lorencia"))
	var mname := str(dest.get("name", mid))
	var min_lv := int(dest.get("minLevel", 0))
	var fee := int(dest.get("fee", 0))
	var biome: Dictionary = TELEPORT_BIOMES.get(mid, TELEPORT_BIOMES["lorencia"])
	var card := Rect2(rect.position + Vector2(20, 54), Vector2(rect.size.x - 40, 128.0))
	canvas.draw_rect(card, Color(0.04, 0.055, 0.12, 0.92), true)
	canvas.draw_rect(card, MuTheme.GOLD_DIM, false, 1.2)

	# Left: dark-fantasy terrain thumbnail + safe zone & monster dots
	var thumb := Rect2(card.position + Vector2(8, 8), Vector2(minf(154.0, card.size.x * 0.42), card.size.y - 16.0))
	var bg: Color = biome["bg"]
	var accent: Color = biome["accent"]
	canvas.draw_rect(thumb, bg, true)
	canvas.draw_rect(Rect2(thumb.position + Vector2(thumb.size.x * 0.36, thumb.size.y * 0.32), thumb.size * 0.28), Color(accent.r, accent.g, accent.b, 0.22), true)
	canvas.draw_rect(Rect2(thumb.position + Vector2(thumb.size.x * 0.36, thumb.size.y * 0.32), thumb.size * 0.28), accent, false, 1.2)
	for dot_i in range(6):
		var dx := fmod(float(dot_i * 37 + mid.hash()), 70.0) / 100.0
		var dy := fmod(float(dot_i * 53 + mid.length() * 19), 70.0) / 100.0
		canvas.draw_circle(thumb.position + Vector2((0.15 + dx) * thumb.size.x, (0.15 + dy) * thumb.size.y), 2.5, MuTheme.HP_LIGHT)
	canvas.draw_rect(thumb, MuTheme.GOLD, false, 1.4)
	canvas.draw_string_outline(font, Vector2(thumb.position.x + 4, thumb.end.y - 6), mname, HORIZONTAL_ALIGNMENT_CENTER, thumb.size.x - 8, MuTheme.FS_TINY, 2, MuTheme.FONT_OUTLINE)
	canvas.draw_string(font, Vector2(thumb.position.x + 4, thumb.end.y - 6), mname, HORIZONTAL_ALIGNMENT_CENTER, thumb.size.x - 8, MuTheme.FS_TINY, MuTheme.TEXT_GOLD)

	# Right: rare drops grid + entry conditions
	var right_x := thumb.end.x + 10.0
	var right_w := card.end.x - right_x - 8.0
	canvas.draw_string(font, Vector2(right_x, card.position.y + 20), "★ 珍稀掉落预览", HORIZONTAL_ALIGNMENT_LEFT, right_w, MuTheme.FS_TINY, MuTheme.TEXT_GOLD)
	var drops: Array = biome["drops"]
	var cell_w := (right_w - 6.0) * 0.5
	for di in range(mini(drops.size(), 4)):
		var col_i := di % 2
		var row_i := di / 2
		var dr := Rect2(right_x + float(col_i) * (cell_w + 6.0), card.position.y + 28.0 + float(row_i) * 26.0, cell_w, 22.0)
		canvas.draw_rect(dr, Color(0.08, 0.11, 0.22, 0.94), true)
		canvas.draw_rect(dr, accent * Color(1, 1, 1, 0.72), false, 1.0)
		canvas.draw_string(font, Vector2(dr.position.x + 4, dr.position.y + 15), str(drops[di]), HORIZONTAL_ALIGNMENT_CENTER, dr.size.x - 8, MuTheme.FS_TINY, Color(0.75, 1.0, 0.78) if di >= 2 else MuTheme.TEXT_GOLD)
	var cond_col := Color(0.45, 0.95, 0.55) if GameApp.level >= min_lv else MuTheme.HP_LIGHT
	canvas.draw_string(font, Vector2(right_x, card.end.y - 12), "门槛: Lv.%d  ·  路费: %d 金币" % [min_lv, fee], HORIZONTAL_ALIGNMENT_LEFT, right_w, MuTheme.FS_TINY, cond_col)
	return true

