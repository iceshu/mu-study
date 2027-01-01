extends SceneTree

const OUT := "/home/hatch/workspace/mu-game-work/craft-g194/after/"
var failures := 0

func check(ok: bool, text: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + text)
	if not ok: failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app := root.get_node("GameApp")
	app.offline = true
	app.map_id = "lorencia"
	app.my_entity_id = 1
	app.my_name = "星河"
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await process_frame
	await process_frame
	world._hud._ensure_hud_phase2()
	var daily = world._hud.open_daily()
	daily.panel.get_node("Mining").pressed.emit()
	var ui = daily.get_node("MiningUI")
	app.my_pos = Vector2i(46,57)
	var data := {"map":"lorencia","msg":"","level":2,"pick":1,"cost":2500,"left":13,"cap":20,"progress":3,"goal":4,"chance":6,"stock":[12,3,0,1],
		"recipes":[{"name":"赤铜矿","need":6,"reward":"祝福宝石"},{"name":"秘银矿","need":8,"reward":"灵魂宝石"},{"name":"星金矿","need":10,"reward":"玛雅之石"},{"name":"幻彩晶核","need":1,"reward":"灵魂宝石"}],
		"nodes":[{"id":1,"x":46,"y":57,"tier":1,"wait":0},{"id":2,"x":56,"y":60,"tier":1,"wait":39},{"id":3,"x":52,"y":65,"tier":2,"wait":0}]}
	app._dispatch_frame(1174,1,JSON.parse_string(JSON.stringify(data)))
	var markers = world.get_node("MiningMarkers").markers
	check(markers.size()==3 and markers[1].visible and not markers[2].visible,"marker spawn and depletion")
	for dims in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = dims
		await process_frame
		await RenderingServer.frame_post_draw
		check(Rect2(Vector2.ZERO,Vector2(dims)).encloses(ui.panel.get_global_rect()),"fits viewport")
		for child in ui.panel.get_children():
			if child is Button:
				check(ui.panel.get_global_rect().encloses(child.get_global_rect()),"button fits: "+child.text)
		check(not ui.mines[0].disabled and ui.mines[1].disabled and ui.mines[2].disabled,"range, cooldown and tier")
		check(not ui.refine[0].disabled and ui.refine[1].disabled and not ui.upgrade.disabled,"refining and upgrade")
		var img := root.get_texture().get_image()
		check(img.get_size()==dims and img.save_png(OUT+"mining_%dx%d.png" % [dims.x,dims.y])==OK,"capture")
	check(markers[1].get_node("ReadyRing").visible and markers[3].get_node("Guide").text.contains("需 2 阶镐"),"nearby harvest and pick tier guidance")
	ui.hide()
	daily.hide()
	for dims in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = dims
		await process_frame
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png(OUT+"gather_%dx%d.png" % [dims.x,dims.y])==OK,"gather capture")
	daily.show()
	data.left = 0
	data.nodes[1].wait = 0
	data.msg = "今日体力已耗尽"
	app._dispatch_frame(1174,2,data)
	check(markers[2].visible and ui.mines[0].disabled and ui.note.text==data.msg,"respawn and daily limit")
	check(not markers[1].get_node("ReadyRing").visible and markers[1].get_node("Guide").text.contains("体力不足"),"stamina guidance")
	ui.queue_free()
	await process_frame
	check(daily.panel.visible,"return to daily")
	daily.queue_free()
	await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(OUT+"markers_844x390.png")==OK,"marker capture")
	print("mining_verify: %s (%d failures)" % ["PASS" if failures==0 else "FAIL",failures])
	quit(0 if failures==0 else 1)
