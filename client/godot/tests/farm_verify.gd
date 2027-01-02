extends SceneTree

var out := OS.get_environment("FARM_OUT")
var failures := 0

class FarmClient extends MirClient:
	var requests := []
	func is_open() -> bool:
		return true
	func send_cmd(cmd: int, payload: Variant = {}, _seq: int = -1) -> int:
		requests.append([cmd, payload.action, payload.peer, payload.plot])
		return requests.size()

func check(ok: bool, text: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + text)
	if not ok: failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	if out.is_empty(): out = "user://farm"
	DirAccess.make_dir_recursive_absolute(out)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app := root.get_node("GameApp")
	app.offline = true
	app.map_id = "lorencia"
	app.my_entity_id = 1
	app.my_name = "Preview"
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await process_frame
	await process_frame
	world._hud._ensure_hud_phase2()
	var daily = world._hud.open_daily()
	daily.panel.get_node("Farm").pressed.emit()
	var ui = daily.get_node("FarmUI")
	var plots := []
	for i in 10:
		plots.append({"seed":[1,2,0,3,2,3,1,0,1,2][i], "ready":[950,1400,0,1900,1020,900,1090,0,990,1250][i], "watered":i == 4, "thief":""})
	var data := {"plots":plots,"now":1000,"level":3,"xp":2,"goal":6,"peer":"","friends":["星辰"],"gold":25480,"herbs":17,"seeds":[5,3,2],"expand":2000,"food":8,"potion":2,"drop":20,"bonus":10,"seconds":600,"until":0,"notice":"","left":3,"crops":[{"name":"月露草","price":30,"grow":180,"yield":3},{"name":"星辉花","price":65,"grow":600,"yield":8},{"name":"赤焰果","price":120,"grow":1800,"yield":18}]}
	data.plots[0].thief = "星辰"
	data.merge({"friendship":12,"exchangeCost":6,"exchangeHerbs":5,"season":{}})
	app._dispatch_frame(1158, 1, data)
	check(ui.actions.slice(0, 5) == ["harvest","water","plant","water",""] and ui.actions[10] == "expand", "growth actions")
	ui.seed.pressed.emit()
	check(ui.selected == 1 and not ui.buy.disabled, "seed selection")
	check(ui._plant_hint().contains("星辉花") and ui._plant_hint().contains("2 块"), "selected crop and available plots")
	check(ui.harvest_all.text.contains("+23"), "net harvest excludes picked herb and growing crops")
	data.level = 1
	app._dispatch_frame(1158, 1, data)
	check(ui.tiles[2].disabled and ui.buy.disabled and ui._plant_hint().contains("等级"), "locked crop")
	data.level = 3
	data.gold = 10
	data.seeds[1] = 0
	app._dispatch_frame(1158, 1, data)
	check(ui.tiles[2].disabled and ui.buy.disabled and ui.buy.text.contains("55") and ui._plant_hint().contains("换种"), "missing seeds and gold shortfall")
	data.gold = 25480
	data.seeds[1] = 3
	app._dispatch_frame(1158, 1, data)
	data.crops.append_array([{"name":"月星兰","price":0,"grow":600,"yield":16},{"name":"炎星莲","price":0,"grow":1800,"yield":36}])
	data.seeds.append_array([0,1])
	data.doubleBreed = true
	ui.seed.pressed.emit()
	ui.seed.pressed.emit()
	check(ui.selected == 3 and ui.buy.text.contains("杂交") and ui.tiles[2].disabled, "cross needs breeding before planting")
	ui.seed.pressed.emit()
	check(ui.actions[2] == "plant" and ui.buy.text.contains("×2"), "rare seed and active room")
	data.plots[1].seed = 4
	data.plots[1].extra = 2
	check(ui._net_yield(data.plots[1]) == 18, "room buff counted")
	data.crops.append({"name":"曙光芙蓉","price":0,"grow":2700,"yield":88})
	data.seeds.append(0)
	data.pollen = 0
	ui.seed.pressed.emit()
	check(ui.buy.disabled and ui.buy.text.contains("Lv.4"), "advanced cross level")
	data.level = 4
	app._dispatch_frame(1158, 1, data)
	check(ui.buy.disabled and ui.buy.text.contains("花粉"), "tea pollen needed")
	data.pollen = 2
	app._dispatch_frame(1158, 1, data)
	check(ui.buy.disabled, "rare parent needed")
	data.seeds[3] = 1
	app._dispatch_frame(1158, 1, data)
	check(not ui.buy.disabled and ui._plant_hint().contains("炎星莲"), "second generation cross")
	for dims in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = dims
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		var bounds := Rect2(Vector2.ZERO, Vector2(dims))
		check(bounds.encloses(ui.panel.get_global_rect()), "panel fits " + str(dims))
		for b in ui.panel.get_children():
			check(bounds.encloses(b.get_global_rect()) and b.get_global_rect().size.y >= 44, "touch target " + b.text)
		var img := root.get_texture().get_image()
		check(img.get_size() == dims and img.save_png(out + "/farm_%dx%d.png" % [dims.x,dims.y]) == OK, "saved " + str(dims))
	ui.seed.pressed.emit()
	data.plots[0].thief = ""
	data.peer = "星辰"
	app._dispatch_frame(1158, 2, data)
	check(ui.actions[0] == "steal" and ui.tiles[1].disabled and not ui.buy.visible, "friend access")
	data.left = 0
	app._dispatch_frame(1158, 3, data)
	check(ui.tiles[0].disabled, "daily cap")
	var original = app.client
	var capture := FarmClient.new()
	app.client = capture
	app.offline = false
	ui._harvest_all()
	check(not ui.harvest_all.visible and capture.requests.is_empty(), "no friend batch")
	data.plots[0].thief = "星辰"
	data.peer = ""
	app._dispatch_frame(1158, 4, data)
	ui.stamp -= 20000
	ui._process(0.0)
	check(ui.clock >= 1020 and ui.harvest_all.text.contains("+31") and ui.actions[4] == "harvest" and not ui.harvest_all.disabled, "local maturity without polling")
	ui.harvest_all.pressed.emit()
	ui._harvest_all()
	check(ui.busy and ui.harvest_all.disabled and capture.requests == [[1157,"harvest","",0]], "only one request in flight")
	data.now = 1020
	data.plots[0].seed = 0
	app._dispatch_frame(1158, 5, data)
	check(capture.requests.size() == 2 and capture.requests.back() == [1157,"harvest","",4], "continue after confirmed harvest")
	data.msg = "死亡或交易期间无法操作"
	app._dispatch_frame(1158, 6, data)
	check(not ui.busy and ui.message == data.msg and capture.requests.size() == 2, "stop on rejected harvest")
	data.msg = "药草 +1"
	ui.harvest_all.pressed.emit()
	for i in [4,5,8]:
		check(capture.requests.back() == [1157,"harvest","",i], "mature plot %d" % i)
		data.herbs += ui._net_yield(data.plots[i])
		data.plots[i].seed = 0
		app._dispatch_frame(1158, 7, data)
	check(not ui.busy and ui.harvest_all.disabled and capture.requests.size() == 5 and ui.message.contains("+29"), "batch reports actual herb gain")
	data.now = 2000
	app._dispatch_frame(1158, 8, data)
	ui.harvest_all.pressed.emit()
	app._dispatch_frame(1158, 9, {"msg":"家园暂不可用"})
	check(not ui.busy and ui.harvest_queue.is_empty() and capture.requests.size() == 6, "stop on missing farm state")
	app.client = original
	app.offline = true
	ui.queue_free()
	await process_frame
	check(daily.panel.visible, "daily restored")
	print("farm_verify: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)
