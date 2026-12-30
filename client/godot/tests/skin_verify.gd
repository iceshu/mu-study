extends SceneTree

const OUT := "/home/hatch/workspace/mu-game-work/skin-g75/after/"
var failed := false

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	failed = failed or not ok

func frame() -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw

func tinted(view, tint: String) -> bool:
	for mesh in view._mount.find_children("*", "MeshInstance3D", true, false):
		for i in mesh.mesh.get_surface_count():
			var mat = mesh.get_surface_override_material(i)
			if mat and mat.albedo_color.is_equal_approx(Color(tint)): return true
	return false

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
	var data := {"mount":2,"star":4,"equipped":2,"speed":9.92,"rows":[],"dye":1,"mountTint":"52d9ff","skinDefense":2,"gold":18500,"skins":[],"stable":{"capacity":5},"race":{"next":0}}
	for i in 4:
		data.skins.append({"id":i+1,"name":["霜海流光","赤焰余烬","紫晶幻夜","翡翠森歌"][i],"tint":["52d9ff","ff6047","bc78ff","53edad"][i],"gold":3000<<i,"defense":1 if i<2 else 2,"owned":i<2})
	handler.handle_mount(1127,0,data)
	await frame()
	check(tinted(world._me,"52d9ff"),"local material")
	world._on_aoi_spawn([{"id":70123,"kind":"player","mount":2,"mountStar":4,"mountTint":"ff6047","name":"访客","class":1,"x":52,"y":55}])
	var other = world._entities[70123]
	check(tinted(other,"ff6047") and tinted(world._me,"52d9ff"),"isolated AOI material")
	handler.handle_rider(1128,0,{"id":70123,"mount":2,"star":4,"mountTint":"bc78ff"})
	check(tinted(other,"bc78ff"),"same-tier live dye")
	handler.handle_rider(1128,0,{"id":70123,"mount":2,"star":4})
	check(other.mount_tint == "" and not tinted(other,"bc78ff"),"restore original")
	for size in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = size
		await frame()
		world._hud._mount_button.pressed.emit()
		await frame()
		var ui = world._hud.get_node("MountUI")
		check(ui.dye_tab.visible,"dye available")
		ui.dye_tab.pressed.emit()
		await frame()
		check(Rect2(Vector2.ZERO,Vector2(size)).encloses(ui.panel.get_global_rect()) and ui.buttons.size()==4 and ui.buttons[0].text=="恢复原色" and ui.buttons[1].text=="装扮" and not ui.buttons[2].disabled and ui.buttons[3].disabled,"bounds and gates")
		var image := root.get_texture().get_image()
		check(image.get_size()==size and image.save_png(OUT+"skin-%dx%d.png" % [size.x,size.y])==OK,"capture")
		ui.queue_free()
		await frame()
	world.queue_free()
	await frame()
	print("skin_verify: ","FAIL" if failed else "PASS")
	quit(1 if failed else 0)
