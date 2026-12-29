extends SceneTree

var failures := 0
var sent := {}

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, msg: String) -> void:
	print("PASS: " if ok else "FAIL: ",msg)
	if not ok: failures += 1

func run() -> void:
	var app := root.get_node("GameApp")
	app.offline = true
	app.inventory_command_requested.connect(func(cmd,p):
		if cmd==1169: sent=p)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	for size in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = size
		await process_frame
		var source := {"slot":0,"tplId":2,"count":1,"lvl":10,"gemSlots":3,"exc":["atkPct","mpKill","socket:1","gem:8101"]}
		var target := {"slot":1,"tplId":5,"count":1,"lvl":2,"gemSlots":1,"exc":["excDmg"]}
		app.inventory.apply_sync({"gold":42000,"slots":[source,target,{"slot":2,"tplId":202,"count":3},{"slot":3,"tplId":14,"count":1},{"slot":4,"tplId":4,"count":1}]})
		var ui = load("res://scripts/ui/enhance_ui.gd").new()
		root.add_child(ui)
		ui.open_item(0)
		for i in 4: await process_frame
		check(root.get_visible_rect().encloses(ui.inherit_tab.get_global_rect()),"forge entry reachable")
		ui.inherit_tab.pressed.emit()
		var tab = ui.inheritance
		tab.cycle(false,1)
		check(tab.target==4,"skip mismatched armor")
		tab.cycle(false,-1)
		tab.transfer.pressed.emit()
		tab.action.pressed.emit()
		check(sent=={"action":"preview","source":0,"target":1,"sockets":true,"token":""},"preview payload")
		var after_a := {"slot":0,"tplId":2,"count":1,"gemSlots":1,"exc":["mpKill"]}
		var after_b := {"slot":1,"tplId":5,"count":1,"lvl":10,"gemSlots":3,"exc":["excDmg","atkPct","socket:1","gem:8101"]}
		tab.busy = true
		app._inventory_handler.gear_result(1170,{"ok":true,"preview":{"source":after_a,"target":after_b,"token":"revision","gold":22000,"jewel":202,"count":3,"cap":2}})
		for i in 5: await process_frame
		await RenderingServer.frame_post_draw
		var path := OS.get_environment("INHERIT_SHOTS")
		if path.is_empty(): path = "user://"
		var file := "inherit_%dx%d.png" % [size.x,size.y]
		check(root.get_texture().get_image().save_png(path.path_join(file))==OK,file)
		check(root.get_visible_rect().encloses(ui.panel.get_global_rect()),"panel fits")
		for l in tab.find_children("*","Label",true,false):
			var width = l.get_theme_font("font").get_string_size(l.text,HORIZONTAL_ALIGNMENT_LEFT,-1,l.get_theme_font_size("font_size")).x
			check(width <= l.size.x,"label fits: "+l.text)
		for b in tab.find_children("*","Button",true,false):
			check(ui.panel.get_global_rect().encloses(b.get_global_rect()) and b.size.y>=44,"touch target: "+b.text)
		tab.action.pressed.emit()
		check(sent.action=="confirm" and sent.token=="revision","confirm quote")
		tab.busy = true
		app._inventory_handler.gear_result(1170,{"ok":true,"msg":"装备传承成功"})
		check(tab.awaiting_sync and app.inventory.gold==42000,"no speculative mutation")
		app.inventory.apply_sync({"gold":20000,"slots":[after_a,after_b]})
		check(not tab.busy and tab.quote.is_empty(),"sync clears preview")
		ui.switch_inherit()
		check(ui.confirm.visible and not tab.visible,"return to forge")
		ui.queue_free()
		await process_frame
	print("inherit_verify: %s (%d failures)" % ["PASS" if not failures else "FAIL", failures])
	quit(1 if failures else 0)
