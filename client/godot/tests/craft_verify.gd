extends SceneTree

const OUT := "/home/hatch/workspace/mu-game-work/craft3-mech-g371/after/"
var failures := 0

func check(ok: bool, text: String) -> void:
	print(("PASS: " if ok else "FAIL: ")+text)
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
	daily.panel.get_node("Craft").pressed.emit()
	var ui = daily.get_node("CraftUI")
	var herbs := {"name":"药草","source":"家园","have":9,"need":4}
	var fish := {"name":"银鳞鲫","source":"钓鱼","have":3,"need":2}
	var data := {"level":3,"progress":2,"goal":4,"msg":"","quality":"","recipes":[
		{"id":1,"item":35,"name":"铜戒指","level":1,"success":92,"crit":14,"desc":"随机卓越属性 ×1 · 暴击 ×2","costs":[{"name":"赤铜矿","have":2,"need":5},herbs]},
		{"id":2,"item":101,"name":"治疗药水","level":1,"success":100,"crit":22,"desc":"产出 ×4 · 暴击产量翻倍","costs":[herbs,fish]},
		{"id":3,"item":0,"name":"鲜鱼药膳","level":2,"success":96,"crit":16,"desc":"立即食用 · 技能伤害 +10% / 1200 秒","costs":[herbs,{"name":"蓝尾鳟","have":1,"need":1}]},
		{"id":4,"item":204,"name":"生命宝石","level":3,"success":83,"crit":8,"desc":"产出 ×1 · 暴击产量翻倍","costs":[{"name":"秘银矿","source":"挖矿","have":16,"need":6},herbs,fish]},
		{"id":5,"item":36,"name":"银戒指","level":4,"success":76,"crit":15,"desc":"随机卓越属性 ×1 · 暴击 ×2","costs":[herbs]}]}
	data.jobs = [
		{"id":1,"name":"采集矿石或药草","progress":3,"goal":3,"claimed":true,"reward":"药草 ×2"},
		{"id":2,"name":"成功打造任意配方","progress":1,"goal":1,"claimed":false,"reward":"赤铜矿 ×5"},
		{"id":3,"name":"成功打造装备","progress":1,"goal":2,"claimed":false,"reward":"幻彩晶核 ×1"}]
	app._dispatch_frame(1176,1,JSON.parse_string(JSON.stringify(data)))
	ui.job_tab.pressed.emit()
	check(ui.claims[0].disabled and not ui.claims[1].disabled and ui.claims[2].disabled,"claimed / ready / locked")
	for dims in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = dims
		await process_frame
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png(OUT+"jobs_%dx%d.png" % [dims.x,dims.y])==OK,"job capture")
	ui.rows[0].pressed.emit()
	check(not ui.jobs_open and ui.make.visible,"recipe exits jobs")
	check(ui.make.disabled and ui.make.text=="材料不足","short stock")
	ui.rows[4].pressed.emit()
	check(ui.make.disabled and ui.make.text.contains("解锁"),"level gate")
	ui.rows[3].pressed.emit()
	check(not ui.make.disabled and ui.costs[2].text==fish.name,"eligible recipe")
	ui.plus.pressed.emit()
	check(ui.batch==2 and ui.make.disabled and ui.gaps[2].text=="缺 1" and ui.sources[2].text=="钓鱼","batch material tracker")
	for dims in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = dims
		await process_frame
		await RenderingServer.frame_post_draw
		check(Rect2(Vector2.ZERO,Vector2(dims)).encloses(ui.panel.get_global_rect()),"panel fits")
		for child in ui.panel.get_children():
			check(ui.panel.get_global_rect().encloses(child.get_global_rect()),"fits: "+child.name)
		var img := root.get_texture().get_image()
		check(img.get_size()==dims and img.save_png(OUT+"craft_%dx%d.png" % [dims.x,dims.y])==OK,"capture")
	ui.maximum.pressed.emit()
	check(ui.batch==1 and not ui.make.disabled,"maximum by limiting ingredient")
	ui.make.pressed.emit()
	data.msg = "暴击打造 · 生命宝石 ×2"
	data.quality = "critical"
	fish.have = 1
	app._dispatch_frame(1176,2,data)
	check(ui.busy and ui.make.disabled and ui.note.text!=data.msg,"await animation")
	await create_timer(1.2).timeout
	check(not ui.busy and ui.bar.value==100 and ui.note.text==data.msg and ui.make.disabled,"result and updated stock")
	fish.have = 6
	data.msg = ""
	data.quality = ""
	app._dispatch_frame(1176,3,data)
	ui.maximum.pressed.emit()
	check(ui.batch==2,"maximum by herbs")
	ui.make.pressed.emit()
	data.quality = "fail"
	data.msg = "打造失败"
	herbs.have = 5
	app._dispatch_frame(1176,4,data)
	await create_timer(1.1).timeout
	check(ui.busy and ui.completed==1,"failure consumes one attempt and continues")
	data.quality = "normal"
	data.msg = "打造成功"
	herbs.have = 1
	app._dispatch_frame(1176,5,data)
	await create_timer(1.1).timeout
	check(not ui.busy and ui.completed==2 and ui.successes==1 and ui.make.disabled,"batch summary and exhaustion")
	ui.queue_free()
	await process_frame
	check(daily.panel.visible,"return to daily")
	print("craft_verify: %s (%d failures)" % ["PASS" if failures==0 else "FAIL",failures])
	quit(0 if failures==0 else 1)
