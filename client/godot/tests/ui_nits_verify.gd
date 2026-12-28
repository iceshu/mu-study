extends SceneTree

var failures := 0
const OUTPUT := "/home/hatch/workspace/verification/ui-nits/"

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + message)
	if not ok: failures += 1

func capture(name_: String) -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(OUTPUT + name_ + ".png") == OK, name_)

func run() -> void:
	var app := root.get_node("GameApp")
	app.offline = true
	var hud = load("res://scripts/ui/mu_hud.gd").new()
	root.add_child(hud)
	var destinations: Array = []
	var config := FileAccess.get_file_as_string("res://../../server/configs/server.yaml")
	var rx := RegEx.new()
	rx.compile("id: (\\w+).*name: ([^,}]+)(?:, minLevel: (\\d+))?(?:, fee: (\\d+))?")
	for line in config.split("\n"):
		if not line.strip_edges().begins_with("- {id:") or "instance: true" in line or "directEntryOnly: true" in line: continue
		var m := rx.search(line)
		if m == null or m.get_string(1) == "devias": continue
		destinations.append({"mapId":m.get_string(1), "name":m.get_string(2), "minLevel":int(m.get_string(3)), "fee":int(m.get_string(4))})
	var items := [{"slot":0, "tplId":1, "count":1, "lvl":3, "exc":[1,2]}, {"slot":1, "tplId":101, "count":12, "lvl":0, "exc":[]}]
	app.inventory.apply_sync({"gold":12500, "slots":items})
	for resolution in [Vector2i(1280,720), Vector2i(844,390)]:
		root.content_scale_size = resolution
		root.size = resolution
		await process_frame
		var suffix := "%dx%d" % [resolution.x,resolution.y]
		hud.show_npc_dialog(9203, "魔导士露茜")
		hud._dialog_payload = {"kind":"teleport", "teleports":destinations, "questIds":[]}
		hud._rebuild_dialog_actions()
		await process_frame
		var rect: Rect2 = hud._panel_rect(Vector2(resolution))
		for line in hud._npc_text_layout(rect.size.x):
			check(rect.position.y + line.position.y + ThemeDB.fallback_font.get_descent(hud.MuTheme.FS_SMALL) < hud.dialog_scroll.position.y, "NPC text clears destinations " + suffix)
		check(hud.dialog_scroll.get_global_rect().end.y <= rect.end.y, "destinations stay inside panel " + suffix)
		check(hud.dialog_actions.get_child_count() == destinations.size(), "all destination buttons retained")
		await capture("npc-" + suffix)
		hud.close_panel()
		app._on_frame(1069, 0, {"open":true, "partnerId":2, "partnerName":"勇者·星辰", "mine":{"items":[items[0]], "gold":300,"locked":false}, "theirs":{"items":[items[1]],"gold":500,"locked":true}})
		await process_frame
		await process_frame
		var toggles: Array = app.trade_ui.find_children("*", "CheckButton", true, false)
		check(toggles.size() == 2, "all bag slot toggles retained")
		for toggle in toggles:
			var scroll: ScrollContainer = toggle.get_parent().get_parent().get_parent()
			check(scroll.scroll_vertical == 0 and scroll.get_global_rect().encloses(toggle.get_global_rect()), "slot visible without scrolling " + suffix)
		var gold = app.trade_ui.find_children("*", "LineEdit", true, false)[0]
		check(app.trade_ui.panel.get_global_rect().encloses(gold.get_global_rect()), "gold field visible " + suffix)
		for button in app.trade_ui.find_children("*", "Button", true, false):
			if button.text == "提交完整报价":
				check(app.trade_ui.panel.get_global_rect().encloses(button.get_global_rect()), "submit visible " + suffix)
		await capture("trade-" + suffix)
		app.trade_ui.hide()
	print("UI_NITS_VERIFY %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)
