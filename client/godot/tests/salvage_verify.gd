extends SceneTree

var failures := 0
var commands := []

func check(ok: bool, description: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", description])
	if not ok: failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var app := root.get_node("GameApp")
	app.offline = true
	app.inventory_command_requested.connect(func(cmd: int, payload: Dictionary): commands.append([cmd, payload]))
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var hud = load("res://scripts/ui/mu_hud.gd").new()
	root.add_child(hud)
	await process_frame
	var out := OS.get_environment("SALVAGE_OUT")
	var view := {"ok":true, "token":"quote", "balance":583, "protected":3, "pieces":[
		{"slot":0,"tpl":1,"level":2,"yield":4}, {"slot":1,"tpl":14,"level":5,"yield":7},
		{"slot":2,"tpl":8,"level":8,"yield":16}, {"slot":3,"tpl":25,"level":0,"yield":2},
		{"slot":47,"tpl":2,"level":1,"yield":3}], "shop":[
		{"tpl":201,"cost":520}, {"tpl":202,"cost":640}, {"tpl":204,"cost":540}, {"tpl":210,"cost":320}]}
	for vp in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = vp
		await process_frame
		app.inventory.apply_sync({"capacity":48,"slots":[{"slot":0,"tplId":1,"count":1}]})
		hud.open_panel("bag")
		await create_timer(0.3).timeout
		var bag = hud._bag_panel
		check(bag.salvage_button.visible and not bag.salvage_button.get_global_rect().intersects(bag.page_button.get_global_rect()), "bag entry clear of paging")
		bag.salvage_button.pressed.emit()
		await process_frame
		check(commands.back() == [1198,{"action":"view"}], "request quote")
		app._on_frame(1199, 1, view)
		var ui = hud.get_node("SalvageUI")
		var board: Control = ui.board
		board.get_node("All").pressed.emit()
		await process_frame
		check(ui.selected.size() == 4 and board.get_node("Slot2").disabled and board.get_node("Buy202").disabled, "all pages, blue protected, unaffordable disabled")
		check(Rect2(Vector2.ZERO, vp).encloses(board.get_global_rect()), "board fits %s" % vp)
		for b in board.get_children():
			if b is Button:
				check(board.get_global_rect().encloses(b.get_global_rect()) and b.size.y >= 44, str(b.name))
		if not out.is_empty():
			await RenderingServer.frame_post_draw
			check(root.get_texture().get_image().save_png(out.path_join("salvage_%dx%d.png" % [vp.x,vp.y])) == OK, "screen")
		board.get_node("Page").pressed.emit()
		check(board.has_node("Slot47") and ui.selected.has(47), "selection survives pagination")
		board.get_node("Page").pressed.emit()
		board.get_node("Blue").pressed.emit()
		board.get_node("Slot2").pressed.emit()
		board.get_node("Break").pressed.emit()
		check(commands.back()[1].action == "view", "confirmation required")
		board.get_node("Confirm").pressed.emit()
		check(commands.back() == [1198,{"action":"break","token":"quote","slots":[2],"blue":true}], "confirmed batch")
		app._on_frame(1199, 2, view)
		board.get_node("Buy210").pressed.emit()
		board.get_node("Cancel").pressed.emit()
		check(commands.back()[1].action == "break", "cancel exchange")
		board.get_node("Buy201").pressed.emit()
		board.get_node("Confirm").pressed.emit()
		check(commands.back() == [1198,{"action":"buy","token":"quote","tpl":201}] and app.inventory.bag.size() == 1, "exchange waits for sync")
		var stale := view.duplicate(true)
		stale.merge({"ok":false, "token":"fresh", "msg":"报价已变化"}, true)
		app._on_frame(1199, 3, stale)
		check(ui.quote.token == "fresh" and ui.selected.is_empty() and not ui.waiting, "stale quote resets selection")
		ui.queue_free()
		await process_frame
	hud.queue_free()
	await process_frame
	print("salvage_verify: %d failures" % failures)
	quit(1 if failures else 0)
