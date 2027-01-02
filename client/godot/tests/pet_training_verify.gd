extends SceneTree

const OUT := "/home/hatch/workspace/mu-game-work/pet2-mech-g365/after/"
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ",label)
	if not ok: failures += 1

func frame() -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw

func run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app := root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_name = "暮星"
	app.map_id = "lorencia"
	var backdrop := ColorRect.new()
	backdrop.color = Color("243343")
	root.add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var p := {"active":2,"levels":[10,7,4,3],"eggs":2,"serial":8,"lineage":[0,1,1,0],"skills":[1,0,2,3],"books":[1,0,2],
		"ladder":{"points":96,"replay":"对 风铃 胜 · 烈牙书 +1 · 4轮 · 余血 26 : 0 · 积分 +24"}}
	var a := {"price":6000,"limit":99,"names":["烈牙","铁甲","甘泉"],"left":3,"rank":2,"ticket":42,
		"rival":{"name":"落雪","id":1,"level":8,"skill":3},"top":[{"name":"落雪","id":1,"points":120},{"name":"暮星","id":2,"points":96},{"name":"风铃","id":4,"points":72}]}
	var pets := {"collection":p,"training":a,"bonus":13,"gold":28000,"attack":9,"stage":2,"heal":21,
		"growth":{"gates":[4,7,10],"gains":[5,10,15],"complete":20,"hp":45},
		"rules":{"names":["焰羽","霜翎","暮星","曦光"],"cap":10,"chance":25,"defense":2,"step":3,"feed":800,"cooldown":30}}
	var data := {"active":1,"stages":[],"rows":[],"pets":pets}
	load("res://scripts/net/handlers/world.gd").new(app).handle_sprites(1130,0,data)
	await frame()
	var ui = load("res://scripts/ui/sprite_ui.gd").new()
	root.add_child(ui)
	await frame()
	ui.tabs[5].pressed.emit()
	for size in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = size
		await frame()
		for page in 4:
			if page == 1: ui.buttons[0].pressed.emit()
			elif page > 1: ui.buttons[page].pressed.emit()
			await frame()
			check(ui.pet_page==page and Rect2(Vector2.ZERO,Vector2(size)).encloses(ui.panel.get_global_rect()),"page fits")
			for b in ui.buttons:
				check(ui.panel.get_global_rect().encloses(b.get_global_rect()),"button fits: "+b.text)
			if page==1: check(not ui.buttons[5].disabled and ui.buttons[7].disabled,"breeding level gate")
			if page==2: check(not ui.buttons[6].disabled and ui.buttons[8].disabled,"book stock gate")
			if page==3: check(not ui.buttons[5].disabled,"mirror challenge")
			var image := root.get_texture().get_image()
			check(image.get_size()==size and image.save_png(OUT+"%s-%d.png" % [["collection","breed","books","ladder"][page],size.x])==OK,"capture")
		ui.buttons[0].pressed.emit()
	a.left = 0
	ui.buttons[0].pressed.emit()
	ui.buttons[3].pressed.emit()
	check(ui.buttons[5].disabled,"daily cap")
	p.active = 0
	ui._update(data)
	check(ui.buttons.size()==5,"no follower blocks actions")
	ui.queue_free()
	backdrop.queue_free()
	await frame()
	print("pet_training_verify: ","PASS" if not failures else "FAIL")
	quit(1 if failures else 0)
