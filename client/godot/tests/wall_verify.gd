extends SceneTree

const OUT := "/home/hatch/workspace/mu-game-work/wall-g87/after"
var failures := 0

func check(ok: bool, label: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + label)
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
	app.my_name = "星尘"
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await process_frame
	await process_frame
	world._hud._ensure_hud_phase2()
	var friends = world._hud.open_friends()
	friends.wall.pressed.emit()
	var ui = friends.get_node("WallUI")
	check(not friends.panel.visible and ui.post.disabled,"offline wall opens from friends")
	var rows := []
	var names := ["逐风者","月下白鹿","星尘","无尽长夜","黎明骑士"]
	var notes := ["今晚八点，勇者大陆喷泉旁集合！","冰风谷的雪真美，记得带上回城卷。","终于登上万魔塔第三十层了！","恶魔广场缺一位弓箭手，有人一起吗？","愿每一位勇者都能找到自己的伙伴。"]
	for i in 5:
		rows.append({"id":5-i,"name":names[i],"text":notes[i],"stamp":"06-28 18:%02d" % (56-i*11),"likes":[18,32,7,12,3][i],"mine":i==2,"liked":i==1})
	var data := {"rules":{"postGold":1000,"likeGold":100,"maxChars":20,"dailyPosts":3,"dailyLikes":10},"posts":1,"likes":2,"rows":rows,"msg":""}
	app._dispatch_frame(1228,1,data)
	check(ui.post.disabled and not ui.likes[0].disabled and ui.likes[1].disabled and ui.likes[2].disabled,"empty draft, liked and own states")
	ui.field.text = "明天再战！"
	ui.field.text_changed.emit(ui.field.text)
	check(not ui.post.disabled,"valid draft")
	for dims in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = dims
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		var bounds := Rect2(Vector2.ZERO,Vector2(dims))
		check(bounds.encloses(ui.panel.get_global_rect()),"panel fits " + str(dims))
		for b in ui.panel.get_children():
			check(ui.panel.get_global_rect().encloses(b.get_global_rect()) and b.get_global_rect().size.y >= 44,"target " + b.text)
		var img := root.get_texture().get_image()
		check(img.get_size()==dims and img.save_png(OUT+"/wall_%dx%d.png" % [dims.x,dims.y])==OK,"screenshot " + str(dims))
	ui.next.pressed.emit()
	check(ui.next.disabled and not ui.likes[1].visible,"last page")
	ui.pending = "post"
	data.msg = "金币不足"
	app._dispatch_frame(1228,2,data)
	check(not ui.field.text.is_empty() and ui.status==data.msg,"rejection preserves draft")
	ui.pending = "post"
	data.msg = ""
	data.posts = 3
	data.likes = 10
	app._dispatch_frame(1228,3,data)
	check(ui.field.text.is_empty() and ui.page==0 and ui.likes[0].disabled,"success clears draft and updates quota")
	ui.queue_free()
	await process_frame
	check(friends.panel.visible,"return to friends")
	print("wall_verify: %s (%d failures)" % ["PASS" if failures==0 else "FAIL",failures])
	quit(0 if failures==0 else 1)
