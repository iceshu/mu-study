extends SceneTree

const OUT := "/home/hatch/workspace/mu-game-work/fishing2-g271/after/"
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
	daily.panel.get_node("Fishing").pressed.emit()
	var ui = daily.get_node("FishingUI")
	var data := {"msg":"","near":true,"spot":"勇者大陆·喷泉  (52, 55)","left":13,"level":5,"rod":2,"progress":2,"goal":4,"cost":3000,"elapsed":0,"open":0,"end":0,"bonus":10,"seconds":600,"food":0,"best":[780,2248,5010,12170],"stock":[4,2,0,1],"species":[{"Name":"银鳞鲫","Price":150},{"Name":"蓝尾鳟","Price":320},{"Name":"赤金鲤","Price":600},{"Name":"星辉鲟","Price":1200}],"board":[{"rank":1,"name":"霜月","best":13270},{"rank":2,"name":"星河","best":12170},{"rank":3,"name":"风之旅人","best":9370}]}
	data.merge({"cap":20,"odds":[4608,2880,1248,864],"chestPct":4,"chestGold":5000})
	for i in 4:
		data.species[i].Min = [150,600,1800,4200][i]
		data.species[i].Max = [850,2400,5800,13500][i]
	for dims in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = dims
		var far := data.duplicate(true)
		far.merge({"near":false,"distance":-1,"radius":2,"open":0,"end":0,"elapsed":0},true)
		far.best[0] = 0
		far.stock[0] = 0
		app._dispatch_frame(1172,1,far.duplicate(true))
		check(ui.guidance.text.contains("换地图") and not ui.cast.disabled and ui.cast.text.contains("刷新"),"off-map refresh")
		far.distance = 17
		app._dispatch_frame(1172,1,far)
		await process_frame
		await RenderingServer.frame_post_draw
		check(ui.guidance.text.contains("17 格") and ui.guidance.text.contains("2 格"),"distance and cast radius")
		check(ui.collection.text.contains("3 / 4") and ui.records[0].text.contains("未收集") and ui.ranges[0].text.contains("850"),"collection counts sold-out records, not stock")
		check(root.get_texture().get_image().save_png(OUT+"spot_%dx%d.png" % [dims.x,dims.y])==OK,"spot capture")
		var empty := data.duplicate(true)
		empty.merge({"left":0,"end":0,"msg":"钓到银鳞鲫"},true)
		app._dispatch_frame(1172,1,empty)
		check(ui.cast.disabled and ui.quota.text.contains("零点") and ui.note.text.contains("银鳞鲫"),"limit remains visible alongside result")
		for active in [false,true]:
			data.left = 0 if active else 13
			data.open = 1550 if active else 0
			data.end = 2300 if active else 0
			data.elapsed = 1560 if active else 0
			app._dispatch_frame(1172,1,data.duplicate(true))
			await process_frame
			await RenderingServer.frame_post_draw
			check(Rect2(Vector2.ZERO,Vector2(dims)).encloses(ui.panel.get_global_rect()),"fits viewport")
			check(ui.info.text.contains("/ 20") and (not active or ui.quota.text.contains("最后")),"server cap and last reel")
			check(ui.ranges[3].text.contains("8.64%") and ui.chest.text.contains("5000"),"catch and chest preview")
			check(ui.ranks[0].text.contains("霜月") and ui.records[3].text.contains("12170"),"records and leaderboard")
			check(ui.sales[2].disabled and ui.meals[1].disabled==active and ui.upgrade.disabled==active,"stock and cast gates")
			check(ui.cursor.visible==active and not ui.cast.disabled and (not active or ui.note.text.contains("咬钩")),"timing window")
			var img := root.get_texture().get_image()
			check(img.get_size()==dims and img.save_png(OUT+"%s_%dx%d.png" % ["cast" if active else "records",dims.x,dims.y])==OK,"capture")
	ui.queue_free()
	await process_frame
	check(daily.panel.visible,"return to daily")
	print("fishing_verify: %s (%d failures)" % ["PASS" if failures==0 else "FAIL",failures])
	quit(0 if failures==0 else 1)
