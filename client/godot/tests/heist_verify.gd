extends SceneTree

const OUT := "/home/hatch/workspace/mu-game-work/treasure3-g321/after"
var failures := 0

func check(ok: bool, label: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + label)
	if not ok: failures += 1

func _initialize() -> void:
	call_deferred("run")

func capture(ui, tag: String) -> void:
	for dims in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = dims
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		check(ui.panel.get_global_rect().encloses(ui.disarm.get_global_rect()), "choice fits")
		var img := root.get_texture().get_image()
		check(img.get_size()==dims and img.save_png(OUT+"/%s_%dx%d.png" % [tag,dims.x,dims.y])==OK, tag)

func run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app := root.get_node("GameApp")
	app.offline = true
	app.map_id = "lorencia"
	app.my_entity_id = 1
	app.my_name = "Preview"
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await process_frame
	await process_frame
	world._hud._ensure_hud_phase2()
	var daily = world._hud.open_daily()
	daily.panel.get_node("Heist").pressed.emit()
	var ui = daily.get_node("HeistUI")
	check(ui.start.disabled, "offline")
	var s := {"day":"2027-01-02", "daily":2, "played":0, "step":0, "chance":[80,65,50], "loot":[300,900,2400], "score":0, "gold":12600, "best":0}
	app._dispatch_frame(1244,1,s)
	check("+4800" in ui.rewards[2].text, "first weekly payout")
	check(not ui.start.disabled and not ui.bypass.visible, "ready")
	s.merge({"played":2,"best":300,"step":2,"score":2,"msg":"拆解成功  +2"},true)
	app._dispatch_frame(1244,2,s)
	check("+1500" in ui.rewards[1].text and "秘银还差 2 分" in ui.result.text, "weekly difference and score gap")
	check(not ui.start.visible and not ui.bypass.disabled and not ui.disarm.disabled and ui.disarm.text.contains("65%"), "continue final attempt")
	for dims in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = dims
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		check(Rect2(Vector2.ZERO,Vector2(dims)).encloses(ui.panel.get_global_rect()), "fits " + str(dims))
		for c in ui.panel.get_children():
			if c.visible:
				check(ui.panel.get_global_rect().encloses(c.get_global_rect()) and (not c is Button or c.get_global_rect().size.y >= 44), c.text)
		var img := root.get_texture().get_image()
		check(img.get_size()==dims and img.save_png(OUT+"/vault_%dx%d.png" % [dims.x,dims.y])==OK, "saved " + str(dims))
	s.merge({"step":3,"score":3},true)
	app._dispatch_frame(1244,3,s)
	check("1500" in ui.bypass.text and "成功 1500" in ui.disarm.text and "失败 300" in ui.disarm.text, "final choice includes weekly difference")
	check(ui.weekly[1].text == "+600", "weekly supplement separate from total")
	s.score = 4
	app._dispatch_frame(1244,3,s)
	check("成功 4500" in ui.disarm.text and "失败 1500" in ui.disarm.text, "gold versus guaranteed silver")
	await capture(ui, "choice")
	s.score = 1
	app._dispatch_frame(1244,3,s)
	check("最高可得青铜" in ui.result.text, "unreachable next tier")
	s.merge({"step":0,"score":6,"best":2400,"tier":3,"gain":4500,"bonus":2100},true)
	app._dispatch_frame(1244,3,s)
	check(ui.start.visible and ui.start.disabled and ui.trap.text.contains("4500") and ui.result.text.contains("2100"), "weekly bonus, loot and cap")
	check(ui.rewards[2].text == "+2400" and ui.weekly[2].text == "+0", "next preview excludes paid bonus")
	await capture(ui, "payout")
	ui.queue_free()
	await process_frame
	check(daily.panel.visible,"return to daily")
	print("heist_verify: ", "PASS" if failures==0 else "FAIL")
	quit(0 if failures==0 else 1)
