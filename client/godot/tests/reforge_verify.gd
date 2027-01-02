extends SceneTree

var failures := 0
var app: Node
var sent := {}

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, msg: String) -> void:
	print("PASS: " if ok else "FAIL: ",msg)
	if not ok: failures += 1

func seed_inventory(preview: bool) -> void:
	var view := {"gold":6000,"jewel":202,"count":1,"pity":3,"pityCap":8,"lockMultiplier":2,"token":"one"}
	if preview:
		view.merge({"pending":["excDmg","atkPct"],"lock":"excDmg","token":"two"},true)
	app.inventory.apply_sync({"gold":42000,"slots":[
		{"slot":0,"tplId":5,"count":1,"lvl":8,"exc":["excDmg","mpKill","add:1"],"reforge":view},
		{"slot":1,"tplId":202,"count":3},
		{"slot":2,"tplId":14,"count":1,"lvl":7,"exc":["hpPct"],"reforge":{"gold":6000,"jewel":202,"count":1,"pity":0,"pityCap":8,"lockMultiplier":2,"token":"three"}}],"equip":[]})

func shot(ui, prefix: String) -> void:
	for i in 4: await process_frame
	await RenderingServer.frame_post_draw
	var path := OS.get_environment("REFORGE_SHOTS")
	if path.is_empty(): path = "user://"
	var name := "%s_%dx%d.png" % [prefix,root.size.x,root.size.y]
	check(root.get_texture().get_image().save_png(path.path_join(name))==OK,name)
	check(root.get_visible_rect().encloses(ui.panel.get_global_rect()),"panel inside viewport")
	for b in ui.reforge.find_children("*","Button",true,false):
		check(ui.panel.get_global_rect().encloses(b.get_global_rect()) and b.size.y>=44,"button fits: "+b.text)

func run() -> void:
	app = root.get_node("GameApp")
	app.offline = true
	app.inventory_command_requested.connect(func(cmd, p):
		if cmd==1152: sent=p)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	for size in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = size
		await process_frame
		seed_inventory(false)
		var ui = load("res://scripts/ui/enhance_ui.gd").new()
		root.add_child(ui)
		ui.open_item(0)
		for i in 5: await process_frame
		check(root.get_visible_rect().encloses(ui.forge_tab.get_global_rect()),"tab reachable from enhancement")
		ui.forge_tab.pressed.emit()
		var tab = ui.reforge
		tab.cycle(1)
		check(tab.slot==2,"cycle eligible gear")
		tab.cycle(-1)
		tab.toggle("mpKill")
		tab.toggle("excDmg")
		check(tab.lock=="excDmg" and not tab.action_button.disabled,"one lock only")
		await shot(ui,"lock")
		tab.action_button.pressed.emit()
		check(sent=={"slot":0,"itemId":5,"action":"preview","token":"one","lock":"excDmg"},"preview payload")
		tab.busy = true
		app._inventory_handler.gear_result(1153,{"ok":true,"slot":0})
		check(tab.awaiting_sync and app.inventory.gold==42000,"await authoritative sync")
		seed_inventory(true)
		check(not tab.busy and tab.action_button.text=="确认替换","pending comparison")
		check(str(load("res://scripts/ui/item_attr_view.gd").build_rows(app.inventory.bag[0])).contains("洗练锁定"),"item detail lock")
		await shot(ui,"preview")
		var again = tab.get_child(-1).get_child(1)
		check(again.text == "锁定重洗" and not again.disabled,"repeat locked roll available")
		again.pressed.emit()
		check(sent.action == "reroll" and sent.lock == "excDmg" and sent.token == "two", "locked reroll revision")
		tab.action_button.pressed.emit()
		check(sent.action=="confirm" and sent.token=="two","confirmation revision")
		ui.switch_tab()
		check(ui.confirm.visible and not tab.visible,"return to enhancement")
		ui.queue_free()
		await process_frame
	print("reforge_verify: %s (%d failures)" % ["PASS" if not failures else "FAIL", failures])
	quit(1 if failures else 0)
