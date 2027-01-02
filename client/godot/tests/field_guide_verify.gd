extends SceneTree

const OUT := "/home/hatch/workspace/mu-game-work/map2-mech-g362/after/"
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, text: String) -> void:
	print("PASS: " if ok else "FAIL: ", text)
	if not ok: failures += 1

func run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app := root.get_node("GameApp")
	app.offline = true
	app.map_id = "lorencia"
	app.my_entity_id = 1
	app.my_name = "星河"
	app.hp = 100
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await process_frame
	await process_frame
	var hud = world._hud
	var guide = hud.get_node("FieldGuide")
	var field := {"map":"lorencia","site":"余烬矿洞","x":25,"y":74,"weather":"雷雨","physical":0,"magic":20,"monster":"蜘蛛","done":false,"seconds":163,"exactGold":1250}
	var chart := {"field":field,"stage":1,"stages":3,"x":72,"y":40,"mapId":"lorencia","left":7,"msg":"","baseGold":2500}
	app._dispatch_frame(1164, 1, chart)
	var markers = world.get_node("FieldMarkers")
	check(markers.entrance.visible and markers.cache_pin.visible and markers.entrance.position.x == 25 and markers.cache_pin.position.z == 40, "server tiles anchor both landmarks")
	hud.open_map()
	await create_timer(0.25).timeout
	await process_frame
	check(guide.tab.visible, "map entry")
	for down in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.position = guide.tab.get_global_rect().get_center()
		click.pressed = down
		root.push_input(click, true)
	for dims in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = dims
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		check(guide.opened and guide.chart.visible and not guide.chart.disabled and not guide.near, "local chart + distant cave")
		var image := root.get_texture().get_image()
		check(image.get_size() == dims and image.save_png(OUT + "field_%dx%d.png" % [dims.x,dims.y]) == OK, "capture")
	guide.action.pressed.emit()
	check(world._adventure.navigation_goal.get("tile") == Vector2i(25,74), "cave route")
	await create_timer(0.24).timeout
	world._me.tile = Vector2i(25,73)
	await process_frame
	await process_frame
	check(guide.prompt.visible and guide.near, "one tile admission")
	world._me.tile = Vector2i(72,40)
	await process_frame
	await process_frame
	check("精准挖宝 +1250" in hud.get_node("Treasure").hint.text, "exact dig")
	app._dispatch_frame(1164, 0, {"field":{"map":"devilsquare","cave":"余烬矿洞"}})
	check(guide.state.has("site") and app.treasure.stage == 1, "ignore stale update and keep chart")
	app.map_id = "devilsquare"
	for remaining in [3,0]:
		app._dispatch_frame(1164, 0, {"field":{"map":"devilsquare","cave":"余烬矿洞","guards":remaining,"paid":false,"seconds":90}})
		check(guide.prompt.visible and guide.prompt.disabled == (remaining > 0), "claim gate")
	print("field_guide_verify: ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
