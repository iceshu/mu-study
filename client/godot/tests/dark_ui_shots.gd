extends SceneTree

## Offline town-backed visual matrix. No network, exports or production state.
var out := OS.get_environment("MU_VERIFY_OUT")

func _initialize() -> void:
	call_deferred("run")

func settle() -> void:
	for i in range(3):
		await process_frame

func shot(label: String) -> void:
	await settle()
	await RenderingServer.frame_post_draw
	var path := out.path_join(label + ".png")
	var err := root.get_texture().get_image().save_png(path)
	if err != OK:
		push_error("Screenshot failed: " + path)
		quit(1)
	print("SHOT ", path)

func run() -> void:
	if out.is_empty():
		out = OS.get_user_data_dir().path_join("dark_ui_shots")
	DirAccess.make_dir_recursive_absolute(out)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
	Engine.time_scale = 20.0
	var app := root.get_node("GameApp")
	app.offline = true
	app.map_id = "lorencia"
	app.my_entity_id = 1
	app.my_pos = Vector2i(50, 55)
	app.my_class = 1
	app.level = 17
	app.inventory.apply_sync({"slots": [
		{"slot": 0, "tplId": 101, "count": 5},
		{"slot": 3, "tplId": 2, "count": 1, "lvl": 7, "exc": ["atk_rate"]}],
		"equip": [{"slot": "weapon", "tplId": 1, "lvl": 2}], "gold": 3622})
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await settle()
	var hud = world._hud
	for vp in [Vector2i(844, 390), Vector2i(1280, 720)]:
		root.disable_3d = false
		root.size = vp
		root.content_scale_size = vp
		await settle()
		# Freeze only the expensive town layer; keep all HUD controls live.
		world.get_node("UI").hide()
		await RenderingServer.frame_post_draw
		var town := TextureRect.new()
		town.texture = ImageTexture.create_from_image(root.get_texture().get_image())
		root.add_child(town)
		root.disable_3d = true
		world.get_node("UI").show()
		var suffix := "_%dx%d" % [vp.x, vp.y]
		var character = hud.get_node("CharacterPanel")
		character.open()
		assert(character.visible)
		await shot("character" + suffix)
		character._close()
		hud.open_panel("map")
		await settle()
		hud._travel.tab.pressed.emit()
		assert(hud._travel.expanded)
		await shot("travel" + suffix)
		hud.close_panel()
		await settle()
		for key in ["equip", "bag", "npc"]:
			if key == "npc":
				hud.show_npc_dialog(9201, "武器商人安菲 · 冰风谷 · 远征军武器匠")
			else:
				hud.open_panel(key)
			await shot(key + suffix)
			var frame: Rect2 = hud._panel_rect(hud._vp())
			print("RECT ", key, suffix, " frame=", frame, " inner=", frame.grow(-28))
			if key == "npc":
				print("RECT npc scroll=", hud._npc_text_scroll.get_global_rect(), " label=", hud._npc_text_label.get_global_rect(), " actions=", hud.dialog_scroll.get_global_rect())
				assert(frame.grow(-28).encloses(hud._npc_text_scroll.get_global_rect()))
				assert(hud._npc_text_label.size.x <= hud._npc_text_scroll.size.x)
			if key in ["bag", "equip"]:
				for button in hud._item_buttons:
					if button.visible:
						assert(frame.grow(-28).encloses(button.get_global_rect()))
				print("BOUNDS ", key, suffix, " all visible item slots inside 28px inner frame")
			if key == "equip":
				assert(not app.inventory.equip.get("weapon", {}).is_empty())
				print("EQUIPPED ", app.inventory.equip)
			if key == "bag":
				hud.item_detail.show_item(3)
				await shot("item_detail" + suffix)
				print("RECT item detail=", hud.item_detail.panel.get_global_rect())
				hud.item_detail.close()
			hud.close_panel()
			await settle()
		for key in ["skills", "shop", "quest", "settings", "arena", "guild", "daily", "countseason"]:
			var script: String = "skills_panel" if key == "skills" else key + "_ui"
			var panel = load("res://scripts/ui/" + script + ".gd").new()
			hud.add_child(panel)
			await settle()
			if key == "skills":
				var title: Label = panel.find_child("SkillTitle", true, false)
				assert(title.is_visible_in_tree() and title.size.x >= title.get_minimum_size().x and title.text == "技能")
			if key == "quest":
				panel.open_quest(1)
			if key == "shop":
				panel.open_shop(1)
			await shot(key + suffix)
			panel.queue_free()
			await settle()
		town.queue_free()
	print("PASS dark_ui_shots: 28 town-backed screenshots with equipped weapon and numeric NPC bounds")
	quit(0)
