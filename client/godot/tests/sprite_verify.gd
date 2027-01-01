extends SceneTree

const OUT := "/home/hatch/workspace/mu-game-work/sprite2-g264/after/"
var failed := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok: failed += 1

func frame() -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw

func capture(tag: String) -> void:
	var image := root.get_texture().get_image()
	check(image.get_size() == root.size and image.save_png(OUT + tag + "-%dx%d.png" % [root.size.x,root.size.y]) == OK, tag)

func run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app := root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_name = "暮星"
	app.my_class = 1
	app.map_id = "lorencia"
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await frame()
	var handler = load("res://scripts/net/handlers/world.gd").new(app)
	var data := {"active":2,"cap":20,"radius":2,"rows":[],"stage":1,
		"stages":[{"level":5,"gems":1},{"level":10,"gems":2},{"level":20,"gems":4}],
		"eggs":3,"essence":32,"price":8,"brood":1,"baby":0,"grade":0,"yield":0,
		"bless":5,"gold":4200,"essenceCap":9999,"seconds":900,"left":365,"instant":5000,"incubating":true}
	for i in 4:
		data.rows.append({"id":i+1,"name":["烬羽","霜盾","星语","流金"][i],"goal":[3000,5,20,3][i],"requirement":["3000 金币","万魔塔通关 5 层","竞技场胜后前 20 名","成就 · 独当一面"][i],"level":[20,8,0,0][i],"gold":4800,"gems":1,"quality":[3,2,1,1][i],"stage":[2,1,0,0][i],"bonus":[28,14,6,1][i],"ready":i<3})
	handler.handle_sprites(1130,0,data)
	var me = world._me
	var camera: Camera3D = world.camera_rig.get_node("Camera3D")
	world.camera_rig.set_process(false)
	world.camera_rig.target = null
	var focus: Vector3 = me.global_position + Vector3.UP * 1.45
	camera.global_position = focus + Vector3(-6,3,3)
	camera.look_at(focus)
	await frame()
	var height: float = me.companion.position.y
	await frame()
	check(me.companion.stage == 1 and me.companion.tier == 2 and me.companion.position.y != height and me.companion.creature.player != null and me.companion.creature.player.is_playing(),"hover and active tier")
	for size in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = size
		await frame()
		await capture("sprite")
		world._hud._sprite_button.pressed.emit()
		await frame()
		var ui = world._hud.get_node("SpriteUI")
		check(Rect2(Vector2.ZERO,Vector2(size)).encloses(ui.panel.get_global_rect()) and ui.buttons.size()==5 and ui.buttons[4].disabled,"panel bounds and gates")
		await capture("panel")
		for i in [1,2,3]:
			ui.tabs[i].pressed.emit()
			await frame()
			for b in ui.buttons: check(ui.panel.get_global_rect().encloses(b.get_global_rect()),"action fits")
			if i == 1:
				check(ui._evolution_preview(data.rows[0],false)=="攻击 +28% → +30%" and ui._evolution_preview(data.rows[3],false)=="自动拾取 +1 格 → +2 格","stage bonuses and units")
				check(not ui.buttons[0].disabled and ui.buttons[1].text=="还差 2 级" and ui.buttons[2].disabled,"level and unlock gates")
			if i == 2:
				check(ui.buttons[0].disabled and ui.buttons[0].text=="还差 800 金币","instant fee shortfall")
			await capture(["","evolution","nursery","shop"][i])
		ui.tabs[1].pressed.emit()
		var scarce := data.duplicate(true)
		scarce.bless = 1
		scarce.rows[1].stage = 3
		ui._update(scarce)
		check(ui.buttons.size()==3 and ui.buttons[0].disabled and ui.buttons[0].text=="缺 3 颗祝福","gem gate and max stage")
		await frame()
		await capture("shortfall")
		scarce.erase("bless")
		ui._update(scarce)
		check(not ui.buttons[0].disabled,"legacy snapshot defers inventory check")
		ui.tabs[2].pressed.emit()
		var egg := data.duplicate(true)
		egg.left = 0
		ui._update(egg.duplicate(true))
		check(ui.buttons[0].text=="免费破壳","free after timer")
		egg.incubating = false
		egg.baby = 2
		for grade in [3,2]:
			egg.grade = grade
			egg["yield"] = grade*4
			ui._update(egg.duplicate(true))
			await frame()
			check(ui.buttons[0].disabled == (grade==2) and not ui.buttons[1].disabled,"only adopt higher quality")
			await capture("upgrade" if grade==3 else "duplicate")
		check(ui._hatch_preview(egg.rows[1],3)=="防御 +14% → +15%","upgrade holds level and stage")
		check(ui._hatch_preview(egg.rows[3],2)=="收养后   自动拾取 +1 格" and ui._hatch_preview(egg.rows[3],3)=="收养后   自动拾取 +2 格","pickup rounds down")
		egg.essence = 9992
		ui._update(egg.duplicate(true))
		check(ui.buttons[1].disabled,"release would overflow")
		egg.essence = 9991
		ui._update(egg.duplicate(true))
		check(not ui.buttons[1].disabled,"release fits exactly")
		egg.baby = 0
		egg.eggs = 0
		ui._update(egg)
		check(ui.buttons[0].disabled,"no eggs")
		ui.queue_free()
		await frame()
	world._on_aoi_spawn([{"id":70123,"kind":"player","sprite":3,"name":"访客","class":1,"x":52,"y":55}])
	check(world._entities[70123].companion.tier==3,"AOI spawn")
	handler.handle_companion(1131,0,{"id":70123,"sprite":4,"stage":3})
	check(world._entities[70123].companion.tier==4 and world._entities[70123].companion.stage==3 and me.companion.tier==2,"AOI switch")
	world.queue_free()
	await frame()
	print("sprite_verify: ","PASS" if not failed else "FAIL")
	quit(1 if failed else 0)
