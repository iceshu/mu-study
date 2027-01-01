extends SceneTree

# X1 settings panel.
# xvfb-run -a ~/workspace/tools/godot/godot --path client/godot --audio-driver Dummy --rendering-method gl_compatibility --script res://tests/settings_verify.gd
# Covers: menu 设置 opens four tabs; every control persists to settings.cfg; a fresh
# GameApp re-read restores them; 30/60 drives Engine.max_fps; quality toggles
# shadows/SSAO/glow live; top-right chrome keeps only AFK + PK (+ menu/camera).
const OUT := "/home/hatch/workspace/verification/ux-gap/x1"

var failures := 0

func check(ok: bool, text: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", text])
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func _cfg(section: String, key: String) -> Variant:
	var config := ConfigFile.new()
	if config.load("user://settings.cfg") != OK:
		return null
	return config.get_value(section, key, null)

func _wait(sec: float) -> void:
	await create_timer(sec).timeout

func run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	var app := root.get_node("GameApp")
	var path: String = app.SETTINGS_PATH
	var existed := FileAccess.file_exists(path)
	var backup := FileAccess.get_file_as_bytes(path) if existed else PackedByteArray()
	var old_fps := Engine.max_fps
	DirAccess.remove_absolute(path)
	app.load_pickup_settings()
	app.set_auto_pickup(true)
	app.set_recycle_include_blue(false)
	app.set_attack_priority(false)
	app.set_target_lowest_hp_first(false)
	app.set_show_fps(false)
	app.set_haptics_enabled(true)
	app.set_battery_saver(false)
	app.set_rarity_markers(false)
	app.set_font_percent(100)
	app.set_max_fps(60)
	app.set_graphics_quality("high")
	app.set_music_volume(1.0)
	app.set_sfx_volume(1.0)

	check(AudioServer.get_bus_index("Music") != -1 and AudioServer.get_bus_index("SFX") != -1, "Music/SFX buses exist")

	app.offline = true
	app.map_id = "lorencia"
	app.my_entity_id = 1
	app.my_pos = Vector2i(50, 55)
	app.hp = 100
	app.max_hp = 100
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await process_frame
	await process_frame
	var hud = world._hud
	var audio = world._combat_audio
	check(audio._music.bus == "Music" and audio._voices.slash.bus == "SFX", "combat audio routes to Music/SFX buses")

	# Menu entry.
	check(hud._settings_button != null and hud._settings_button.text == "设置", "menu has 设置")
	hud.open_menu()
	await _wait(0.2)
	check(hud._settings_button.visible, "设置 visible in menu")
	var prect: Rect2 = hud._panel_rect(hud._vp())
	check(prect.encloses(Rect2(hud._settings_button.position, hud._settings_button.size)), "设置 row inside menu panel")
	hud._settings_button.pressed.emit()
	await _wait(0.2)
	var ui = hud.get_node_or_null("SettingsUI")
	check(ui != null, "设置 opens SettingsUI")
	check(hud._panel == "", "menu panel closed under settings overlay")

	# Four tabs (X11 added 挂机).
	check(ui.tab_buttons.size() == 4 and ui.tab_buttons[0].text == "操作" and ui.tab_buttons[1].text == "画面" and ui.tab_buttons[2].text == "声音" and ui.tab_buttons[3].text == "挂机", "four tabs 操作/画面/声音/挂机")
	for i in range(4):
		ui.tab_buttons[i].pressed.emit()
		var only := true
		for j in range(4):
			if ui.pages[j].visible != (i == j):
				only = false
		check(only, "tab %d shows only its page" % i)
	for key in ["auto_pickup", "attack_priority", "target_rule", "camera_height", "haptics"]:
		check(ui.controls.has(key) and ui.pages[0].is_ancestor_of(ui.controls[key]), "操作 has %s" % key)
	for key in ["show_fps", "max_fps", "quality"]:
		check(ui.controls.has(key) and ui.pages[1].is_ancestor_of(ui.controls[key]), "画面 has %s" % key)
	for key in ["music", "sfx"]:
		check(ui.controls.has(key) and ui.pages[2].is_ancestor_of(ui.controls[key]), "声音 has %s" % key)
	for key in ["auto_radius", "auto_hp_pct", "auto_mp_pct", "auto_use_skills"]:
		check(ui.controls.has(key) and ui.pages[3].is_ancestor_of(ui.controls[key]), "挂机 has %s" % key)
	check(ui.close_button.text == "✕" and ui.close_button.custom_minimum_size.y >= 44, "real ✕ close button ≥44")

	# 操作 page: each control persists.
	ui.show_tab(0)
	ui.controls["recycle_include_blue"].button_pressed = true
	check(app.recycle_include_blue and _cfg("gameplay", "recycle_include_blue") == true, "recycle blue opt-in saved")
	ui.controls["auto_pickup"].button_pressed = false
	check(not app.auto_pickup_enabled and _cfg("gameplay", "auto_pickup") == false, "auto_pickup OFF saved")
	ui.press_choice("attack_priority", 1)
	check(app.attack_players_first and _cfg("gameplay", "attack_players_first") == true, "玩家优先 saved")
	ui.press_choice("target_rule", 1)
	check(app.target_lowest_hp_first and _cfg("gameplay", "target_lowest_hp_first") == true, "血量最低 saved")
	ui.press_choice("camera_height", 2)
	check(world.camera_rig.height_preset_index == 2 and _cfg("camera", "height_preset") == 2, "镜头高度 远 saved + applied")
	ui.controls["haptics"].button_pressed = false
	check(not app.haptics_enabled and _cfg("audio", "haptics") == false, "haptics OFF saved")
	check(not world._feel().haptics_enabled, "GameFeel haptics follows setting")

	# 画面 page.
	ui.show_tab(1)
	ui.controls["show_fps"].button_pressed = true
	check(app.show_fps and _cfg("gameplay", "show_fps") == true, "show_fps ON saved")
	ui.press_choice("max_fps", 0)
	check(Engine.max_fps == 30 and _cfg("graphics", "max_fps") == 30, "帧率 30 → Engine.max_fps 30")
	ui.press_choice("max_fps", 1)
	check(Engine.max_fps == 60 and _cfg("graphics", "max_fps") == 60, "帧率 60 → Engine.max_fps 60")
	ui.press_choice("max_fps", 0)
	var env: Environment = (world.get_node("WorldEnvironment") as WorldEnvironment).environment
	ui.press_choice("quality", 0)
	check(not world.sun.shadow_enabled and not env.ssao_enabled and not env.glow_enabled, "画质 低: shadows/SSAO/glow off immediately")
	check(_cfg("graphics", "quality") == "low", "quality low saved")
	ui.press_choice("quality", 1)
	var renderer: String = world._renderer()
	var supports_glow := renderer in ["forward_plus", "mobile"]
	check(world.sun.shadow_enabled and not env.ssao_enabled and env.glow_enabled == supports_glow, "画质 中: shadows and supported glow")
	ui.press_choice("quality", 2)
	check(world.sun.shadow_enabled and env.ssao_enabled == (renderer == "forward_plus") and env.glow_enabled == supports_glow, "画质 高: all supported effects on")
	ui.press_choice("quality", 1)

	ui.press_choice("max_fps", 1)
	ui.controls.battery_saver.button_pressed = true
	check(not world.sun.shadow_enabled and Engine.max_fps == 30 and _cfg("graphics", "battery_saver") == true, "saver overrides shadows and frame cap")
	check(app.graphics_quality == "medium" and app.max_fps == 60, "saver preserves manual choices")
	ui.controls.battery_saver.button_pressed = false
	check(world.sun.shadow_enabled and Engine.max_fps == 60, "manual performance restored")
	ui.press_choice("max_fps", 0)
	ui.press_choice("font_percent", 2)
	check(ui.theme.default_font_size == 21 and app.reading_size(14) == 18, "large reading text applies immediately")
	var cell := Button.new()
	var drop = load("res://scripts/game/loot_marker.gd").new(0, 1, 7, false, false)
	var normal_width: float = drop.text_width
	ui.controls.rarity_markers.button_pressed = true
	check(drop.text_width > normal_width and drop.label.text.begins_with("[魔]"), "live loot caption remeasured")
	for sample in [[{"lvl": 0}, "普"], [{"lvl": 7}, "强"], [{"exc": [1]}, "卓"]]:
		hud._bag_panel._quality_badge(cell, sample[0])
		check(cell.get_node("Quality").text == sample[1], "quality glyph " + sample[1])
	cell.free()
	drop.free()
	# 声音 page.
	ui.show_tab(2)
	ui.controls["music"].value = 40
	var music_db := AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Music"))
	check(is_equal_approx(app.music_volume, 0.4) and is_equal_approx(float(_cfg("audio", "music")), 0.4), "music 40% saved")
	check(absf(music_db - linear_to_db(0.4)) < 0.01, "Music bus volume_db = %.2f" % music_db)
	ui.controls["sfx"].value = 0
	var sfx_idx := AudioServer.get_bus_index("SFX")
	check(is_equal_approx(float(_cfg("audio", "sfx")), 0.0) and AudioServer.is_bus_mute(sfx_idx), "sfx 0% saved and muted")
	ui.controls["sfx"].value = 70

	# Screenshots: four tabs at two resolutions, then top-right chrome.
	for res in [Vector2i(1280, 720), Vector2i(844, 390)]:
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
		root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
		root.size = res
		hud._test_vp = Vector2.ZERO
		await process_frame
		await process_frame
		hud._layout_touch_ui()
		ui._fit()
		var tag := "%dx%d" % [res.x, res.y]
		check(Rect2(Vector2.ZERO, Vector2(res)).encloses(Rect2(ui.panel.position, ui.panel.size)), "%s settings panel inside viewport" % tag)
		for i in range(4):
			ui.show_tab(i)
			await _wait(0.15)
			await RenderingServer.frame_post_draw
			var bounds: Rect2 = ui.panel.get_global_rect()
			check(not bounds.intersects(hud._skill_cluster_rect(Vector2(res))), "%s tab %d clear of skill pad" % [tag, i])
			var targets: Array[Node] = ui.panel.find_children("*", "BaseButton", true, false)
			targets.append_array(ui.panel.find_children("*", "HSlider", true, false))
			for target in targets:
				if target.is_visible_in_tree():
					check(target.size.x >= 44 and target.size.y >= 44, "%s tab %d %s touch target ≥44" % [tag, i, target.name])
			var f := OUT.path_join("settings_%s_%s.png" % [["control", "graphics", "audio", "auto"][i], tag])
			check(root.get_texture().get_image().save_png(f) == OK, "screenshot " + f)
		ui.show_tab(0)

	# Tap outside closes (U1 rule), and tap inside does not.
	var inside := InputEventMouseButton.new()
	inside.button_index = MOUSE_BUTTON_LEFT
	inside.pressed = true
	ui.panel.gui_input.emit(inside)
	check(is_instance_valid(ui) and not ui.is_queued_for_deletion(), "tap inside panel keeps settings open")
	var outside := InputEventMouseButton.new()
	outside.button_index = MOUSE_BUTTON_LEFT
	outside.pressed = true
	outside.position = Vector2(2, 2)
	ui.shade.gui_input.emit(outside)
	check(ui.is_queued_for_deletion(), "tap outside closes settings")
	await process_frame
	ui = hud.open_settings()
	await process_frame
	ui.close_button.pressed.emit()
	check(ui.is_queued_for_deletion(), "✕ closes settings")
	await process_frame

	# Top-right chrome: only AFK + PK toggles remain (plus menu / camera-height buttons).
	for res in [Vector2i(1280, 720), Vector2i(844, 390)]:
		root.size = res
		await process_frame
		await process_frame
		hud._layout_touch_ui()
		var tag := "%dx%d" % [res.x, res.y]
		var toggles: Array = []
		for child in hud.get_children():
			if child is BaseButton and child.visible:
				var t := str(child.text)
				if t.begins_with("拾取") or t in ["玩家优先", "怪物优先", "最近优先", "血量最低"]:
					toggles.append(t)
		check(toggles.is_empty(), "%s no pickup/priority/target-rule buttons on HUD (%s)" % [tag, str(toggles)])
		check(hud._auto_battle_button.visible and str(hud._auto_battle_button.text).begins_with("挂机"), "%s AFK button kept" % tag)
		check(hud._top_bar.pk_button != null and hud._top_bar.pk_button.visible, "%s PK button kept" % tag)
		var afk := Rect2(hud._auto_battle_button.position, hud._auto_battle_button.size)
		var pk := Rect2(hud._top_bar.pk_button.position, hud._top_bar.pk_button.size)
		var view := Rect2(Vector2.ZERO, Vector2(res))
		var right := 0.0
		for chip in [hud._top_bar.pk_button, hud._camera_height_button, hud._auto_battle_button, hud._menu_button]:
			var rect := Rect2(chip.position, chip.size)
			check(rect.position.x >= right and rect.position.y == pk.position.y and rect.size.x >= 44 and rect.size.y >= 44,
				"%s %s aligned, separate and tappable" % [tag, chip.name])
			right = rect.end.x
		check(not hud._top_bar.pk_count_label.visible, "%s zero PK value hidden" % tag)
		check(view.encloses(afk) and view.encloses(pk) and not afk.intersects(pk), "%s AFK/PK inside viewport, no overlap" % tag)
		check(not afk.intersects(hud._menu_button_rect()) and not afk.intersects(Rect2(hud._camera_height_button.position, hud._camera_height_button.size)), "%s AFK clear of menu/camera buttons" % tag)
		check(not afk.intersects(hud._minimap_rect(Vector2(res))), "%s AFK clear of minimap" % tag)
		await _wait(0.3)
		await RenderingServer.frame_post_draw
		var f := OUT.path_join("top_right_%s.png" % tag)
		check(root.get_texture().get_image().save_png(f) == OK, "screenshot " + f)
	# AFK label still shows the real radius.
	hud._auto_battle_button.pressed.emit()
	check(hud._auto_battle_button.text == "挂机 ON · %d格" % world._adventure.radius, "AFK ON shows radius: %s" % hud._auto_battle_button.text)
	hud._auto_battle_button.pressed.emit()
	check(hud._auto_battle_button.text == "挂机 OFF", "AFK OFF")

	app.inventory.apply_sync({"slots": [
		{"slot": 0, "tplId": 1, "count": 1},
		{"slot": 1, "tplId": 2, "count": 1, "lvl": 7},
		{"slot": 2, "tplId": 14, "count": 1, "exc": [1]},
	]})
	hud.open_bag()
	for res in [Vector2i(1280, 720), Vector2i(844, 390)]:
		root.size = res
		await process_frame
		hud._refresh_inventory()
		await _wait(0.25)
		await RenderingServer.frame_post_draw
		var file_name := OUT.path_join("rarity_%dx%d.png" % [res.x, res.y])
		check(root.get_texture().get_image().save_png(file_name) == OK, "screenshot " + file_name)
	world.queue_free()
	await process_frame
	root.size = Vector2i(1280, 720)

	# Restart: a fresh GameApp re-reads settings.cfg.
	Engine.max_fps = 0
	var fresh = load("res://autoload/game_app.gd").new()
	fresh.load_pickup_settings()
	fresh.apply_runtime_settings()
	check(fresh.font_percent == 130 and fresh.rarity_markers, "restart: reading size and quality markers")
	check(not fresh.auto_pickup_enabled, "restart: auto_pickup OFF")
	check(fresh.recycle_include_blue, "restart: recycle blue opt-in")
	check(fresh.attack_players_first, "restart: 玩家优先")
	check(fresh.target_lowest_hp_first, "restart: 血量最低")
	check(not fresh.haptics_enabled, "restart: haptics OFF")
	check(fresh.show_fps, "restart: show_fps ON")
	check(fresh.max_fps == 30 and Engine.max_fps == 30, "restart: max_fps 30 applied to Engine")
	check(fresh.graphics_quality == "medium", "restart: quality 中")
	check(is_equal_approx(fresh.music_volume, 0.4) and is_equal_approx(fresh.sfx_volume, 0.7), "restart: volumes 40/70")
	# This off-tree GameApp never runs _ready() to parent its StaticGameData node.
	fresh.static_data.free()
	fresh.free()
	var rig := CameraFollow.new()
	rig._load_height_preset()
	check(rig.height_preset_index == 2, "restart: camera preset 远")
	rig.free()
	# Rebuilt world applies saved quality (medium → no SSAO).
	app.load_pickup_settings()
	var world2 = load("res://scenes/map.tscn").instantiate()
	root.add_child(world2)
	await process_frame
	var env2: Environment = (world2.get_node("WorldEnvironment") as WorldEnvironment).environment
	check(not env2.ssao_enabled and env2.glow_enabled == supports_glow and world2.sun.shadow_enabled, "restart: map applies saved quality 中")
	check(not world2._feel().haptics_enabled, "restart: GameFeel haptics OFF")
	app.set_max_fps(60)
	app.set_battery_saver(true)
	app.battery_saver = false
	app.load_pickup_settings()
	app.apply_runtime_settings()
	check(app.effective_quality() == "low" and Engine.max_fps == 30 and app.max_fps == 60, "restart: saver retains manual cap")
	world2.queue_free()
	await process_frame

	# Restore.
	if existed:
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_buffer(backup)
		file.close()
	else:
		DirAccess.remove_absolute(path)
	app.load_pickup_settings()
	app.apply_runtime_settings()
	Engine.max_fps = old_fps
	print("settings_verify: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)
