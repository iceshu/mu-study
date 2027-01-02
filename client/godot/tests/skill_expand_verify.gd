extends SceneTree

var failures := 0

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var app = root.get_node("GameApp")
	app.offline = true
	app._clear_skill_levels()
	app.level = 25
	app.inventory.gold = 8500
	app.latest_attrs = {"atk": 95, "matk": 150}
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var output := OS.get_environment("G325_OUT")
	var extras := {1: [103,104], 2: [204,205,206], 3: [304,305], 7: [103,104,205,206]}
	var build = load("res://scripts/ui/skill_build.gd")
	for job in extras:
		app.my_class = job
		var ids := ServerRules.class_skill_ids(job)
		check(ids.filter(func(id): return ServerRules.skill(id).get("ultimate", false)).size() == 1, "one ultimate per kit")
		check(ids.size() == 3 + ServerRules.CLASS_SKILL_ORDER[job].size() + extras[job].size(), "class %d kit" % job)
		check(ids == ServerRules.class_skill_ids(job + (1 if job == 7 else 3)), "promotion inherits skills")
		var ui = load("res://scripts/ui/skills_panel.gd").new()
		root.add_child(ui)
		var start: int = ServerRules.CLASS_SKILL_ORDER[job].size()
		var scroll: ScrollContainer = ui.rows.get_parent()
		for i in extras[job].size():
			var id: int = extras[job][i]
			var body: Control = ui.rows.get_child(start + i).get_child(0)
			check(id in ids and body.get_child(0).texture != null, "icon %d" % id)
			check(body.get_child(1).get_child(0).get_child(-1).text.begins_with(ServerRules.skill_name(id)), "row %d" % id)
			var button: Button = body.get_child(-1).get_child(0)
			check(button.disabled == (id == 206) and str(ServerRules.skill_learn_gold(id)) in button.text, "gate %d" % id)
		if not output.is_empty() and job != 7:
			for dims in [Vector2i(1280,720), Vector2i(844,390)]:
				root.size = dims
				for frame in 6: await process_frame
				for i in range(0, extras[job].size(), 1 if dims.x == 844 else 3):
					var row: Control = ui.rows.get_child(start + i)
					scroll.scroll_vertical = int(row.position.y)
					await process_frame
					await RenderingServer.frame_post_draw
					check(scroll.get_global_rect().encloses(row.get_global_rect()), "visible row %s %d" % [dims, extras[job][i]])
					var image := root.get_texture().get_image()
					check(image.get_size() == dims and image.save_png(output + "/skills-%d-%dx%d.png" % [extras[job][i],dims.x,dims.y]) == OK, "capture")
		ui.free()
		for id in extras[job]:
			app.skill_levels[id] = 1
			var bar: Array = build.order(job, 0)
			check(bar.size() == 4 and id in bar, "learned extra on bar %d" % id)
			app.skill_levels.erase(id)
	print("skill_expand_verify: %d failures" % failures)
	quit(1 if failures else 0)
