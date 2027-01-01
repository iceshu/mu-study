extends SceneTree

var errors := 0
var requests := []

func check(ok: bool, msg: String) -> void:
	print("PASS " if ok else "FAIL ", msg)
	if not ok:
		errors += 1

func _initialize() -> void:
	call_deferred("run")

func capture(tag: String) -> void:
	var out := OS.get_environment("BAG_OUT")
	if out.is_empty(): return
	await create_timer(0.35).timeout
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	check(image.get_size() == root.size and image.save_png(out.path_join("%s_%dx%d.png" % [tag, root.size.x, root.size.y])) == OK, tag)

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app := root.get_node("GameApp")
	app.offline = true
	app.inventory_command_requested.connect(func(cmd, payload): requests.append([cmd, payload]))
	var world = load("res://scripts/game/map_world.gd").new()
	world.tip = Label.new()
	world.add_child(world.tip)
	world._on_pick_up_result({"ok":true,"tplId":1,"count":1,"scoreDelta":18})
	check(world.tip.text.contains("+18"), "pickup compares against equipped slot")
	world._on_pick_up_result({"ok":true,"tplId":1,"count":0,"mailed":true,"scoreDelta":-5})
	check(world.tip.text.contains("已转邮件") and world.tip.text.contains("-5"), "mail overflow and downgrade")
	world.free()
	var hud = load("res://scripts/ui/mu_hud.gd").new()
	root.add_child(hud)
	await process_frame
	hud._ensure_hud_phase2()
	var panel = hud._bag_panel
	for vp in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = vp
		await process_frame
		var items := []
		for tpl in [1, 2, 3, 4, 14, 19, 101, 102, 201, 202, 203, 204, 205, 5, 6, 7]:
			items.append({"slot":items.size(), "tplId":tpl, "count":1 if tpl < 100 else 8})
		items[1].merge({"lvl":7,"score":227,"scoreDelta":90})
		items[2].exc = ["atk"]
		items[3].luck = true
		items.append({"slot":47,"tplId":8,"count":1})
		app.inventory.apply_sync({"capacity":48,"bagToken":"snapshot","gearScore":true,"slots":items,"gold":12880})
		hud.open_bag()
		await process_frame
		hud._on_item_pressed(0)
		hud.item_detail.favorite.pressed.emit()
		await capture("favorite")
		check(hud.item_detail.discard.disabled and app.inventory.locked(items[0]), "favorite lock")
		hud.item_detail.close()
		await capture("bag")
		check(not panel.search.get_global_rect().intersects(hud._item_buttons[0].get_global_rect()), "search clears grid")
		check(not panel.category.get_global_rect().intersects(panel.matches.get_global_rect()), "filter and count fit")
		check(hud._item_buttons[0].size.x >= 44, "touch target")
		panel.search.text = "8"
		panel.search.text_changed.emit("8")
		check(panel.page == 1 and panel.match_count == 1, "search jumps to second page")
		panel.search.text = ""
		panel.category.select(4)
		panel.category.item_selected.emit(4)
		check(panel.match_count == 1 and panel.recycle_preview(true).count == 0, "favorites excluded")
		panel.category.select(1)
		panel.category.item_selected.emit(1)
		panel.request_recycle()
		await capture("recycle")
		check(Rect2i(Vector2i.ZERO, vp).encloses(Rect2i(panel.confirm.position, panel.confirm.size)), "recycle fits")
		var n := requests.size()
		app.inventory.bag[0].lvl = 3
		panel.confirm.hide()
		panel.confirm.confirmed.emit()
		check(requests.size() == n, "stale preview blocked")
		panel.request_recycle()
		panel.confirm.hide()
		panel.confirm.confirmed.emit()
		var payload: Dictionary = requests.back()[1]
		check(payload.quality == "pick_white" and payload.token == "snapshot" and 47 in payload.slots and 0 not in payload.slots and 1 not in payload.slots and 2 not in payload.slots and 3 not in payload.slots, "safe recycle selection")
		hud.close_panel()
		await create_timer(0.25).timeout
		var shop = load("res://scripts/ui/shop_ui.gd").new()
		root.add_child(shop)
		shop.open_shop(1)
		shop.set_tab(true)
		shop._sell_all_white_gear()
		check(requests.size() == n + 1 and shop.batch_confirm.visible, "sale waits for confirmation")
		await capture("sell")
		check(Rect2i(Vector2i.ZERO, vp).encloses(Rect2i(shop.batch_confirm.position, shop.batch_confirm.size)), "sell fits")
		shop.batch_confirm.hide()
		shop.batch_confirm.confirmed.emit()
		check(requests.back()[1].quality == "sell" and requests.back()[1].slots == payload.slots, "safe sale selection")
		shop.queue_free()
		app.toggle_favorite(1)
		await process_frame
	hud.queue_free()
	await process_frame
	print("bag_verify: %d failures" % errors)
	quit(1 if errors else 0)
