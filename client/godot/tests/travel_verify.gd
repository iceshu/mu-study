extends SceneTree

const OUT := "/home/hatch/workspace/mu-game-work/travel-g77/after/"
var failures := 0

func check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func settle() -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw

func run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app := root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.map_id = "lorencia"
	app.level = 41
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await settle()
	var hud = world._hud
	hud.open_map()
	await create_timer(0.4).timeout
	var ui = hud._travel
	var points := []
	var names := ["勇者大陆", "仙踪林", "冰风谷", "地下城", "罗兰峡谷", "狼魂要塞", "冰霜之城", "幻术园"]
	for i in names.size():
		points.append({"name":names[i], "mapId":"map%d" % i, "minLevel":[1,10,20,30,70,97,100,110][i], "current":i == 0, "unlocked":i < 3, "fee":300})
	var data := {"points":points, "gold":18540, "remaining":0, "cooldownSec":60}
	for dims in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = dims
		await settle()
		ui.tab.pressed.emit()
		app._dispatch_frame(1215, 1, data)
		await settle()
		check(ui.expanded and ui.rows.get_child_count() == points.size(), "map tab and protocol rows")
		check(Rect2(Vector2.ZERO, Vector2(dims)).encloses(ui.get_global_rect()), "panel bounds %s" % dims)
		check(ui.scroll.get_v_scroll_bar().visible and not ui.scroll.get_h_scroll_bar().visible, "vertical scrolling")
		for i in 4:
			var b: Button = ui.rows.get_child(i).get_child(0).get_child(2)
			check(b.disabled == (i == 0 or i == 3) and b.size.y >= 44, "row %d gate and touch size" % i)
		var image := root.get_texture().get_image()
		check(image.get_size() == dims and image.save_png(OUT + "travel-%dx%d.png" % [dims.x,dims.y]) == OK, "screenshot")
		app._dispatch_frame(1215, 2, {"points":points, "remaining":30})
		check(ui.rows.get_child(1).get_child(0).get_child(2).disabled, "cooldown blocks")
		ui.deadline = 0
		await settle()
		check(not ui.rows.get_child(1).get_child(0).get_child(2).disabled, "cooldown expires")
		ui.tab.pressed.emit()
		check(not ui.expanded and hud._panel == "map", "back to map")
	print("travel_verify ", "PASS" if failures == 0 else "FAIL")
	quit(int(failures > 0))
