extends SceneTree

var failures := 0

func check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1280,720)
	var app = root.get_node("GameApp")
	app.offline = true
	app.my_class = 2
	app.level = 50
	app.inventory.gold = 18500
	var t := {"class":2,"revision":8,"available":2,"spent":8,"cost":4000,"nodes":[],"masteries":[]}
	var titles := ["引火","聚能","星陨","冰甲","寒心","结界","奥泉","法印","焚天"]
	var effects := ["魔攻 +4","魔力 +24","魔攻 +7","防御 +3","生命 +22","魔防 +6","魔力 +48","魔防 +7","魔攻 +12"]
	for i in 6:
		t.nodes.append({"name":titles[i],"effect":effects[i],"rank":[3,2,2,1,0,0][i],"max":3,"locked":i>3})
	for i in 3:
		t.masteries.append({"name":titles[i+6],"effect":effects[i+6],"max":4*(i+1),"locked":i==2})
	app._dispatch_frame(1042,0,{"skills":[],"talents":t})
	var panel = load("res://scripts/ui/skills_panel.gd").new()
	root.add_child(panel)
	await process_frame
	panel.find_child("TalentEntry",true,false).pressed.emit()
	var tree = panel.get_node("TalentPanel")
	var out := OS.get_environment("MU_VERIFY_OUT")
	for screen in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = screen
		for i in 6:
			await process_frame
		await RenderingServer.frame_post_draw
		check(Rect2(Vector2.ZERO,Vector2(screen)).encloses(tree.body.get_global_rect()),"tree bounds %s" % screen)
		check(tree.find_child("Talent1",true,false).disabled and tree.find_child("Talent5",true,false).disabled,"locked / maxed")
		var add: Button = tree.find_child("Talent2",true,false)
		check(not add.disabled and add.size.y>=44,"available")
		add.pressed.emit()
		check(not tree.pending and app.talent_tree.spent==8,"no offline allocation")
		if not out.is_empty():
			var image := root.get_texture().get_image()
			check(image.get_size()==screen and image.save_png(out.path_join("talents-%d.png" % screen.x))==OK,"save")
	tree.find_child("ResetTalents",true,false).pressed.emit()
	check(tree.find_child("ConfirmReset",true,false).text.contains("4000"),"quoted confirmation")
	app._dispatch_frame(1042,0,{"skills":[],"talents":t})
	check(not tree.confirming,"stale confirmation cleared")
	app._clear_skill_levels()
	check(app.talent_tree.is_empty(),"logout")
	print("talent_verify: %d failures" % failures)
	quit(1 if failures else 0)
