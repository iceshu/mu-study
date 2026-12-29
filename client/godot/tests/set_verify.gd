extends SceneTree

var failures := 0
var out := OS.get_environment("SET_SHOTS")

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func settle() -> void:
	for i in 5:
		await process_frame
	await RenderingServer.frame_post_draw

func shot(kind: String) -> void:
	var image := root.get_texture().get_image()
	check(image.get_size() == root.size, "viewport size")
	check(image.save_png(out.path_join("%s_%dx%d.png" % [kind, root.size.x, root.size.y])) == OK, kind)

func run() -> void:
	if out.is_empty(): out = OS.get_user_data_dir().path_join("sets")
	DirAccess.make_dir_recursive_absolute(out)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app := root.get_node("GameApp")
	app.offline = true
	app.my_class = 1
	app.my_entity_id = 1
	app.my_name = "晨星"
	app.map_id = "devias"
	app.my_pos = Vector2i(37, 12)
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await settle()
	var hud = world._hud
	var sheet = hud.get_node("CharacterPanel")
	ServerRules.apply(ServerRules.read_catalog_file(ServerRules.BUNDLED_PATH))
	check(ServerRules.SETS.size() >= 6, "catalog sets")
	app.level = 38
	app.stat_str = 90
	app.stat_agi = 68
	app.stat_vit = 55
	app.stat_ene = 20
	app.hp = 460
	app.max_hp = 515
	app.mp = 86
	app.max_mp = 112
	app.exp = 1260
	app.latest_attrs = {"power": 3210, "atk": 58, "def": 89, "matk": 0, "mdef": 6, "attackRate": 265, "defenseRate": 28, "critRatePct": 0, "excRatePct": 0, "rebirth": 0}
	app.inventory.equip.clear()
	for id in [30, 31, 32, 5, 21, 22]:
		app.inventory.equip[ServerRules.item_data(id).slot] = {"tplId": id, "count": 1}
	app.inventory.bag[0] = {"tplId": 28, "count": 1}
	app.inventory.bag[1] = {"tplId": 101, "count": 8}
	app.inventory.changed.emit()
	for size in [Vector2i(1280, 720), Vector2i(844, 390)]:
		root.size = size
		await settle()
		sheet.open()
		await settle()
		check(sheet.visible and sheet.set_summary().contains("青铜 4件") and sheet.set_summary().contains("坚革 2件"), "mixed sets")
		shot("panel")
		sheet._close()
		hud.open_bag()
		await settle()
		check(hud._item_buttons[0].has_node("SetBadge") and not hud._item_buttons[1].has_node("SetBadge"), "bag marker")
		hud.item_detail.show_item(0)
		await settle()
		var text: String = hud.item_detail.body_plain()
		for part in ["青铜套装", "已装备 4 件", "◆ 2件", "◆ 4件", "◇ 6件", "暴击+3%", "经验+5%"]:
			check(text.contains(part), part)
		var scroll: ScrollContainer = hud.item_detail.body_scroll
		var first: Label
		var last: Label
		for line in hud.item_detail.body.get_children():
			if line.text.contains("青铜套装"): first = line
			if line.text.contains("◇ 6件"): last = line
		if first and last:
			scroll.ensure_control_visible(last)
			await settle()
			print("Set rows: ", first.get_global_rect(), " to ", last.get_global_rect(), " viewport ", scroll.get_global_rect())
			check(scroll.get_global_rect().grow(1).encloses(first.get_global_rect()) and scroll.get_global_rect().grow(1).encloses(last.get_global_rect()), "visible tiers")
		else:
			check(false, "missing set rows")
		shot("detail")
		hud.item_detail.close()
		hud.close_panel()
		await create_timer(0.3).timeout
	print("set_verify: ", "PASS" if not failures else "FAIL")
	quit(int(failures > 0))
