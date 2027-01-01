extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app = root.get_node("GameApp")
	app.offline = true
	app.my_class = 2
	var skills = load("res://scripts/ui/skills_panel.gd").new()
	root.add_child(skills)
	await process_frame
	skills.find_child("SkillPresetEntry", true, false).pressed.emit()
	var ui = skills.get_node("SkillPresetUI")
	var data := {"ok": true, "bar": [201,202,203,0], "rows": [
		{"bar": [201,202,203,0], "masks": [15,5,0,0], "active": true},
		{"bar": [202,203,201,0], "masks": [11,0,5,0]},
		{"bar": [0,0,0,0], "masks": [0,0,0,0]}]}
	app._dispatch_frame(1224, 0, data)
	if not ui.swaps[0].disabled or ui.swaps[1].disabled or not ui.swaps[2].disabled:
		quit(1)
		return
	for dims in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = dims
		for i in 6: await process_frame
		await RenderingServer.frame_post_draw
		if not Rect2(Vector2.ZERO, Vector2(dims)).encloses(ui.panel.get_global_rect()):
			quit(1)
			return
		var dir := OS.get_environment("G83_OUT")
		if not dir.is_empty():
			if root.get_texture().get_image().save_png(dir + "/skillpreset-%dx%d.png" % [dims.x,dims.y]) != OK:
				quit(1)
				return
	ui.slots[0].pressed.emit()
	ui.slots[1].pressed.emit()
	if ui.draft[0] != 202 or ServerRules.slot_skill_id(2,1) != 201:
		quit(1)
		return
	ui.saves[0].pressed.emit()
	if not ui._dirty() or ui.saves[0].text != "确认覆盖" or ui.busy:
		quit(1)
		return
	ui.swaps[1].pressed.emit()
	if ui.swaps[1].text != "确认切换" or ui.saves[0].text != "覆盖保存":
		quit(1)
		return
	ui.swaps[1].pressed.emit() # Offline rejection must keep the edited order.
	if not ui._dirty() or ui.draft[0] != 202 or not ui.state.msg.contains("连接"):
		quit(1)
		return
	app._dispatch_frame(1042, 0, {"bar":ui.draft, "skills":[]})
	if ServerRules.slot_skill_id(2,1) != 202:
		quit(1)
		return
	app._clear_skill_levels()
	if ServerRules.slot_skill_id(2,1) != 201:
		quit(1)
		return
	print("PASS: preset editor, bounds, server order and logout reset")
	quit()
