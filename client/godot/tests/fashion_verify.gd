extends SceneTree

const OUT := "/home/hatch/workspace/mu-game-work/fashion3-g313/after/"
var failures := 0

func check(ok: bool, label: String) -> void:
	print("PASS: " if ok else "FAIL: ", label)
	if not ok: failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1280,720)
	var app := root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 12
	app.my_class = 1
	var rows := [
		{"id":1,"name":"霜月骑士","tint":"65bbff","aura":"54ebff","frame":"95deff","owned":true},
		{"id":2,"name":"曙光圣卫","tint":"ffbf58","aura":"ff9138","frame":"ffe393","owned":false},
		{"id":3,"name":"绯夜领主","tint":"ff4770","aura":"ff244b","frame":"ff9baf","owned":false},
		{"id":4,"name":"星界幻影","tint":"be73ff","aura":"a15bff","frame":"eac1ff","owned":true}]
	for row in rows: row.merge({"ready":true,"source":"成就 · 初踏大陆","gold":0})
	rows[1].gold = 75000
	rows[1].source = "75000 金币"
	rows[1].ready = false
	rows[2].source = "活动 · 通关血色城堡"
	rows[2].ready = false
	app._world_handler.handle_wardrobe(1179,0,{"rows":rows,"appearance":rows[0],"gold":42000,"defense":2,"cap":3})
	var achievements := {"equipped":1, "rows":[]}
	for i in 3:
		achievements.rows.append({"id":1+i*2, "metric":"level", "group":"成长", "goal":10, "count":10, "gold":1000, "gems":0, "done":i<2, "name":["初踏大陆","独当一面","荣耀之巅"][i], "title":["远行者","破晓先锋","星辰领主"][i]})
	app.achievements = achievements
	var book = load("res://scripts/ui/achievement_ui.gd").new()
	root.add_child(book)
	book.panel.get_node("WardrobeButton").pressed.emit()
	var ui = book.get_node("Wardrobe")
	check(ui.owned == 2 and ui.honors.size() == 2 and ui.showcase.text.contains("远行者"), "collection and earned titles only")
	ui.rows.get_child(1).pressed.emit()
	check(ui.unlockable == 0 and ui.action.disabled and ui.action.text.contains("33000"), "unaffordable set shows shortfall")
	check(ui._collection_hint().contains("+2 → +3/3"), "preview permanent defense gain before collecting")
	app.wardrobe.defense = 3
	check(ui._collection_hint().contains("已满"), "no extra defense promised at cap")
	app.wardrobe.defense = 2
	rows[1].gold = 25000
	rows[1].source = "25000 金币"
	rows[1].ready = true
	ui._refresh()
	check(ui.unlockable == 1 and ui.action.text.contains("25000"), "ready count excludes owned sets")
	ui.showcase.pressed.emit()
	check(ui.showcase.text.contains("破晓先锋") and app.achievements.equipped == 1, "local title showcase")
	ui.rows.get_child(2).pressed.emit()
	ui.palette.get_child(1).pressed.emit()
	var hero = ui.preview._preview_entity
	app.wardrobe_changed.emit()
	check(ui.dye == 1 and hero.appearance.tint == "42ffbb" and ui.compare.visible, "wardrobe sync preserves the trial on the same set")
	ui.compare.pressed.emit()
	check(ui.compare.visible and hero.appearance == rows[2] and ui.action.disabled, "compare original tint and aura without unlocking")
	ui.compare.pressed.emit()
	check(hero.appearance.aura == "42ffbb" and ui.dye == 1, "recover trial tint and halo")
	check(hero._model != null and ui.action.disabled, "imported character and locked action")
	check(hero.appearance.tint == "42ffbb" and rows[2].tint == "ff4770" and app.wardrobe.appearance.id == 1, "locked try-on dye isolated")
	for screen in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = screen
		if screen.x == 844:
			ui.rows.get_child(0).pressed.emit()
			check(hero.appearance == rows[0] and not ui.compare.visible, "selection resets dye and comparison")
			ui.palette.get_child(3).pressed.emit()
		for i in 5: await process_frame
		await RenderingServer.frame_post_draw
		check(Rect2(Vector2.ZERO,Vector2(screen)).encloses(ui.panel.get_global_rect()), "fitting room fits %s" % screen)
		var image := root.get_texture().get_image()
		check(image.get_size()==screen and image.save_png(OUT+"try-on-%dx%d.png" % [screen.x,screen.y])==OK, "try-on capture %s" % screen)
	ui.rows.get_child(3).pressed.emit()
	check(ui.action.text == "穿戴时装", "owned original can be equipped")
	ui.palette.get_child(1).pressed.emit()
	check(ui.action.text == "穿戴原色" and app.wardrobe.appearance.id == 1, "equip explicitly applies original colors")
	ui.rows.get_child(0).pressed.emit()
	ui.palette.get_child(3).pressed.emit()
	ui.palette.get_child(0).pressed.emit()
	check(hero.appearance == rows[0], "original dye restored")
	var board := {"week":"2026-12-28","entered":0,"voted":0,"page":0,"more":false,"gold":[30000,18000,10000],"rows":[
		{"entry":23,"name":"长夜星河","costume":4,"votes":38,"mine":false},
		{"entry":12,"name":"流火","costume":3,"votes":26,"mine":false},
		{"entry":17,"name":"圣光旅人","costume":2,"votes":19,"mine":false}]}
	ui.rows.get_child(1).pressed.emit()
	ui.palette.get_child(2).pressed.emit()
	ui.toggle.pressed.emit()
	check(not ui.compare.visible and not ui.palette.visible and not ui.showcase.visible and hero.appearance == rows[1], "show uses catalogue appearance")
	app._on_frame(1239,0,{"week":"","gold":null,"rows":null,"msg":"时装秀暂未开放"})
	check(not ui.action.visible,"closed show")
	app._on_frame(1239,0,board)
	check(ui.action.disabled,"locked costume cannot enter")
	ui.toggle.pressed.emit()
	ui.rows.get_child(0).pressed.emit()
	ui.toggle.pressed.emit()
	app._world_handler.handle_fashion(1239,0,board)
	check(not ui.action.disabled and ui.action.text.contains("报名"),"owned entry")
	for screen in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = screen
		if screen.x == 844: ui.rows.get_child(1).pressed.emit()
		for i in 5: await process_frame
		await RenderingServer.frame_post_draw
		check(Rect2(Vector2.ZERO,Vector2(screen)).encloses(ui.panel.get_global_rect()),"panel fits %s" % screen)
		var image := root.get_texture().get_image()
		check(image.get_size()==screen and image.save_png(OUT+"fashion-%dx%d.png" % [screen.x,screen.y])==OK,"capture %s" % screen)
	check(not ui.action.disabled and ui.action.text.contains("投一票") and ui.preview._preview_entity.appearance.id == 4,"vote and preview")
	board.entered = 1
	board.rows.append({"entry":25,"name":"月光","costume":1,"votes":1,"mine":true})
	app._world_handler.handle_fashion(1239,0,board)
	check(ui.action.disabled,"entry locked")
	ui.rows.get_child(4).pressed.emit()
	check(ui.action.disabled,"self vote disabled")
	board.voted = 23
	app._world_handler.handle_fashion(1239,0,board)
	ui.rows.get_child(2).pressed.emit()
	check(ui.action.disabled,"second vote disabled")
	ui.toggle.pressed.emit()
	check(ui.selected.id == 1 and app.wardrobe.appearance.id == 1,"wardrobe selection preserved")
	book.queue_free()
	await process_frame
	print("fashion_verify: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(int(failures>0))
