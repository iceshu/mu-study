extends SceneTree

var failures := 0
var requests := []

func check(ok: bool, text: String) -> void:
	print("PASS " if ok else "FAIL ", text)
	if not ok: failures += 1

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var app = root.get_node("GameApp")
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
	hud.open_menu()
	await create_timer(0.25).timeout
	hud._settings_button.pressed.emit()
	await create_timer(0.25).timeout
	var ui = hud.get_node("SettingsUI")
	ui.show_tab(3)
	ui.press_choice("auto_group", 3)
	var focus = ui.auto_groups[3].get_child(0)
	var inv = app.inventory
	inv.apply_sync({"loot":{"target":31,"filter":2,"skipPotions":true,"chance":20,"every":5,"misses":{"13":2,"18":4,"23":1}}})
	check(focus.visible and focus.piece.get_selected_id() == 31 and focus.piece.item_count == 5, "only armor in selected set")
	check(not inv.auto_allows(101, 0) and not inv.auto_allows(3, 1), "potion and blue filtered")
	check(inv.auto_allows(30, 0) and inv.auto_allows(3, 2) and inv.auto_allows(0, 0), "same set, high tier and gold protected")
	app.inventory_command_requested.connect(func(_cmd, payload): requests.append(payload))
	focus.quality.select(1)
	focus.quality.item_selected.emit(1)
	check(requests.size() == 1 and requests[0].loot == {"target":31,"filter":1,"skipPotions":true}, "request sends preferences only")
	check(focus.quality.selected == 2 and inv.loot.filter == 2, "wait for authority")
	var dest := OS.get_environment("LOOT_OUT")
	for res in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = res
		for i in 6: await process_frame
		await RenderingServer.frame_post_draw
		check(ui.panel.get_global_rect().encloses(focus.get_global_rect()), "panel fits %s" % res)
		if dest != "":
			check(root.get_texture().get_image().save_png(dest.path_join("loot_%d.png" % res.x)) == OK, "screenshot")
	inv.reset()
	check(inv.auto_allows(101,0) and focus.family.disabled, "character reset")
	print("loot_focus_verify: ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
