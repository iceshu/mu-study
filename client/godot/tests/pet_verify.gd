extends SceneTree

const OUT := "/home/hatch/workspace/mu-game-work/pet-g211/after/"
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
	var pets := {"collection":{"active":2,"levels":[10,5,0,3],"eggs":2},"bonus":10,"gold":28000,
		"growth":{"gates":[4,7,10],"gains":[5,10,15],"complete":20,"hp":35},
		"rules":{"names":["焰羽","霜翎","暮星","曦光"],"cap":10,"chance":25,"defense":2,"step":3,"feed":800}}
	var data := {"active":1,"stages":[],"rows":[],"pets":pets}
	handler.handle_sprites(1130,0,data)
	await frame()
	var hud = world._hud
	var mounts := {"mount":0,"equipped":2,"gold":28000,"rows":[],"growth":{"gates":[3,6,10],"gains":[5,10,15],"complete":20,"hp":70}}
	for i in 4:
		var star: int = [10,6,3,0][i]
		var row := {"id":i+1,"name":["暮林战马","霜原灵鹿","幽影魔牛","烈日狼王"][i],"star":star,"speed":10*(i+1)+star,"defense":[1,2,3,5][i]+star,"owned":true,"gate":"gold","goal":5000,"requirement":""}
		if star < 10: row.recipe = {"name":"祝福宝石","have":5,"count":star+1,"rate":90-star*8,"gold":2000*(star+1),"pity":5,"failures":0,"failConsume":true}
		mounts.rows.append(row)
	handler.handle_mount(1127,0,mounts)
	check(hud._next_pet()==4 and hud._quick_pet.text=="换宠" and hud._quick_ride.text=="上骑","HUD skips missing pet")
	data.expedition = {"trips":[{"agent":4}]}
	check(hud._next_pet()==1,"skip expedition and wrap")
	data.erase("expedition")
	var me = world._me
	check(me.pet.tier == 2 and me.pet.is_pet and me.companion.tier == 1 and me.pet.position.distance_to(me.companion.position)>1,"distinct companion and pet")
	for size in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = size
		await frame()
		check(hud._quick_pet.visible and hud._quick_ride.visible and not hud._quick_pet.get_global_rect().intersects(hud._quick_ride.get_global_rect()),"quick actions visible")
		var chat = hud.get_node("ChatBox")
		for key in [hud._quick_pet,hud._quick_ride]:
			check(not key.get_global_rect().intersects(chat.get_global_rect()) and not key.get_global_rect().intersects(chat.emote_button.get_global_rect()),"quick action clear of chat")
		check(root.get_texture().get_image().save_png(OUT+"hud-%dx%d.png" % [size.x,size.y])==OK,"hud capture")
		world._hud._sprite_button.pressed.emit()
		await frame()
		var ui = world._hud.get_node("SpriteUI")
		ui.tabs[5].pressed.emit()
		await frame()
		check(Rect2(Vector2.ZERO,Vector2(size)).encloses(ui.panel.get_global_rect()),"panel fits")
		check(ui.buttons.size()==9 and ui.buttons[0].disabled and ui.buttons[2].text.contains("4000") and ui.buttons[3].text=="收回" and not ui.buttons[4].disabled,"cap, fee, follow and hatch")
		check(ui.buttons[5].text.contains("进化") and not hud._quick_pet.visible,"evolution preview and overlay")
		for b in ui.buttons:
			check(ui.panel.get_global_rect().encloses(b.get_global_rect()),"button inside")
		var image := root.get_texture().get_image()
		check(image.get_size()==size and image.save_png(OUT+"pet-%dx%d.png" % [size.x,size.y])==OK,"capture")
		ui.buttons[8].pressed.emit()
		await frame()
		check(ui.pet_batch and ui.buttons[2].text.contains("8800") and not ui.buttons[2].disabled,"batch 5→7, exact quote")
		check(root.get_texture().get_image().save_png(OUT+"batch-%dx%d.png" % [size.x,size.y])==OK,"batch capture")
		pets.gold = 8799
		pets.collection.eggs = 0
		data.expedition = {"trips":[{"agent":4}]}
		ui._update(data)
		await frame()
		check(ui.buttons[2].disabled and ui.buttons[2].text.contains("差 1 ") and ui.buttons[4].disabled and ui.buttons[6].disabled,"shortfall, no egg, away")
		ui.buttons[7].pressed.emit()
		check(not ui.pet_batch and not ui.buttons[2].disabled,"single feed still affordable")
		pets.gold = 28000
		pets.collection.eggs = 2
		data.erase("expedition")
		ui.queue_free()
		await frame()
		hud._mount_button.pressed.emit()
		await frame()
		var stable = hud.get_node("MountUI")
		stable.tab.pressed.emit()
		await frame()
		check(stable.buttons[0].disabled and stable.buttons[1].disabled and not stable.buttons[2].disabled,"star cap and material gates")
		check(root.get_texture().get_image().save_png(OUT+"mount-%dx%d.png" % [size.x,size.y])==OK,"mount capture")
		stable.queue_free()
		await frame()
	pets.collection.active = 0
	handler.handle_sprites(1130,1,data)
	check(me.pet==null and me.companion.tier==1,"pet rest preserves sprite")
	world.queue_free()
	await frame()
	print("pet_verify: ","PASS" if not failures else "FAIL")
	quit(1 if failures else 0)
