extends SceneTree

# Generate BOUNTY_FIXTURE with go test ./internal/game -run TestBountyFixture -count=1.
var failures := 0

func check(ok: bool, message: String) -> void:
	print("PASS " if ok else "FAIL ", message)
	if not ok: failures += 1

func has_label(panel: Control, value: String) -> bool:
	for child in panel.get_children():
		if child is Label and child.text == value:
			return true
	return false

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var path := OS.get_environment("BOUNTY_FIXTURE")
	if not FileAccess.file_exists(path):
		printerr("Set BOUNTY_FIXTURE to TestBountyFixture output")
		quit(1)
		return
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app = root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_name = "Preview"
	app.map_id = "lorencia"
	app.my_pos = Vector2i(50,55)
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await process_frame
	var hud = world._hud
	hud._ensure_hud_phase2()
	var daily = hud.open_daily()
	daily.panel.get_node("Bounty").pressed.emit()
	var ui = daily.get_node("BountyUI")
	app._on_frame(1186,0,data)
	var accept: String = "accept_%d" % data.rows[0].id
	var claim: String = "claim_%d" % data.rows[2].id
	check(not daily.panel.visible and not ui.panel.get_node(accept).disabled, "daily opens board with available offer")
	check(not ui.panel.get_node(claim).disabled, "completed pickup enables claim")
	for band in ["入门", "进阶", "困难"]:
		check(has_label(ui.panel, band), "difficulty " + band)
	check(has_label(ui.panel, "声望  +20  →  165"), "single offer reputation projection")
	var reset := "北京时间 0 点重置任务与次数 · 未领奖励失效，声望保留"
	check(has_label(ui.panel, reset) and has_label(ui.panel, "可领 1 单合计 · 金币 +2500  声望 +10"), "reset and earned rewards exclude open offers")
	var out := OS.get_environment("BOUNTY_OUT")
	for dims in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = dims
		for frame in 5: await process_frame
		await RenderingServer.frame_post_draw
		check(Rect2(Vector2.ZERO,Vector2(dims)).encloses(ui.panel.get_global_rect()),"panel fits %s" % dims)
		for child in ui.panel.get_children():
			if not ui.panel.get_global_rect().encloses(child.get_global_rect()): check(false,"overflow " + child.name)
		if out:
			var filename := "bounty-%dx%d.png" % [dims.x,dims.y]
			check(root.get_texture().get_image().save_png(out.path_join(filename)) == OK,filename)
		ui.panel.get_node("refresh_0").pressed.emit()
		await process_frame
		await RenderingServer.frame_post_draw
		check(has_label(ui.panel, data.rows[0].next.title) and has_label(ui.panel, "金币  +11000"), "replacement and reward preview")
		check(has_label(ui.panel, reset) and has_label(ui.panel, "换入 · 金币 +5000") and has_label(ui.panel, "声望 -20"), "refresh shows gains and losses before spending")
		check(has_label(ui.panel, "已接保留") and not ui.panel.has_node(accept), "pinned progress and no preview acceptance")
		if out:
			var filename := "refresh-%dx%d.png" % [dims.x,dims.y]
			check(root.get_texture().get_image().save_png(out.path_join(filename)) == OK,filename)
		ui.panel.get_node("refresh_0").pressed.emit()
		check(ui.panel.has_node(accept) and app.bounty.remaining == 1, "cancel restores original offers")
	ui.panel.get_node("refresh_0").pressed.emit()
	data.remaining = 0
	app._on_frame(1186,0,data)
	check(not ui.panel.has_node("confirm_0") and ui.panel.get_node("refresh_0").disabled, "server update invalidates preview when exhausted")
	data.remaining = 1
	data.rows[1].accepted = true
	data.rows[1].count = 2
	data.accepted = 2
	app._on_frame(1186,0,data)
	check(has_label(ui.panel, "可领 2 单合计 · 金币 +20500  声望 +60"), "sum multiple completed offers")
	data.rows[2].claimed = true
	data.rows[1].count = 1
	data.msg = "已接取 · 双王陨落"
	app._on_frame(1186,0,data)
	check(has_label(ui.panel, reset) and ui.panel.get_node("claim_%d" % data.rows[1].id).text == "还差 1", "progress and reset survive status message")
	data.msg = ""
	app._on_frame(1186,0,data)
	check(ui.panel.get_node(claim).disabled and ui.panel.get_node(accept).disabled and ui.panel.get_node("refresh_0").disabled,"claimed and capped")
	ui.panel.get_node("close_0").pressed.emit()
	await process_frame
	check(daily.panel.visible,"returns to daily")
	print("bounty_verify: ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
