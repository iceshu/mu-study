extends SceneTree

var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok: failures += 1

func frame() -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() else ProjectSettings.globalize_path("user://class_advance")
	DirAccess.make_dir_recursive_absolute(out)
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
	world._hud._ensure_hud_phase2()
	await frame()
	var panel = world._hud.get_node("CharacterPanel")
	var a := {"tier":1,"kills":0,"badge":"◆1·铁卫","stages":[
		{"level":30,"goal":20,"percent":5,"title":"铁卫"},
		{"level":100,"goal":80,"percent":12,"title":"苍银骑士"},
		{"level":200,"goal":200,"percent":20,"title":"荣光统领"}]}
	var attrs := {"advance":a,"level":99,"power":7612,"rebirth":0}
	app._dispatch_frame(1024,0,attrs)
	panel.open()
	await frame()
	check(panel.advance.is_visible_in_tree() and not panel.advance.get_global_rect().intersects(panel.entry.get_global_rect()),"separate entry")
	panel.advance.pressed.emit()
	check(panel.trial and panel.action.disabled and panel.action.text.contains("100"),"level gate")
	attrs.level = 127
	for vp in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = vp
		await frame()
		panel._layout()
		for kills in [52,80]:
			a.kills = kills
			app._dispatch_frame(1024,0,attrs)
			await frame()
			check(panel.action.disabled == (kills < 80),"progress / ready")
			check(Rect2(Vector2.ZERO,Vector2(vp)).encloses(panel.get_global_rect()),"fits %s" % vp)
			var img := root.get_texture().get_image()
			check(img.get_size() == vp and img.save_png(out.path_join("trial-%d-%dx%d.png" % [kills,vp.x,vp.y])) == OK,"capture")
	a.tier = 3
	a.kills = 0
	a.badge = "◆3·荣光统领"
	app._dispatch_frame(1024,0,attrs)
	await frame()
	check(panel.action.disabled and panel.action.text == "已达巅峰","max")
	check(world._me.plate_title.contains(a.badge),"badge")
	panel.back.pressed.emit()
	check(panel.advance.visible and not panel.trial,"back")
	world.queue_free()
	await frame()
	print("class_advance_verify: ","PASS" if not failures else "FAIL")
	quit(int(failures > 0))
