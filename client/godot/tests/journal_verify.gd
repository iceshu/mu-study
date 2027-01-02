extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func card(title: String, detail: String, target: int, count: int, goal: int, gold: int, action: String) -> Dictionary:
	return {"title":title,"detail":detail,"target":target,"count":count,"goal":goal,"gold":gold,"action":action,"x":50,"y":68}

func run() -> void:
	var app := root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_name = "远行者"
	app.map_id = "lorencia"
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await process_frame
	var ui = load("res://scripts/ui/quest_ui.gd").new()
	world._hud.add_child(ui)
	ui.open_quest()
	ui._toggle_board()
	var rows := [card("蜘蛛","勇者大陆",1,0,4,2000,"accept"),card("牛怪","勇者大陆",3,4,6,3000,"go"),card("毒牛怪","勇者大陆",5,8,8,4000,"claim"),card("2/3  断后 · 清理龙巢","击败终点附近的幼龙兽",2,2,4,4000,"go"),card("亡者来信","击败骷髅战士",8,3,5,9000,"go"),card("未解之谜","送达时保住九成镖车耐久",0,0,0,0,"hidden")]
	rows[1].x = 22
	rows[1].y = 70
	rows[2].x = 18
	rows[2].y = 18
	var data := {"rows":rows,"day":"2026-12-30","remaining":2,"rolls":0}
	app._on_frame(Proto.S2C_JOURNAL, 0, data)
	var failed := false
	for dims in [Vector2i(1280,720),Vector2i(844,390)]:
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
		root.size = dims
		for n in 6: await process_frame
		await RenderingServer.frame_post_draw
		var board = ui.journal
		if not board.visible or board.columns.get_child_count() != 2 or board.columns.size.x > board.size.x or not Rect2(Vector2.ZERO,Vector2(dims)).encloses(ui.panel.get_global_rect()):
			failed = true
			print("FAIL bounds ", board.columns.size, board.size, ui.panel.get_global_rect())
		var out := OS.get_environment("AFTER")
		if not out.is_empty():
			if root.get_texture().get_image().save_png(out + "/journal-%d.png" % dims.x) != OK: failed = true
	data.remaining = 0
	rows[2].action = "paid"
	app._on_frame(Proto.S2C_JOURNAL, 0, data)
	for b in ui.journal.find_children("*", "Button", true, false):
		if b.text in ["领取", "换单"]: failed = true
	ui._toggle_board()
	if ui.journal.visible: failed = true
	print("FAIL" if failed else "PASS journal: frame updates, bounds, exhausted rolls, paid state, return")
	quit(int(failed))
