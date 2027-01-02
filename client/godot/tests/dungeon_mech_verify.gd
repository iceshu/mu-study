extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app := root.get_node("GameApp")
	app.my_entity_id = 1
	app.my_name = "星辰"
	app.map_id = "devilsquare"
	app.my_pos = Vector2i(20, 7)
	app.hp = 780
	app.max_hp = 1000
	app.level = 30
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	world._on_aoi_spawn([{"id":2,"kind":"monster","tplId":11,"name":"守门将 · 黑熊","hp":1800,"maxHp":2400,"x":18,"y":10}])
	var tiles := []
	for dir in [Vector2i.ZERO, Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
		tiles.append({"x":20 + dir.x,"y":7 + dir.y})
	var traps = world.get_node("DungeonTraps")
	var run_state := {"phase":"run","stage":"守门将 · 黑熊","wave":4,"waves":5,"remaining":1,"seconds":233,"dead":false,"grade":"S","bonus":1500,"traps":tiles,"strikeIn":2}
	app.set_dungeon_state(run_state)
	await process_frame
	app.set_dungeon_state(run_state.duplicate(true))
	if traps.get_child_count() != 5 or not app.dungeon_ui.visible:
		quit(1)
		return
	for dim in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = dim
		await process_frame
		await process_frame
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			var out := OS.get_environment("G331_AFTER")
			if out != "" and root.get_texture().get_image().save_png(out + "/traps-%d.png" % dim.x) != OK:
				quit(1)
				return
	app.set_dungeon_state({"phase":"run","stage":"首领 · 哥布林王","spawnIn":3,"wave":4,"waves":5,"remaining":0,"seconds":230,"dead":false})
	await process_frame
	await process_frame
	if traps.get_child_count() != 0:
		quit(1)
		return
	app.set_dungeon_state({"phase":"result","grade":"S","elapsed":82,"bonus":1500,"msg":"通关 · 经验 +1200 · 金币 +5000"})
	await process_frame
	print("dungeon_mech_verify: PASS")
	quit()
