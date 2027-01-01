extends SceneTree

var out := OS.get_environment("MU_VERIFY_OUT") if OS.has_environment("MU_VERIFY_OUT") else "/home/hatch/workspace/mu-game-work/multichar-g23/after"

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app = root.get_node("GameApp")
	app.tip_dialog_seen = true
	var login = load("res://scenes/boot.tscn").instantiate()
	root.add_child(login)
	await process_frame
	app.roster = [
		{"slot":1, "id":21, "name":"苍穹之刃", "class":1, "level":326, "rebirth":2, "power":28418, "lastPlayed":1798300800, "deleteAt":0},
		{"slot":2, "id":45, "name":"夜烬", "class":2, "level":143, "rebirth":0, "power":9530, "lastPlayed":1798109200, "deleteAt":0},
		{"slot":3, "id":49, "name":"晨星", "class":3, "level":81, "rebirth":0, "power":5160, "lastPlayed":1798014600, "deleteAt":0}]
	app.roster_changed.emit()
	var picker = login.get_node("CharacterSelect")
	for dim in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = dim
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		assert(picker.cards.size() == 4)
		for b in picker.cards:
			assert(picker.get_global_rect().encloses(b.get_global_rect()))
		var img := root.get_texture().get_image()
		assert(img.get_size() == dim)
		assert(img.save_png(out + "/select-%dx%d.png" % [dim.x,dim.y]) == OK)
		picker.cards[3].pressed.emit()
		picker._change("create")
		assert(picker.cards.size() == 4 and not picker.field.secret)
		picker.cards[3].pressed.emit()
		assert(picker.profession == 7 and picker.slot == 4)
		await process_frame
		await RenderingServer.frame_post_draw
		assert(root.get_texture().get_image().save_png(out + "/create-mg-%dx%d.png" % [dim.x,dim.y]) == OK)
		picker.cards[1].pressed.emit()
		assert(picker.profession == 2)
		picker._back()
		picker.cards[0].pressed.emit()
		picker._change("delete")
		assert(picker.field.secret)
		picker._back()
		var full: Array = app.roster.duplicate()
		full.append({"slot":4, "id":50, "name":"暮星", "class":7, "level":45, "rebirth":0, "power":3120, "lastPlayed":1798400800, "deleteAt":0})
		picker.show_rows(full, login.CLASS_ART)
		assert(picker.slot == 4)
		await process_frame
		await RenderingServer.frame_post_draw
		assert(root.get_texture().get_image().save_png(out + "/select-mg-%dx%d.png" % [dim.x,dim.y]) == OK)
		picker.show_rows(app.roster, login.CLASS_ART)
		print("PASS multichar ",dim)
	quit()
