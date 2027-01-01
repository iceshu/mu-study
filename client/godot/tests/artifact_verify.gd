extends SceneTree

var failures := 0

func check(ok: bool, label: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + label)
	if not ok: failures += 1

func has_label(panel: Control, value: String) -> bool:
	for child in panel.get_children():
		if child is Label and child.text == value: return true
	return false

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var out := OS.get_environment("ARTIFACT_OUT")
	if out.is_empty(): out = OS.get_user_data_dir()
	DirAccess.make_dir_recursive_absolute(out)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app := root.get_node("GameApp")
	app.offline = true
	app.map_id = "lorencia"
	app.my_entity_id = 1
	app.my_name = "Preview"
	app.my_pos = Vector2i(50,55)
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await process_frame
	await process_frame
	world._hud._ensure_hud_phase2()
	var daily = world._hud.open_daily()
	await process_frame
	var entry: Button = daily.panel.get_node("Artifact")
	check(not entry.get_rect().intersects(daily.panel.get_node("Heist").get_rect()), "daily entry spacing")
	entry.pressed.emit()
	var ui = daily.get_node("ArtifactUI")
	check(not daily.panel.visible and not ui.panel.has_node("Forge"), "offline")
	var s := {"stars":0,"max":5,"attack":4,"defense":2,"equipped":false,"fragments":4,"cost":5,"drop":10,"msg":""}
	app._dispatch_frame(1250,1,s)
	check(ui.panel.get_node("Forge").disabled and ui.panel.get_node("Equip").disabled, "insufficient fragments")
	check(has_label(ui.panel, "还差 1 枚") and has_label(ui.panel, "锻造后 1 星"), "shortfall and first star")
	s.fragments = 5
	app._dispatch_frame(1250,0,s)
	check(not ui.panel.get_node("Forge").disabled and ui.panel.get_node("Forge").text == "合成神器", "combine after drop")
	check(has_label(ui.panel, "锻造后余 0 枚"), "exact cost")
	s.merge({"stars":3,"equipped":true,"fragments":28,"cost":25,"msg":"获得神器碎片 ×1"}, true)
	app._dispatch_frame(1250,2,s)
	check(not ui.panel.get_node("Forge").disabled and ui.panel.get_node("Equip").text == "卸下", "upgrade and unequip")
	check(has_label(ui.panel, "锻造后余 3 枚") and has_label(ui.panel, "属性已生效 · 卸下保留星级"), "balance and persistent equip hint")
	for value in ["+12", "+16", "+4", "+6", "+8", "+2"]:
		check(has_label(ui.panel, value), "stat preview " + value)
	for dims in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = dims
		for frame in 4: await process_frame
		await RenderingServer.frame_post_draw
		check(Rect2(Vector2.ZERO,Vector2(dims)).encloses(ui.panel.get_global_rect()), "fits " + str(dims))
		for c in ui.panel.get_children():
			check(ui.panel.get_global_rect().encloses(c.get_global_rect()) and (not c is Button or c.get_global_rect().size.y >= 44), c.text)
		var img := root.get_texture().get_image()
		check(img.get_size() == dims and img.save_png(out.path_join("artifact_%dx%d.png" % [dims.x,dims.y])) == OK, "saved " + str(dims))
	s.merge({"stars":5,"cost":0,"equipped":false},true)
	app._dispatch_frame(1250,3,s)
	check(ui.panel.get_node("Forge").disabled and not ui.panel.get_node("Equip").disabled, "max stars can equip")
	check(not has_label(ui.panel, "增量") and has_label(ui.panel, "装备后属性生效"), "no next tier at cap")
	ui.panel.get_node("Close").pressed.emit()
	await process_frame
	check(daily.panel.visible, "returns to daily")
	print("artifact_verify: ", "PASS" if failures==0 else "FAIL")
	quit(0 if failures==0 else 1)
