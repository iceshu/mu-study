extends SceneTree

var failures := 0
var commands: Array = []

func check(ok: bool, description: String) -> void:
	print(("PASS " if ok else "FAIL ") + description)
	if not ok: failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var app := root.get_node("GameApp")
	app.offline = true
	app.inventory_command_requested.connect(func(cmd, payload): commands.append([cmd,payload]))
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var hud = load("res://scripts/ui/mu_hud.gd").new()
	root.add_child(hud)
	await process_frame
	await process_frame
	var out := OS.get_environment("GEM_OUT")
	for vp in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = vp
		app.inventory.apply_sync({"gold":125600,"unsocketGold":2000,"slots":[
			{"slot":0,"tplId":2,"count":1,"lvl":9,"gemSlots":3,"exc":["atkPct","gem:8103","gem:8132"]},
			{"slot":1,"tplId":1,"count":1,"gemSlots":0},
			{"slot":2,"tplId":8101,"count":6},{"slot":3,"tplId":8112,"count":2},
			{"slot":4,"tplId":8123,"count":1},{"slot":5,"tplId":8131,"count":3}]})
		hud.open_panel("bag")
		await process_frame
		hud.item_detail.show_item(0)
		await process_frame
		check(hud.item_detail.body_plain().contains("宝石孔") and hud.item_detail.gems.visible,"entry and sockets")
		hud.item_detail.gems.pressed.emit()
		await process_frame
		await process_frame
		var ui = hud.get_node("GemPanel")
		check(Rect2(Vector2.ZERO,Vector2(vp)).encloses(ui.frame.get_global_rect()),"fits %s" % vp)
		check(ui.list.get_child_count()==4 and not ui.insert.disabled and not ui.combine.disabled,"bag gem choices")
		check(ui.recommended == 8101 and ui.gem == 8101 and ui.list.get_child(0).text.contains("推荐"),"weapon suggestion")
		check(ui.totals.text.contains("攻击 +16") and ui.totals.text.contains("暴击 +2%"),"active totals")
		check(ui.preview.text.contains("2 阶 ×2") and ui.combine.text.contains("1 颗"),"batch preview, single action")
		if not out.is_empty():
			await RenderingServer.frame_post_draw
			check(root.get_texture().get_image().save_png(out.path_join("gem_%dx%d.png" % [vp.x,vp.y])) == OK,"screenshot")
		ui.insert.pressed.emit()
		check(commands.back()==[1138,{"action":"socket","slot":0,"itemId":2,"gemId":8101,"index":0}],"socket request")
		ui.holes[1].pressed.emit()
		ui.remove_gem.pressed.emit()
		check(commands.back()[1].gemId==8132 and commands.back()[1].index==1,"selected stone returned")
		ui.extract_all.pressed.emit()
		check(commands.back()[1]=={"action":"extractAll","slot":0,"itemId":2,"expected":[8103,8132]} and ui.extract_all.text.contains("4000"),"full extraction snapshot and price")
		ui.combine.pressed.emit()
		check(commands.back()[1].action=="combine" and app.inventory.bag[2].count==6,"combine waits for server")
		app._on_frame(1139,1,{"ok":false,"msg":"金币不足"})
		check(ui.note.text=="金币不足","server response")
		ui.picker.item_selected.emit(1)
		check(ui.slot==1 and ui.insert.disabled,"locked sockets")
		check(not ui.recommended,"no locked recommendation")
		app.inventory.apply_sync({"slots":[
			{"slot":1,"tplId":14,"count":1,"gemSlots":2,"exc":["gem:8111","gem:8112","gem:8131"]},
			{"slot":2,"tplId":8111,"count":4},{"slot":3,"tplId":8112,"count":2},
			{"slot":4,"tplId":8111,"count":3},{"slot":5,"tplId":8105,"count":3}]})
		check(ui.totals.text.ends_with("防御 +9") and not ui.recommended,"sum repeats, exclude suspended")
		app.inventory.bag[1].exc = []
		ui.picker.item_selected.emit(0)
		check(ui.recommended == 8112 and ui.gem == 8112 and ui.combine.disabled and ui.preview.text.contains("差 1"),"armor suggestion and shortfall")
		ui.select_gem(8111)
		check(ui.preview.text.contains("余 1") and ui.preview.text.contains("×2"),"aggregate stacks, keep remainder")
		ui.select_gem(8105)
		check(ui.combine.disabled and ui.preview.text.is_empty(),"max tier")
		ui.queue_free()
		await process_frame
	print("gem_verify failures=",failures)
	quit(int(failures>0))
