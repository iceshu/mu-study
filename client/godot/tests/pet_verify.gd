extends SceneTree

const OUT := "/home/hatch/workspace/mu-game-work/pet-g90/after/"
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
	app.my_class = 1
	app.map_id = "lorencia"
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await frame()
	var handler = load("res://scripts/net/handlers/world.gd").new(app)
	var pets := {"collection":{"active":2,"levels":[10,5,0,1],"eggs":2},"bonus":10,
		"rules":{"names":["焰羽","霜翎","暮星","曦光"],"cap":10,"defense":2,"step":3,"feed":800}}
	var data := {"active":1,"stages":[],"rows":[],"pets":pets}
	handler.handle_sprites(1130,0,data)
	await frame()
	var me = world._me
	check(me.pet.tier == 2 and me.pet.is_pet and me.companion.tier == 1 and me.pet.position.distance_to(me.companion.position)>1,"distinct companion and pet")
	for size in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = size
		await frame()
		world._hud._sprite_button.pressed.emit()
		await frame()
		var ui = world._hud.get_node("SpriteUI")
		ui.tabs[5].pressed.emit()
		await frame()
		check(Rect2(Vector2.ZERO,Vector2(size)).encloses(ui.panel.get_global_rect()),"panel fits")
		check(ui.buttons.size()==7 and ui.buttons[0].disabled and ui.buttons[2].text.contains("4000") and ui.buttons[3].text=="收回" and not ui.buttons[4].disabled,"cap, fee, follow and hatch")
		for b in ui.buttons:
			check(ui.panel.get_global_rect().encloses(b.get_global_rect()),"button inside")
		var image := root.get_texture().get_image()
		check(image.get_size()==size and image.save_png(OUT+"pet-%dx%d.png" % [size.x,size.y])==OK,"capture")
		ui.queue_free()
		await frame()
	pets.collection.active = 0
	handler.handle_sprites(1130,1,data)
	check(me.pet==null and me.companion.tier==1,"pet rest preserves sprite")
	world.queue_free()
	await frame()
	print("pet_verify: ","PASS" if not failures else "FAIL")
	quit(1 if failures else 0)
