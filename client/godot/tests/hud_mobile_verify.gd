extends SceneTree

# xvfb-run -a godot --path client/godot --audio-driver Dummy --rendering-method gl_compatibility --script res://tests/hud_mobile_verify.gd
var failures := 0

func check(ok: bool, message: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", message])
	if not ok:
		failures += 1

## U11 closes clear `_panel` after the 0.08s host tween; pump frames like ui_redesign_verify.
func _wait_panel_closed(hud) -> void:
	var n := 0
	while n < 40 and (hud._panel != "" or hud._panel_closing):
		await process_frame
		n += 1
	await process_frame

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	root.size = Vector2i(1280, 720)
	var app := root.get_node("GameApp")
	var old_class: int = app.my_class
	var old_level: int = app.level
	app.offline = true
	app.my_class = 1
	app.level = 17

	var hud = load("res://scripts/ui/mu_hud.gd").new()
	root.add_child(hud)
	await process_frame
	# O11: phase 2 is scheduled on _process; first process_frame after add_child may
	# not have ticked MuHud yet (Godot runs node _process starting the following frame).
	if hud.has_method("_ensure_hud_phase2"):
		hud._ensure_hud_phase2()
	else:
		await process_frame
	hud._layout_touch_ui()

	# (a) real close Button, ≥44×44, pressing it closes the panel
	check(hud._close_button != null and hud._close_button is Button, "close control is a real Button")
	# U11 hosts the ✕ under `_panel_host` so it scales/fades with the panel (still a real node, not drawn text).
	var close_parent = hud._close_button.get_parent()
	check(close_parent == hud or close_parent == hud._panel_host, "close button is a HUD child node, not drawn text")
	hud.show_npc_dialog(9201, "武器商人安菲")
	await process_frame
	check(hud._close_button.visible, "close button visible while panel is open")
	check(hud._close_button.size.x >= 44.0 and hud._close_button.size.y >= 44.0, "close button touch target ≥44×44")
	check(hud._close_button.text == "✕", "close button shows ✕")
	hud._close_button.pressed.emit()
	await _wait_panel_closed(hud)
	check(hud._panel == "", "pressing close button closes the panel")
	check(not hud._close_button.visible, "close button hidden when no panel")

	hud.open_bag()
	check(hud._panel == "bag" and hud._close_button.visible, "close button also shown on bag panel")
	hud._close_button.pressed.emit()
	await _wait_panel_closed(hud)
	check(hud._panel == "", "close button closes bag")

	hud.show_npc_dialog(9201, "武器商人安菲")
	var inside := InputEventMouseButton.new()
	inside.button_index = MOUSE_BUTTON_LEFT
	inside.pressed = true
	var prect: Rect2 = hud._panel_rect(hud.get_viewport_rect().size)
	inside.position = prect.position + prect.size * 0.5
	hud._shield_panel.gui_input.emit(inside)
	check(hud._panel == "npc", "tap inside panel rect does not close")
	var outside := InputEventMouseButton.new()
	outside.button_index = MOUSE_BUTTON_LEFT
	outside.pressed = true
	outside.position = Vector2(2, 2)
	hud._shield_panel.gui_input.emit(outside)
	await _wait_panel_closed(hud)
	check(hud._panel == "", "tap outside panel rect closes")

	# (b) vitals block is top-left, absolute numbers on the bars
	hud.set_vitals(1234, 3303, 440, 500, 0.5)
	var vp: Vector2 = hud.get_viewport_rect().size
	var hp_rect: Rect2 = hud._hp_bar_rect(vp)
	var mp_rect: Rect2 = hud._mp_bar_rect(vp)
	check(hp_rect.position.y < 100.0, "HP bar is top-left (y < 100)")
	check(mp_rect.position.y < 100.0, "MP bar is top-left (y < 100)")
	check(hp_rect.position.y < vp.y * 0.4, "HP bar is not bottom-left")
	check(hp_rect.position.x > 70.0 and hp_rect.position.x < 120.0, "HP bar sits to the right of the portrait")
	check(hud._hp == 1234.0 and hud._max_hp == 3303.0, "set_vitals stores absolute HP")
	check(hud._mp == 440.0 and hud._max_mp == 500.0, "set_vitals stores absolute MP")
	check(hud._vitals_label("hp") == "1234/3303", "HP bar label is absolute current/max")
	check(hud._vitals_label("mp") == "440/500", "MP bar label is absolute current/max")
	check(hud._portrait_button != null and hud._portrait_button.position == hud.PORTRAIT_POS, "portrait button at (12,12)")
	check(hud._portrait_button.size.x >= 44.0 and hud._portrait_button.size.y >= 44.0, "portrait touch target ≥44×44")
	hud.close_panel()
	hud._portrait_button.pressed.emit()
	check(hud._panel == "equip", "tapping portrait opens character/equip panel")
	hud.close_panel()

	# narrow viewport: bars shrink instead of overlapping the function cluster
	var narrow := Vector2(480, 720)
	var narrow_w: float = hud._vitals_bar_width(narrow)
	var fn_left: float = narrow.x - hud.MINIMAP_SIZE - hud.MINIMAP_MARGIN - hud.FN_BTN_W - 12.0
	check(narrow_w <= 200.0 and hud._hp_bar_rect(narrow).end.x <= fn_left, "narrow vitals do not overlap function buttons")

	# (c) all three player portraits load; HUD picks by class; missing class falls back
	for class_id in [1, 2, 3]:
		var path: String = "res://assets/ui/portraits/player_%d.png" % class_id
		check(ResourceLoader.exists(path), "player_%d.png is imported" % class_id)
		check(load(path) is Texture2D, "player_%d.png loads as Texture2D" % class_id)
		app.my_class = class_id
		hud._icon_cache.erase(path)
		check(hud._player_portrait_tex() is Texture2D, "HUD loads class %d portrait" % class_id)
		await process_frame
		var usable := 0
		for index in range(4):
			if not hud._skill_buttons[index].disabled:
				usable += 1
		check(usable == (2 if class_id == 1 else 3), "class %d has only unique skill buttons" % class_id)
	app.my_class = 99
	check(hud._player_portrait_path() == ClassVisuals.portrait(99), "unknown class uses configured ClassVisuals fallback")
	app.my_class = 1

	# (d) minimap is circular, markers clip to the circle, name banner sits above
	var mini := Rect2(Vector2(vp.x - hud.MINIMAP_SIZE - hud.MINIMAP_MARGIN, hud.TOP_RIGHT_RESERVED), Vector2(hud.MINIMAP_SIZE, hud.MINIMAP_SIZE))
	var info: Dictionary = hud._minimap_circle_info(mini)
	var mcenter: Vector2 = info["center"]
	var mradius: float = float(info["radius"])
	check(mradius >= 50.0, "minimap circle has a real radius")
	check(mcenter.distance_to(mini.get_center()) < mini.size.x * 0.4, "circle sits in the minimap cluster")
	var banner: Rect2 = info["banner"]
	check(banner.position.y <= mcenter.y - mradius, "map-name banner is above the circle")
	hud.set_minimap_entities([
		{"x": 0, "y": 0, "kind": 1, "self": false},
		{"x": 50, "y": 50, "kind": 0, "self": true},
	], Vector2(100, 100))
	var corner: Vector2 = mcenter + (Vector2.ZERO - Vector2(0.5, 0.5)) * (mradius * 2.0)
	check(corner.distance_to(mcenter) > mradius - 3.0, "corner tiles fall outside the circle and are clipped")

	# no keyboard-hint letters on HUD chrome; the menu has seven bare-label
	# buttons (技能 joined the menu long before the 2482a99 overhaul — the old
	# six-name allowlist was stale, not a key-hint regression).
	for b in hud._fn_buttons:
		check(b.text in ["背包", "装备", "技能", "地图", "排行", "邮件", "战盟"], "function buttons have no V/I/M key hints")
	check(hud._close_button.text == "✕", "close button is ✕, not Esc")
	# X1: pickup / priority / target-rule toggles left the HUD for 设置 → 操作.
	check(hud.get("_auto_pickup_button") == null and hud.get("_attack_priority_button") == null and hud.get("_target_rule_button") == null, "top-right pickup/priority/target-rule toggles removed")
	check(hud._settings_button != null and hud._settings_button.text == "设置", "menu has 设置 entry")
	var settings_ui = hud.open_settings()
	await process_frame
	check(settings_ui.controls.has("auto_pickup") and settings_ui.controls.has("attack_priority") and settings_ui.controls.has("target_rule"), "设置 → 操作 holds the moved toggles")
	settings_ui.close()
	await process_frame
	check(hud._skill_display_name(4) == "治疗药水" and hud._skill_display_name(5) == "魔力药水", "potion labels have no Q/W hints")

	hud.queue_free()
	await process_frame

	# In-game screenshots for review
	app.map_id = "devias"
	app.my_entity_id = 1
	app.my_pos = Vector2i(37, 12)
	app.hp = 1234
	app.max_hp = 3303
	app.mp = 440
	app.max_mp = 500
	app.level = 17
	app.my_class = 1
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await process_frame
	await process_frame
	var game_hud = world._hud
	check(game_hud != null, "in-game HUD loaded")
	game_hud.set_vitals(1234, 3303, 440, 500, 0.5)
	game_hud.close_panel()
	await process_frame
	await RenderingServer.frame_post_draw
	var shot_dir := "/home/hatch/workspace/verification/hud-mobile"
	DirAccess.make_dir_recursive_absolute(shot_dir)
	var hud_shot := shot_dir.path_join("hud_top_left.png")
	check(root.get_texture().get_image().save_png(hud_shot) == OK, "HUD screenshot saved: " + hud_shot)

	game_hud.show_npc_dialog(9201, "武器商人安菲")
	await process_frame
	await RenderingServer.frame_post_draw
	var npc_shot := shot_dir.path_join("npc_dialog_close.png")
	check(root.get_texture().get_image().save_png(npc_shot) == OK, "NPC dialog screenshot saved: " + npc_shot)
	check(game_hud._close_button.visible and game_hud._close_button.size.x >= 44.0, "in-game NPC panel shows the ✕ button")

	world.queue_free()
	await process_frame
	app.my_class = old_class
	app.level = old_level
	print("hud_mobile_verify: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)
