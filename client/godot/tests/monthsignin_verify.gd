extends SceneTree

const OUT := "/home/hatch/workspace/mu-game-work/month2-g122/after"
var failures := 0

func check(ok: bool, message: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + message)
	if not ok: failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app := root.get_node("GameApp")
	var daily = load("res://scripts/ui/daily_ui.gd").new()
	root.add_child(daily)
	var data := {"date":"2026-12-31", "points":30, "tasks":[], "chests":[], "signin":[1,2,3,4,5,6,7], "signed":true, "day":4, "claimable":true,
		"monthsignin":{"month":"2026-12", "days":16, "milestones":[
			{"days":7, "gold":10000, "claimed":true},
			{"days":14, "gold":20000, "claimed":false},
			{"days":21, "gold":30000, "claimed":false},
			{"days":28, "gold":50000, "claimed":false}]}}
	app._dispatch_frame(1110, 1, data)
	await process_frame
	var entry = daily.panel.get_node("MonthSignin")
	check(not entry.get_rect().intersects(daily.panel.get_node("signin_7").get_rect()), "monthly shortcut clears day seven")
	entry.pressed.emit()
	var ui = daily.get_node("MonthSigninUI")
	check(ui.panel.get_node("Tier0").disabled and not ui.panel.get_node("Tier1").disabled and ui.panel.get_node("Tier2").disabled, "claimed / available / locked")
	for dims in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = dims
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		var bounds := Rect2(Vector2.ZERO, Vector2(dims))
		check(bounds.encloses(ui.panel.get_global_rect()), "fits " + str(dims))
		for b in ui.panel.get_children():
			if b is Button:
				check(ui.panel.get_global_rect().encloses(b.get_global_rect()) and b.get_global_rect().size.y >= 44, b.name)
		var img := root.get_texture().get_image()
		check(img.get_size() == dims and img.save_png(OUT + "/monthsignin_%dx%d.png" % [dims.x,dims.y]) == OK, "screenshot " + str(dims))
	data.monthsignin.milestones[1].claimed = true
	app._dispatch_frame(1110, 2, data)
	check(ui.panel.get_node("Tier1").disabled and not daily.panel.visible, "server refresh after claim")
	ui.panel.get_node("Close").pressed.emit()
	await process_frame
	check(daily.panel.visible, "return to daily")
	print("monthsignin_verify: ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
