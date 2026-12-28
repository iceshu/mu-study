extends SceneTree

# xvfb-run -a godot --path client/godot --audio-driver Dummy --rendering-method gl_compatibility --script res://tests/ui_redesign_verify.gd
const OUT_DEFAULT := "/home/hatch/workspace/verification/ui-art/a10/after"
const SIZES := [Vector2(1280, 720), Vector2(844, 390)]
var OUT: String = OUT_DEFAULT
var shots_enabled := true
var failures := 0
var skips := 0

func _wait_sec(sec: float) -> void:
	# Pump idle frames until process time reaches sec (matches Tween deltas under load).
	var elapsed := 0.0
	while elapsed < sec:
		await process_frame
		var d := 1.0 / 60.0
		if root != null:
			d = root.get_process_delta_time()
			if d <= 0.0:
				d = 1.0 / 60.0
		elapsed += d

func _wait_panel_closed(hud) -> void:
	var n := 0
	while n < 40 and (hud._panel != "" or hud._panel_closing):
		await process_frame
		n += 1
	await process_frame

func check(ok: bool, message: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", message])
	if not ok:
		failures += 1

func skip(message: String) -> void:
	print("SKIPPED: %s" % message)
	skips += 1

## Resolve screenshot out dir. CI sets MU_VERIFY_OUT (no /home/hatch on runners).
## If the dir cannot be created/written, mark shots skipped instead of FAIL.
func _prepare_shot_out() -> void:
	var env_out := OS.get_environment("MU_VERIFY_OUT")
	if not env_out.is_empty():
		OUT = env_out.path_join("ui-art/a10/after")
	else:
		OUT = OUT_DEFAULT
	var err := DirAccess.make_dir_recursive_absolute(OUT)
	if err != OK:
		shots_enabled = false
		skip("screenshot out unavailable (%s err=%s); image save asserts skipped" % [OUT, err])
		return
	var probe := OUT.path_join(".write_probe")
	var f := FileAccess.open(probe, FileAccess.WRITE)
	if f == null:
		shots_enabled = false
		skip("screenshot out not writable (%s); image save asserts skipped" % OUT)
		return
	f.store_string("ok")
	f.close()
	DirAccess.remove_absolute(probe)

func _check_shot_save(image: Image, path: String, label: String) -> void:
	if not shots_enabled:
		skip("%s screenshot (no out dir): %s" % [label, path])
		return
	if image == null:
		check(false, "%s screenshot: null image (%s)" % [label, path])
		return
	check(image.save_png(path) == OK, "%s screenshot: %s" % [label, path])

func _initialize() -> void:
	call_deferred("run")

## Pause gameplay and disable 3D rendering, but keep scene ownership intact.
## Freeing the 3D children before first paint leaks GL textures on 4.2.
func _lighten_map_for_ui(world: Node) -> void:
	if world == null or not is_instance_valid(world):
		return
	if world.has_method("apply_graphics_quality"):
		world.apply_graphics_quality("low")
	var adventure = world.get("_adventure")
	if adventure != null and is_instance_valid(adventure):
		# RefCounted: its tick is driven by world._process, disabled below.
		adventure.set("enabled", false)
	var controller = world.get("_controller")
	if controller != null and is_instance_valid(controller):
		controller.set_process(false)
		controller.set_physics_process(false)
	world.set_process(false)
	world.set_physics_process(false)
	RenderingServer.viewport_set_disable_3d(root.get_viewport_rid(), true)

func run() -> void:
	var old_time_scale := Engine.time_scale
	# Panel open/close tweens and _wait_sec are wall-clock expensive under llvmpipe;
	# scaled time lets them finish in 1–2 frames without weakening assertions.
	Engine.time_scale = 20.0
	root.size = Vector2i(1280, 720)
	_prepare_shot_out()
	var app := root.get_node("GameApp")
	var old_class: int = app.my_class
	var old_level: int = app.level
	var old_offline: bool = app.offline
	app.offline = true
	app.my_class = 1
	app.level = 17
	app.inventory.apply_sync({
		"slots": [
			{"slot": 0, "tplId": 101, "count": 5},
			{"slot": 3, "tplId": 2, "count": 1, "lvl": 3, "exc": ["atk_rate"]},
		],
		"equip": [{"slot": "weapon", "tplId": 1, "lvl": 2, "exc": ["atk_rate"]}],
		"gold": 3622,
	})

	var hud = load("res://scripts/ui/mu_hud.gd").new()
	root.add_child(hud)
	await process_frame
	hud.set_vitals(1234, 3303, 440, 500, 0.62)

	for vp in SIZES:
		await _verify_size(hud, vp)

	hud.queue_free()
	await process_frame

	# In-game screenshots at 1280×720 for visual review.
	app.map_id = "lorencia"
	app.my_entity_id = 1
	app.my_pos = Vector2i(50, 55)
	app.hp = 1234
	app.max_hp = 3303
	app.mp = 440
	app.max_mp = 500
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	# Lighten before the first rendered frame — otherwise each process_frame is ~8s on llvmpipe.
	_lighten_map_for_ui(world)
	await process_frame
	await process_frame
	var game_hud = world._hud
	check(game_hud != null, "in-game HUD loaded")
	game_hud.set_vitals(1234, 3303, 440, 500, 0.62)
	var back: Node = world.get_node_or_null("UI/BackBtn")
	check(back is Button and not (back as Button).visible, "scene 返回登录 is hidden; action lives in the menu")
	await _assert_tip_for_all_panels(game_hud, world, "1280x720")
	_assert_u3_debug_labels(game_hud, "1280x720-ingame")
	var stick_1280 = world.get_node_or_null("%VirtualStick")
	_assert_u5_safe_area(game_hud, stick_1280, "1280x720-ingame")

	await _shot(game_hud, "", "vitals.png", "vitals close-up")
	await _shot_skills_closeup(game_hud, "skills_closeup.png", "1280x720 skills close-up")
	await _shot_skills_cooldown_closeup(game_hud, "skills_cooldown_closeup.png", "1280x720 skills cooldown close-up")
	await _assert_u8_empty_skill_slots(game_hud, "1280x720-ingame")
	await _shot(game_hud, "", "inventory_before_1280x720.png", "inventory before open 1280")
	game_hud.open_bag()
	await _shot(game_hud, "bag", "backpack.png", "backpack open")
	await _shot(game_hud, "bag", "inventory_open_1280x720.png", "inventory open 1280")
	await _shot_bag_slots_closeup(game_hud, "bag_slots_closeup.png", "1280x720 bag slots close-up")
	game_hud.close_panel()
	await _shot(game_hud, "", "inventory_closed_1280x720.png", "inventory closed 1280")
	# U10: equip shots in online/release mode — no offline tip, no 空.
	var shot_offline: bool = app.offline
	var shot_attrs: Dictionary = app.latest_attrs.duplicate(true)
	var shot_debug: Variant = game_hud._debug_build_override
	app.offline = false
	app.latest_attrs = {"level": 17, "atk": 10, "def": 5, "matk": 2, "hp": 1234, "maxHp": 3303, "mp": 440, "maxMp": 500}
	game_hud._debug_build_override = false
	game_hud.open_equip()
	game_hud._refresh_inventory()
	game_hud.item_detail.layout()
	await _shot(game_hud, "equip", "equipment.png", "equipment open")
	app.offline = shot_offline
	app.latest_attrs = shot_attrs
	game_hud._debug_build_override = shot_debug
	game_hud.open_menu()
	await _shot(game_hud, "menu", "menu.png", "menu panel open")
	game_hud.show_npc_dialog(9201, "武器商人安菲")
	await _shot(game_hud, "npc", "npc_dialog.png", "NPC dialog")

	# Phone landscape: disable project stretch so the logical viewport is truly 844×390.
	var old_scale_mode: int = root.content_scale_mode
	var old_scale_aspect: int = root.content_scale_aspect
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
	root.size = Vector2i(844, 390)
	game_hud._test_vp = Vector2.ZERO
	await process_frame
	await process_frame
	game_hud._layout_touch_ui()
	await _verify_size(game_hud, Vector2(844, 390))
	await _assert_tip_for_all_panels(game_hud, world, "844x390")
	var stick_844 = world.get_node_or_null("%VirtualStick")
	game_hud._test_vp = Vector2.ZERO
	_assert_u5_safe_area(game_hud, stick_844, "844x390-ingame")
	# Fake left-notch screenshots (vitals + stick clear of 44px inset).
	await _shot_u5_notch(game_hud, stick_844, "vitals_notch.png", "stick_notch.png")
	game_hud._test_vp = Vector2.ZERO
	game_hud.close_panel()
	await _shot(game_hud, "", "vitals_844x390.png", "phone vitals")
	await _shot_skills_closeup(game_hud, "skills_closeup_844x390.png", "844x390 skills close-up")
	await _shot_skills_cooldown_closeup(game_hud, "skills_cooldown_closeup_844x390.png", "844x390 skills cooldown close-up")
	await _assert_u8_empty_skill_slots(game_hud, "844x390-ingame")
	await _shot(game_hud, "", "inventory_before_844x390.png", "inventory before open 844")
	game_hud.open_bag()
	await _shot(game_hud, "bag", "backpack_844x390.png", "phone backpack")
	await _shot(game_hud, "bag", "inventory_open_844x390.png", "inventory open 844")
	await _shot_bag_slots_closeup(game_hud, "bag_slots_closeup_844x390.png", "844x390 bag slots close-up")
	game_hud.close_panel()
	await _shot(game_hud, "", "inventory_closed_844x390.png", "inventory closed 844")
	var shot_offline_844: bool = app.offline
	var shot_attrs_844: Dictionary = app.latest_attrs.duplicate(true)
	var shot_debug_844: Variant = game_hud._debug_build_override
	app.offline = false
	app.latest_attrs = {"level": 17, "atk": 10, "def": 5, "matk": 2, "hp": 1234, "maxHp": 3303, "mp": 440, "maxMp": 500}
	game_hud._debug_build_override = false
	game_hud.open_equip()
	game_hud._refresh_inventory()
	game_hud.item_detail.layout()
	await _shot(game_hud, "equip", "equipment_844x390.png", "phone equipment")
	app.offline = shot_offline_844
	app.latest_attrs = shot_attrs_844
	game_hud._debug_build_override = shot_debug_844
	game_hud.open_menu()
	await _shot(game_hud, "menu", "menu_844x390.png", "phone menu")
	game_hud.show_npc_dialog(9201, "武器商人安菲")
	await _shot(game_hud, "npc", "npc_dialog_844x390.png", "phone NPC dialog")

	root.content_scale_mode = old_scale_mode
	root.content_scale_aspect = old_scale_aspect
	root.size = Vector2i(1280, 720)
	world.queue_free()
	await process_frame
	RenderingServer.viewport_set_disable_3d(root.get_viewport_rid(), false)
	app.my_class = old_class
	app.level = old_level
	app.offline = old_offline
	app.inventory.reset()
	Engine.time_scale = old_time_scale
	print("ui_redesign_verify: %s (%d failures, %d skipped)" % ["PASS" if failures == 0 else "FAIL", failures, skips])
	quit(0 if failures == 0 else 1)

func _verify_size(hud, vp: Vector2) -> void:
	var tag := "%dx%d" % [int(vp.x), int(vp.y)]
	hud._test_vp = vp
	hud._layout_touch_ui()
	hud.set_vitals(1234, 3303, 440, 500, 0.62)
	await _assert_x1_toggles_in_settings(hud, tag)

	var vitals: Rect2 = hud._vitals_block_rect(vp)
	var mini: Rect2 = hud._minimap_rect(vp)
	var menu: Rect2 = hud._menu_button_rect()
	var skills: Rect2 = hud._skill_cluster_rect(vp)
	var ping := Rect2(hud._ping_label.position, hud._ping_label.size)
	check(not vitals.intersects(mini), "%s vitals do not overlap minimap" % tag)
	check(not vitals.intersects(menu), "%s vitals do not overlap menu button" % tag)
	check(not vitals.intersects(skills), "%s vitals do not overlap skill cluster" % tag)
	check(not mini.intersects(menu), "%s minimap does not overlap menu button" % tag)
	check(not mini.intersects(skills), "%s minimap does not overlap skill cluster" % tag)
	check(not menu.intersects(skills), "%s menu button does not overlap skill cluster" % tag)
	check(not ping.intersects(mini), "%s ping does not overlap minimap" % tag)
	check(not ping.intersects(menu), "%s ping does not overlap menu button" % tag)
	check(menu.size.x >= 44.0 and menu.size.y >= 44.0, "%s menu button ≥44×44" % tag)
	check(hud._menu_button.text == "菜单", "%s menu button has no key hint" % tag)
	check(hud._close_button.text == "✕", "%s close is ✕ not Esc" % tag)
	check(hud._hp_bar_rect(vp).end.y < 100.0, "%s HP bar stays top-left" % tag)
	check(hud._vitals_label("hp") == "1234/3303", "%s HP absolute label" % tag)

	for key in ["bag", "equip", "map", "menu"]:
		hud.toggle_panel(key)
		check(hud._panel == key and hud._close_button.visible, "%s %s opens with ✕" % [tag, key])
		check(hud._close_button.size.x >= 44.0 and hud._close_button.size.y >= 44.0, "%s %s ✕ ≥44×44" % [tag, key])
		var prect: Rect2 = hud._panel_rect(vp)
		check(prect.position.x >= 0.0 and prect.position.y >= 0.0, "%s %s panel on-screen origin" % [tag, key])
		check(prect.end.x <= vp.x + 0.5 and prect.end.y <= vp.y + 0.5, "%s %s panel fits viewport" % [tag, key])
		if key == "bag":
			var last: Rect2 = hud._bag_rect(prect, 39)
			check(last.end.y <= prect.end.y - 8.0, "%s bag last slot above footer" % tag)
			check(last.end.x <= prect.end.x, "%s bag last slot inside panel" % tag)
			check(hud._item_buttons[0].size.x >= 44.0 and hud._item_buttons[0].size.y >= 44.0, "%s bag slot ≥44" % tag)
		if key == "equip":
			for i in range(7):
				var slot: Rect2 = hud._equip_rect(prect, i)
				check(slot.size.y >= 40.0, "%s equip slot %d height" % [tag, i])
				check(slot.end.y <= prect.end.y + 0.5, "%s equip slot %d inside panel" % [tag, i])
				check(slot.end.x <= prect.end.x + 0.5, "%s equip slot %d inside panel x" % [tag, i])
				if i < 6:
					# A3: side slots are square (~64 when space allows).
					check(absf(slot.size.x - slot.size.y) <= 1.0, "%s equip slot %d square" % [tag, i])
					check(slot.size.x >= 40.0, "%s equip slot %d width" % [tag, i])
				else:
					check(slot.size.x >= prect.size.x * 0.5, "%s equip wings row spans" % tag)
			var doll: Rect2 = hud._equip_panel.paperdoll_rect(prect)
			check(doll.size.x >= 40.0 and doll.size.y >= 40.0, "%s paperdoll sized" % tag)
			check(doll.end.y <= prect.end.y + 0.5 and doll.position.x >= prect.position.x - 0.5, "%s paperdoll inside panel" % tag)
		if key == "menu":
			check(hud._logout_button.visible and hud._logout_button.text == "返回登录", "%s logout row visible" % tag)
			check(hud._logout_button.size.y >= 44.0, "%s logout row ≥44" % tag)
			for b in hud._fn_buttons:
				check(b.visible and b.size.y >= 44.0, "%s menu row %s ≥44" % [tag, b.text])
				check(b.text in ["背包", "装备", "地图", "技能", "排行", "邮件", "战盟"], "%s menu row has no key hint" % tag)
			check(hud._fn_buttons.size() == 7 and hud._fn_buttons[2].text == "技能" and hud._fn_buttons[4].text == "排行" and hud._fn_buttons[5].text == "邮件" and hud._fn_buttons[6].text == "战盟", "%s menu has 技能/排行/邮件/战盟" % tag)
			var row: Rect2 = hud._menu_item_rect(prect, 8)
			check(row.end.y <= prect.end.y + 0.5, "%s last menu row inside panel" % tag)
			# X1: 设置 entry replaces the top-right pickup / priority / target-rule toggles.
			check(hud._settings_button.visible and hud._settings_button.text == "设置" and hud._settings_button.size.y >= 44.0, "%s menu has 设置 ≥44" % tag)
			for b in hud._fn_buttons + [hud._event_button, hud._settings_button, hud._logout_button]:
				check(prect.encloses(_control_rect(b)), "%s menu entry %s inside panel" % [tag, b.text])
		_tap(hud, prect.position + prect.size * 0.5)
		check(hud._panel == key, "%s tap inside %s does not close" % [tag, key])
		hud._close_button.pressed.emit()
		await _wait_panel_closed(hud)
		check(hud._panel == "" and not hud._close_button.visible, "%s ✕ closes %s" % [tag, key])
		hud.toggle_panel(key)
		_tap(hud, Vector2(2, 2))
		await _wait_panel_closed(hud)
		check(hud._panel == "", "%s tap-outside closes %s" % [tag, key])

	hud.open_menu()
	hud._fn_buttons[0].pressed.emit()
	check(hud._panel == "bag", "%s menu 背包 opens bag" % tag)
	hud.open_menu()
	hud._fn_buttons[1].pressed.emit()
	check(hud._panel == "equip", "%s menu 装备 opens equipment" % tag)
	hud.close_panel()
	await _wait_panel_closed(hud)
	hud._portrait_button.pressed.emit()
	check(hud._panel == "equip", "%s portrait still opens equipment" % tag)

	hud.show_npc_dialog(9201, "武器商人安菲")
	check(hud._panel == "npc" and hud._close_button.visible, "%s NPC dialog has ✕" % tag)
	hud._close_button.pressed.emit()
	await _wait_panel_closed(hud)
	check(hud._panel == "", "%s NPC ✕ closes" % tag)
	hud.show_npc_dialog(9201, "武器商人安菲")
	_tap(hud, Vector2(2, 2))
	await _wait_panel_closed(hud)
	check(hud._panel == "", "%s NPC tap-outside closes" % tag)
	hud.close_panel()
	await _wait_panel_closed(hud)

	# U1: panel chrome must not cover open panels; top-right click must not toggle AFK.
	for key in ["bag", "equip", "menu", "npc"]:
		if key == "npc":
			hud.show_npc_dialog(9201, "武器商人安菲")
		else:
			hud.open_panel(key)
		check(hud._panel == key, "%s U1 %s open for chrome checks" % [tag, key])
		_assert_chrome_clear_of_panel(hud, tag, key)
		await _assert_top_right_does_not_toggle_afk(hud, tag, key)
		hud.close_panel()
		await _wait_panel_closed(hud)

	_assert_u3_debug_labels(hud, tag)
	await _assert_u4_panel_shade(hud, tag)
	_assert_u5_safe_area(hud, null, tag)
	_assert_u6_font_scale(hud, tag)
	_assert_u7_theme_colors(tag)
	await _assert_u8_empty_skill_slots(hud, tag)
	_assert_u10_equip_copy(hud, tag)
	await _assert_u11_panel_anim(hud, tag)
	await _assert_u12_skill_cooldown(hud, tag)
	await _assert_u13_item_quality(hud, tag)

func _redraw_skills(hud) -> void:
	hud._layout_touch_ui()
	hud._static_key = []
	# Only the Control's draw signal may paint. Inspect flags after that frame.
	hud._static_skills.queue_redraw()
	await RenderingServer.frame_post_draw

func _assert_u8_empty_skill_slots(hud, tag: String) -> void:
	var app := root.get_node("GameApp")
	var prev_class: int = app.my_class
	hud.close_panel()
	# Dark Knight / swordsman: 2 skills → slots 3/4 hidden and undrawn.
	app.my_class = 1
	await _redraw_skills(hud)
	for index in range(4):
		var filled: bool = ServerRules.slot_skill_id(1, index + 1) != 0
		check(hud._skill_slot_filled(index) == filled, "%s U8 DK slot %d filled flag" % [tag, index + 1])
		check(hud._skill_buttons[index].visible == filled, "%s U8 DK slot %d button visible==%s" % [tag, index + 1, str(filled)])
		check(hud._skill_buttons[index].disabled == (not filled), "%s U8 DK slot %d disabled" % [tag, index + 1])
		check(hud._drawn_skill_slots[index] == filled, "%s U8 DK slot %d _draw circle==%s" % [tag, index + 1, str(filled)])
	check(hud._skill_buttons[0].visible and hud._skill_buttons[1].visible, "%s U8 DK keeps 2 skill buttons" % tag)
	check(not hud._skill_buttons[2].visible and not hud._skill_buttons[3].visible, "%s U8 DK hides 2 empty skill buttons" % tag)
	check(hud._attack_button.visible and hud._dash_button.visible, "%s U8 DK attack+dash stay" % tag)
	check(hud._skill_buttons[4].visible and hud._skill_buttons[5].visible, "%s U8 DK potions stay" % tag)
	# Packed fan: filled slots occupy leading offsets (no hole).
	var atk: Vector2 = hud._attack_center()
	check(hud._skill_buttons[0].position == atk + hud.SKILL_OFFSETS[0] - Vector2(hud.SKILL_R, hud.SKILL_R), "%s U8 DK skill1 packed to offset 0" % tag)
	check(hud._skill_buttons[1].position == atk + hud.SKILL_OFFSETS[1] - Vector2(hud.SKILL_R, hud.SKILL_R), "%s U8 DK skill2 packed to offset 1" % tag)
	# Wizard / Elf: 3 skills → only slot 4 hidden.
	for class_id in [2, 3]:
		var cls_name := "wizard" if class_id == 2 else "elf"
		app.my_class = class_id
		await _redraw_skills(hud)
		var hidden := 0
		for index in range(4):
			var filled2: bool = ServerRules.slot_skill_id(class_id, index + 1) != 0
			check(hud._skill_buttons[index].visible == filled2, "%s U8 %s slot %d visible==%s" % [tag, cls_name, index + 1, str(filled2)])
			check(hud._drawn_skill_slots[index] == filled2, "%s U8 %s slot %d _draw circle==%s" % [tag, cls_name, index + 1, str(filled2)])
			if not filled2:
				hidden += 1
		check(hidden == 1, "%s U8 %s hides exactly 1 empty slot" % [tag, cls_name])
	app.my_class = prev_class
	await _redraw_skills(hud)

func _assert_u10_equip_copy(hud, tag: String) -> void:
	var app := root.get_node("GameApp")
	var prev_offline: bool = app.offline
	var prev_attrs: Dictionary = app.latest_attrs.duplicate(true)
	var prev_debug: Variant = hud._debug_build_override
	var labels := ["武器", "头盔", "铠甲", "护腿", "手套", "靴子", "翅膀"]
	# Online: no offline/waiting/空 copy; empty slots show part names.
	app.offline = false
	app.latest_attrs = {"level": 17, "atk": 10, "def": 5, "matk": 2, "hp": 100, "maxHp": 200, "mp": 40, "maxMp": 50}
	hud._debug_build_override = false
	hud.open_equip()
	hud._refresh_inventory()
	hud.item_detail.layout()
	var stats_online: String = hud.item_detail.stat_text()
	check(not stats_online.contains("离线"), "%s U10 online stats have no 离线" % tag)
	check(not stats_online.contains("等待服务器同步"), "%s U10 online stats have no 等待服务器同步" % tag)
	check(not stats_online.contains("空"), "%s U10 online stats have no 空" % tag)
	check(stats_online.contains("实时属性"), "%s U10 online shows live attrs" % tag)
	for i in range(7):
		var b: Button = hud._item_buttons[80 + i]
		var item: Dictionary = app.inventory.equip.get(hud.EQUIP_KEYS[i], {})
		if item.is_empty():
			check(b.text == labels[i], "%s U10 empty slot %s shows part name" % [tag, labels[i]])
			check(not b.text.contains("空"), "%s U10 empty slot %s has no 空" % [tag, labels[i]])
		else:
			check(not b.text.contains("空"), "%s U10 filled slot %s has no 空" % [tag, labels[i]])
	# Offline + debug: tip still appears when attrs cleared.
	app.offline = true
	app.latest_attrs.clear()
	hud._debug_build_override = true
	hud.item_detail.layout()
	var stats_off: String = hud.item_detail.stat_text()
	check(stats_off.contains("离线"), "%s U10 offline+debug shows 离线 tip" % tag)
	check(stats_off.contains("等待服务器同步"), "%s U10 offline+debug shows wait tip" % tag)
	# Offline + release: tip hidden.
	hud._debug_build_override = false
	hud.item_detail.layout()
	var stats_rel: String = hud.item_detail.stat_text()
	check(not stats_rel.contains("离线"), "%s U10 offline+release hides 离线 tip" % tag)
	check(not stats_rel.contains("等待服务器同步"), "%s U10 offline+release hides wait tip" % tag)
	app.offline = prev_offline
	app.latest_attrs = prev_attrs
	hud._debug_build_override = prev_debug
	hud._refresh_inventory()
	hud.item_detail.layout()
	hud.close_panel()

func _shot_skills_closeup(hud, filename: String, label: String) -> void:
	hud.close_panel()
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var w := image.get_width()
	var h := image.get_height()
	var cw := mini(300, w)
	var ch := mini(240, h)
	var crop := image.get_region(Rect2i(w - cw, h - ch, cw, ch))
	var path := OUT.path_join(filename)
	_check_shot_save(crop, path, label)

func _shot_skills_cooldown_closeup(hud, filename: String, label: String) -> void:
	hud.close_panel()
	var prev_cd: Dictionary = hud._test_skill_cd.duplicate(true)
	var prev_mp: float = hud._mp
	var prev_max_mp: float = hud._max_mp
	# Inject mid-CD + low mana so sweep + seconds + blue border are visible.
	hud.set_vitals(1234, 3303, 0, 500, 0.62)
	hud._test_skill_cd = {
		0: {"remaining": 2.5, "total": 5.0},
		1: {"remaining": 0.5, "total": 5.0},
	}
	hud.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var w := image.get_width()
	var h := image.get_height()
	var cw := mini(300, w)
	var ch := mini(240, h)
	var crop := image.get_region(Rect2i(w - cw, h - ch, cw, ch))
	var path := OUT.path_join(filename)
	_check_shot_save(crop, path, label)
	hud._test_skill_cd = prev_cd
	hud.set_vitals(1234, 3303, prev_mp, prev_max_mp, 0.62)
	hud.queue_redraw()

func _assert_u12_skill_cooldown(hud, tag: String) -> void:
	hud.close_panel()
	await _wait_panel_closed(hud)
	var prev_cd: Dictionary = hud._test_skill_cd.duplicate(true)
	var prev_mp: float = hud._mp
	var prev_max_mp: float = hud._max_mp
	var slot := 0
	check(hud._skill_slot_filled(slot), "%s U12 slot 0 filled for CD inject" % tag)
	check(hud.format_skill_cd_text(2.5) == "3", "%s U12 format 2.5→3" % tag)
	check(hud.format_skill_cd_text(0.5) == "0.5", "%s U12 format 0.5→0.5" % tag)
	check(hud.format_skill_cd_text(1.0) == "1", "%s U12 format 1.0→1" % tag)
	check(hud.format_skill_cd_text(3.2) == "4", "%s U12 format 3.2→4" % tag)
	check(hud.format_skill_cd_text(0.0) == "", "%s U12 format 0→empty" % tag)
	hud._test_skill_cd = {slot: {"remaining": 2.5, "total": 5.0}}
	check(hud.skill_cd_text(slot) == "3", "%s U12 inject 2.5→skill_cd_text 3" % tag)
	hud._test_skill_cd = {slot: {"remaining": 0.5, "total": 5.0}}
	check(hud.skill_cd_text(slot) == "0.5", "%s U12 inject 0.5→skill_cd_text 0.5" % tag)
	hud._test_skill_cd = {slot: {"remaining": 1.0, "total": 5.0}}
	check(hud.skill_cd_text(slot) == "1", "%s U12 inject 1.0→skill_cd_text 1" % tag)
	# DK 烈火剑法 mp=10：蓝不够时 skill_shows_low_mana 为真。
	hud._test_skill_cd.clear()
	hud.set_vitals(1234, 3303, 0, 500, 0.62)
	check(hud.skill_shows_low_mana(0), "%s U12 low mana on slot 0" % tag)
	check(hud.skill_shows_low_mana(1), "%s U12 low mana on slot 1" % tag)
	hud.set_vitals(1234, 3303, 440, 500, 0.62)
	check(not hud.skill_shows_low_mana(0), "%s U12 enough mana clears low-mana" % tag)
	hud._test_skill_cd = prev_cd
	hud.set_vitals(1234, 3303, prev_mp, prev_max_mp, 0.62)
	hud.queue_redraw()

func _assert_u13_item_quality(hud, tag: String) -> void:
	# Theme helpers: common white / +7+ blue / excellent green / empty gold-dim.
	check(MuTheme.item_quality_kind({}) == "empty", "%s U13 empty->empty" % tag)
	check(MuTheme.item_quality_kind({"tplId": 101, "count": 5}) == "common", "%s U13 plain->common" % tag)
	check(MuTheme.item_quality_kind({"tplId": 1, "lvl": 6}) == "common", "%s U13 +6->common" % tag)
	check(MuTheme.item_quality_kind({"tplId": 1, "lvl": 7}) == "enhanced", "%s U13 +7->enhanced" % tag)
	check(MuTheme.item_quality_kind({"tplId": 1, "lvl": 9}) == "enhanced", "%s U13 +9->enhanced" % tag)
	check(MuTheme.item_quality_kind({"tplId": 2, "lvl": 3, "exc": ["atk_rate"]}) == "excellent", "%s U13 +3 exc->excellent" % tag)
	check(MuTheme.item_quality_kind({"tplId": 2, "lvl": 9, "exc": ["atk_rate"]}) == "excellent", "%s U13 +9 exc still excellent" % tag)
	check(MuTheme.slot_border_color("common") == MuTheme.ITEM_BORDER_NORMAL, "%s U13 common border white" % tag)
	check(MuTheme.slot_border_color("enhanced") == MuTheme.ITEM_BORDER_ENHANCED, "%s U13 enhanced border blue" % tag)
	check(MuTheme.slot_border_color("excellent") == MuTheme.EXCELLENT, "%s U13 excellent border green" % tag)
	check(MuTheme.slot_border_color("empty") == MuTheme.GOLD_DIM, "%s U13 empty border gold-dim" % tag)
	var app := root.get_node("GameApp")
	var bag0: Dictionary = app.inventory.bag.get(0, {})
	var bag3: Dictionary = app.inventory.bag.get(3, {})
	check(MuTheme.item_quality_kind(bag0) == "common", "%s U13 seed slot0 common" % tag)
	check(MuTheme.item_quality_kind(bag3) == "excellent", "%s U13 seed slot3 excellent" % tag)
	hud.open_bag()
	await _wait_sec(0.2)
	hud._refresh_inventory()
	await process_frame
	var b0: Button = hud._item_buttons[0]
	var b3: Button = hud._item_buttons[3]
	var count0 := b0.get_node_or_null("Count") as Label
	var enhance0 := b0.get_node_or_null("Enhance") as Label
	var count3 := b3.get_node_or_null("Count") as Label
	var enhance3 := b3.get_node_or_null("Enhance") as Label
	check(count0 != null and count0.visible and count0.text == "×5", "%s U13 slot0 Count x5" % tag)
	check(enhance0 != null and not enhance0.visible, "%s U13 slot0 Enhance hidden" % tag)
	check(count3 != null and count3.visible and count3.text == "×1", "%s U13 slot3 Count x1" % tag)
	check(enhance3 != null and enhance3.visible and enhance3.text == "+3", "%s U13 slot3 Enhance +3" % tag)
	hud.close_panel()
	await _wait_panel_closed(hud)

func _shot_bag_slots_closeup(hud, filename: String, label: String) -> void:
	if hud._panel != "bag":
		hud.open_bag()
		await _wait_sec(0.2)
	else:
		await _wait_sec(0.05)
	hud._refresh_inventory()
	hud.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var panel: Rect2 = hud._panel_rect(hud._vp())
	var slot0: Rect2 = hud._bag_rect(panel, 0)
	var slot3: Rect2 = hud._bag_rect(panel, 3)
	var pad := 12.0
	var x0 := maxi(0, int(slot0.position.x - pad))
	var y0 := maxi(0, int(slot0.position.y - pad))
	var x1 := mini(image.get_width(), int(maxf(slot0.end.x, slot3.end.x) + pad))
	var y1 := mini(image.get_height(), int(slot0.end.y + pad + slot0.size.y))
	var crop := image.get_region(Rect2i(x0, y0, maxi(1, x1 - x0), maxi(1, y1 - y0)))
	var path := OUT.path_join(filename)
	_check_shot_save(crop, path, label)

func _assert_u3_debug_labels(hud, tag: String) -> void:
	var app := root.get_node("GameApp")
	hud.close_panel()

	for debug in [false, true]:
		hud._debug_build_override = debug
		for enabled in [false, true]:
			app.show_fps = enabled
			hud._sync_panel_chrome_visibility()
			check(hud.get_node_or_null("RendererLabel") == null, "%s no renderer label" % tag)
			check(hud._fps_label.visible == enabled and hud._ping_label.visible == enabled,
				"%s diagnostics follow show_fps=%s, debug=%s" % [tag, enabled, debug])

	# Leave HUD in formal/release mode so vitals screenshots hide debug labels.
	hud._debug_build_override = false
	app.show_fps = false
	hud._sync_panel_chrome_visibility()

func _assert_tip_for_all_panels(hud, world, tag: String) -> void:
	var tip: Label = world.tip if world != null else null
	check(tip != null, "%s U2 Tip node present" % tag)
	if tip == null:
		return
	for key in ["bag", "equip", "menu", "npc"]:
		if key == "npc":
			hud.show_npc_dialog(9201, "武器商人安菲")
		else:
			hud.open_panel(key)
		check(hud._panel == key, "%s U2 %s open for Tip checks" % [tag, key])
		_assert_tip_clear_of_panel(hud, world, tip, tag, key)
		hud.close_panel()
		await _wait_panel_closed(hud)
		if world.has_method("sync_tip_visibility"):
			world.sync_tip_visibility()

func _assert_tip_clear_of_panel(hud, world, tip: Label, tag: String, panel_key: String) -> void:
	# Force the tip into the "should show" state so panel-open must actively hide it.
	if world != null and world.has_method("show_tip"):
		world.show_tip("点地面移动 · 点怪物攻击 · 点NPC对话")
	elif tip != null:
		tip.text = "点地面移动 · 点怪物攻击 · 点NPC对话"
		tip.visible = true
	if world != null and world.has_method("sync_tip_visibility"):
		world.sync_tip_visibility()
	var prect: Rect2 = hud._panel_rect(hud._vp())
	var panel_global := Rect2(hud.global_position + prect.position, prect.size)
	var tip_global := tip.get_global_rect()
	var clear: bool = (not tip.visible) or (not tip_global.intersects(panel_global))
	check(clear, "%s U2 %s Tip hidden or clear of panel" % [tag, panel_key])
	check(not tip.visible, "%s U2 %s Tip not visible while panel open" % [tag, panel_key])

func _tap(hud, pos: Vector2) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = pos
	hud._shield_panel.gui_input.emit(ev)

## X1: the three removed top-right toggles must be reachable from 设置 → 操作.
func _assert_x1_toggles_in_settings(hud, tag: String) -> void:
	for prop in ["_auto_pickup_button", "_attack_priority_button", "_target_rule_button"]:
		check(hud.get(prop) == null, "%s X1 %s removed from HUD" % [tag, prop])
	var ui = hud.open_settings()
	await process_frame
	for key in ["auto_pickup", "attack_priority", "target_rule"]:
		var ctrl: Control = ui.controls.get(key)
		check(ctrl != null and ui.pages[0].is_ancestor_of(ctrl) and ctrl.is_visible_in_tree(), "%s X1 settings 操作 has %s" % [tag, key])
	ui.close()
	await process_frame

func _chrome_controls(hud) -> Array:
	var controls: Array = [
		hud._fps_label,
		hud._ping_label,
		hud._auto_battle_button,
		hud._menu_button,
		hud._camera_height_button,
	]
	if hud._skill_buttons.size() >= 6:
		controls.append(hud._skill_buttons[4])
		controls.append(hud._skill_buttons[5])
	return controls

func _control_rect(ctrl: Control) -> Rect2:
	return Rect2(ctrl.position, ctrl.size)

func _assert_chrome_clear_of_panel(hud, tag: String, panel_key: String) -> void:
	var prect: Rect2 = hud._panel_rect(hud._vp())
	for ctrl in _chrome_controls(hud):
		if ctrl == null:
			continue
		var name := str(ctrl.name)
		var clear: bool = (not ctrl.visible) or (not _control_rect(ctrl).intersects(prect))
		check(clear, "%s U1 %s chrome %s hidden or clear of panel" % [tag, panel_key, name])

func _fake_left_notch_safe_area(inset: int = 44) -> Rect2i:
	var win_pos := DisplayServer.window_get_position()
	var win_size := root.size
	return Rect2i(win_pos.x + inset, win_pos.y, max(1, win_size.x - inset), win_size.y)

func _assert_u5_safe_area(hud, stick, tag: String) -> void:
	check(hud.has_method("_display_safe_area"), "%s U5 HUD _display_safe_area exists" % tag)
	check(hud.has_method("_safe_rect"), "%s U5 HUD _safe_rect exists" % tag)
	var prev_override = hud._safe_area_override
	var prev_vp: Vector2 = hud._test_vp
	# 1:1 window↔viewport so a 44px screen inset stays 44px in layout space.
	hud._test_vp = Vector2.ZERO
	var fake := _fake_left_notch_safe_area(44)
	hud._safe_area_override = fake
	hud._layout_touch_ui()
	var portrait_x: float = hud._portrait_button.position.x if hud._portrait_button else -1.0
	var vitals_x: float = hud._vitals_block_rect(hud._vp()).position.x
	check(portrait_x >= 44.0 - 0.01, "%s U5 portrait.x >= 44 (got %.1f)" % [tag, portrait_x])
	check(vitals_x >= 44.0 - 0.01, "%s U5 vitals.x >= 44 (got %.1f)" % [tag, vitals_x])
	check(hud._hp_bar_rect(hud._vp()).position.x >= 44.0 - 0.01, "%s U5 HP bar.x >= 44" % tag)
	if stick != null:
		check(stick.has_method("_display_safe_area"), "%s U5 stick _display_safe_area exists" % tag)
		var stick_prev = stick._safe_area_override
		stick._safe_area_override = fake
		stick._layout_to_safe_area()
		check(stick.position.x >= 44.0 - 0.01, "%s U5 stick.x >= 44 (got %.1f)" % [tag, stick.position.x])
		stick._safe_area_override = stick_prev
		stick._layout_to_safe_area()
	else:
		check(true, "%s U5 stick skipped (no VirtualStick in this harness)" % tag)
	hud._safe_area_override = prev_override
	hud._test_vp = prev_vp
	hud._layout_touch_ui()

func _shot_u5_notch(hud, stick, vitals_file: String, stick_file: String) -> void:
	var fake := _fake_left_notch_safe_area(44)
	hud.close_panel()
	hud._safe_area_override = fake
	hud._test_vp = Vector2.ZERO
	hud._layout_touch_ui()
	if stick != null:
		stick._safe_area_override = fake
		stick._layout_to_safe_area()
	await process_frame
	await RenderingServer.frame_post_draw
	var vitals_path := OUT.path_join(vitals_file)
	_check_shot_save(root.get_texture().get_image(), vitals_path, "U5 notch vitals")
	var stick_path := OUT.path_join(stick_file)
	_check_shot_save(root.get_texture().get_image(), stick_path, "U5 notch stick")
	hud._safe_area_override = null
	if stick != null:
		stick._safe_area_override = null
		stick._layout_to_safe_area()
	hud._layout_touch_ui()

func _assert_u7_theme_colors(tag: String) -> void:
	check(MuTheme.TEXT_GOLD == Color(1.0, 0.86, 0.32), "%s U7 TEXT_GOLD canonical" % tag)
	check(is_equal_approx(MuTheme.PANEL_SHADE.a, 0.55), "%s U7 PANEL_SHADE alpha" % tag)
	check(MuTheme.LOGIN_BG.a == 1.0, "%s U7 LOGIN_BG opaque" % tag)
	var shop = load("res://scripts/ui/shop_ui.gd").new()
	root.add_child(shop)
	shop.open_shop(1)
	check(shop.visible, "%s U7 shop opens after theme unify" % tag)
	var found_shade := false
	for child in shop.get_children():
		if child is ColorRect:
			found_shade = true
			check(child.color == MuTheme.PANEL_SHADE, "%s U7 shop shade uses PANEL_SHADE" % tag)
			break
	check(found_shade, "%s U7 shop has shade ColorRect" % tag)
	shop.queue_free()

func _assert_u6_font_scale(hud, tag: String) -> void:
	check(MuTheme.FS_TINY == 12, "%s U6 FS_TINY is 12" % tag)
	check(MuTheme.FS_SMALL == 14, "%s U6 FS_SMALL is 14" % tag)
	check(MuTheme.FS_BODY == 16, "%s U6 FS_BODY is 16" % tag)
	check(MuTheme.FS_H2 == 20, "%s U6 FS_H2 is 20" % tag)
	check(MuTheme.FS_H1 == 28, "%s U6 FS_H1 is 28" % tag)
	check(MuTheme.FS_TINY < MuTheme.FS_SMALL, "%s U6 TINY < SMALL" % tag)
	check(hud.theme != null, "%s U6 HUD has Theme" % tag)
	check(hud.theme.default_font_size == MuTheme.FS_BODY, "%s U6 HUD theme default_font_size == FS_BODY" % tag)
	var bag_btn: Button = hud._item_buttons[0] if hud._item_buttons.size() > 0 else null
	if bag_btn:
		var bag_fs: int = bag_btn.get_theme_font_size("font_size")
		check(bag_fs >= MuTheme.FS_SMALL, "%s U6 bag item button font ≥ FS_SMALL (%d)" % [tag, bag_fs])

func _assert_u4_panel_shade(hud, tag: String) -> void:
	var vp: Vector2 = hud._vp()
	var vitals: Rect2 = hud._vitals_block_rect(vp)
	var shade: ColorRect = hud._shield_panel
	check(shade != null and shade is ColorRect, "%s U4 shield is ColorRect shade" % tag)
	check(MuTheme.PANEL_SHADE.a > 0.0, "%s U4 PANEL_SHADE has alpha" % tag)
	for key in ["bag", "equip", "menu", "npc"]:
		if key == "npc":
			hud.show_npc_dialog(9201, "武器商人安菲")
		else:
			hud.open_panel(key)
		check(hud._panel == key, "%s U4 %s open for shade checks" % [tag, key])
		check(shade.visible, "%s U4 %s shade visible while panel open" % [tag, key])
		check(shade.color.a >= MuTheme.PANEL_SHADE.a - 0.001, "%s U4 %s shade alpha" % [tag, key])
		var shade_rect := Rect2(shade.position, shade.size)
		check(shade_rect.encloses(vitals) or shade_rect.intersects(vitals), "%s U4 %s shade covers vitals" % [tag, key])
		var prect: Rect2 = hud._panel_rect(vp)
		var expect_w := minf(460.0, vp.x - 24.0)
		if key == "menu":
			expect_w = minf(376.0, vp.x - 24.0) # V11 framed menu.
		check(is_equal_approx(prect.size.x, expect_w), "%s U4 %s panel width unchanged (%.1f)" % [tag, key, prect.size.x])
		var panel_z: int = hud._panel_host.z_index if hud._panel_host else hud._panel_layer.z_index
		check(hud._panel_layer != null and panel_z >= shade.z_index, "%s U4 %s panel layer above shade" % [tag, key])
		hud.close_panel()
		await _wait_panel_closed(hud)
		check(not shade.visible, "%s U4 %s shade hidden after close" % [tag, key])
	hud.close_panel()
	await _wait_panel_closed(hud)
	check(not shade.visible, "%s U4 shade hidden with no panel" % tag)

func _assert_top_right_does_not_toggle_afk(hud, tag: String, panel_key: String) -> void:
	var world = hud.get_tree().get_first_node_in_group("movement_authority")
	var before := false
	if world != null and is_instance_valid(world) and world.get("_adventure") != null:
		before = bool(world._adventure.enabled)
	var afk_text_before: String = hud._auto_battle_button.text if hud._auto_battle_button else ""
	check(hud._auto_battle_button == null or not hud._auto_battle_button.visible, "%s U1 %s AFK control hidden while panel open" % [tag, panel_key])
	# Click where the AFK button sits (top-right). Fullscreen mask must eat it; AFK must not flip.
	var target := Vector2(20, 20)
	if hud._auto_battle_button:
		var r := _control_rect(hud._auto_battle_button)
		if r.size.x > 0.0 and r.size.y > 0.0:
			target = r.position + r.size * 0.5
	_tap(hud, target)
	var after := before
	if world != null and is_instance_valid(world) and world.get("_adventure") != null:
		after = bool(world._adventure.enabled)
	check(after == before, "%s U1 %s top-right click does not toggle AFK" % [tag, panel_key])
	check(hud._auto_battle_button == null or hud._auto_battle_button.text == afk_text_before, "%s U1 %s AFK label unchanged after top-right click" % [tag, panel_key])
	# Re-open if shield tap-outside closed the panel (AFK rect is often outside the panel).
	if hud._panel == "" or hud._panel_closing:
		await _wait_panel_closed(hud)
		if panel_key == "npc":
			hud.show_npc_dialog(9201, "武器商人安菲")
		else:
			hud.open_panel(panel_key)

func _assert_u11_panel_anim(hud, tag: String) -> void:
	check(hud._panel_host != null, "%s U11 panel host exists" % tag)
	hud.close_panel()
	await _wait_panel_closed(hud)
	hud.open_panel("bag")
	check(hud._panel == "bag", "%s U11 bag opens" % tag)
	await _wait_sec(0.2)
	check(hud._panel_host.modulate.a == 1.0, "%s U11 modulate.a == 1 after 0.2s (got %.4f)" % [tag, hud._panel_host.modulate.a])
	check(hud._panel_host.scale.is_equal_approx(Vector2.ONE), "%s U11 scale == 1 after open" % tag)
	# Close then reopen race: reopen must win and finish at full opacity.
	hud.close_panel()
	hud.open_panel("bag")
	check(hud._panel == "bag" and not hud._panel_closing, "%s U11 close/reopen race keeps bag open" % tag)
	await _wait_sec(0.2)
	check(hud._panel_host.modulate.a == 1.0, "%s U11 reopen modulate.a == 1" % tag)
	hud.close_panel()
	await _wait_panel_closed(hud)
	check(hud._panel == "", "%s U11 closed after anim" % tag)
	check(hud._panel_host.modulate.a == 1.0, "%s U11 host alpha reset after close" % tag)
	var btn: Button = hud._menu_button
	check(btn != null, "%s U11 menu button present" % tag)
	if btn:
		btn.button_down.emit()
		check(btn.scale.is_equal_approx(Vector2(0.94, 0.94)), "%s U11 button_down scale 0.94" % tag)
		btn.button_up.emit()
		await _wait_sec(0.12)
		var settle := 0
		while settle < 12 and not btn.scale.is_equal_approx(Vector2.ONE):
			await process_frame
			settle += 1
		check(btn.scale.is_equal_approx(Vector2.ONE), "%s U11 button_up rebound to 1" % tag)
	hud.open_panel("bag")
	await _wait_sec(0.2)
	check(hud._shield_panel.visible, "%s U11 shield visible while open" % tag)
	check(hud._panel_host.z_index >= hud._shield_panel.z_index, "%s U11 host above shield" % tag)
	hud.close_panel()
	await _wait_panel_closed(hud)

func _shot(hud, panel: String, filename: String, label: String) -> void:
	if panel == "":
		hud.close_panel()
		await _wait_panel_closed(hud)
	elif panel == "npc":
		hud.show_npc_dialog(9201, "武器商人安菲")
		await _wait_sec(0.2)
	elif hud._panel != panel:
		hud.toggle_panel(panel)
		await _wait_sec(0.2)
	else:
		await _wait_sec(0.05)
	await process_frame
	await RenderingServer.frame_post_draw
	var path := OUT.path_join(filename)
	_check_shot_save(root.get_texture().get_image(), path, label)
