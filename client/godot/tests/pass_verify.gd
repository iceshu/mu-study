extends SceneTree

var failures := 0

func check(ok: bool, msg: String) -> void:
	print("PASS " if ok else "FAIL ", msg)
	if not ok: failures += 1

func _initialize() -> void:
	call_deferred("run")

func fixture() -> Dictionary:
	var path := OS.get_environment("PASS_FIXTURE")
	if path: return JSON.parse_string(FileAccess.get_file_as_string(path))
	var rows := []
	for i in 30:
		var free: Dictionary = [{"gold":3000},{"potions":8},{"gold":5000},{"horn":1},{"gems":1}][i%5]
		var elite: Dictionary = [{"gems":1},{"gold":10000},{"horn":2},{"potions":20},{"gems":2}][i%5]
		free.merge({"claimed":i<5,"ready":i>=5 and i<8})
		elite.merge({"claimed":false,"ready":false})
		rows.append({"free":free,"elite":elite})
	rows[29].free.title = "星辉征服者"
	return {"season":86,"end":"2027-01-24","tier":8,"xp":845,"step":100,"cost":150000,"elite":false,"claimable":true,"rows":rows}

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1280,720)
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
	var state := fixture()
	app._on_frame(1151,0,state)
	hud.open_menu()
	await process_frame
	check(hud._pass_button.visible and hud._pass_button.get_node("RedDot").visible, "menu claim dot")
	check(hud._panel_rect(hud._vp()).encloses(hud._logout_button.get_rect()), "last menu item fits")
	hud._pass_button.pressed.emit()
	var ui = hud.get_node("PassUI")
	await create_timer(0.5).timeout
	check(ui.claims.size()==60 and ui.scroll.scroll_vertical>0, "30 tiers positioned at first reward")
	check(ui.claims[8].disabled and not ui.claims[10].disabled and ui.claims[11].disabled and ui.claims[16].disabled, "claimed / available / locked / future")
	check(ui.ready_counts == [3,0] and ui.preview == "金币×8000  治疗药水×8", "preview excludes locked, claimed and future rewards")
	check(ui._expiry_hint(86400) == "剩余 1 天" and ui._expiry_hint(3600) == "剩余 1 小时" and ui._expiry_hint(59) == "剩余 1 分钟" and ui._expiry_hint(0).begins_with("已到期"), "expiry thresholds")
	var out := OS.get_environment("PASS_OUT")
	for dims in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = dims
		for i in 5: await process_frame
		await RenderingServer.frame_post_draw
		check(Rect2(Vector2.ZERO,Vector2(dims)).encloses(ui.panel.get_global_rect()), "panel fits %s" % dims)
		for b in [ui.unlock,ui.collect,ui.claims[10],ui.claims[11]]:
			check(ui.panel.get_global_rect().encloses(b.get_global_rect()) and b.size.y >= 44, "touch target")
		if out: check(root.get_texture().get_image().save_png(out.path_join("panel-%dx%d.png" % [dims.x,dims.y])) == OK, "panel screenshot")
	ui.jump_next.pressed.emit()
	check(ui.scroll.scroll_vertical == 8*54 and ui.jump_next.text == "预览 9 阶", "next tier jump")
	ui.jump_ready.pressed.emit()
	check(ui.scroll.scroll_vertical == 5*54, "return to first available tier")
	state.elite = true
	state.rows[0].elite.ready = true
	app._on_frame(1151,1,state)
	check(ui.unlock.disabled and not ui.claims[1].disabled, "retroactive unlock")
	check(ui.ready_counts == [3,1] and ui.preview.ends_with("祝福宝石×1"), "elite added after unlock")
	for i in 8:
		for cell in state.rows[i].values():
			cell.ready = false
			cell.claimed = true
	state.claimable = false
	app._on_frame(1151,2,state)
	check(ui.collect.disabled and ui.claims[1].disabled and not hud._red_dots.is_pending("pass"), "claim sync clears dot")
	check(ui.preview.is_empty() and ui.ready_counts == [0,0], "claim clears preview")
	ui.jump_final.pressed.emit()
	await process_frame
	check(ui.scroll.get_global_rect().encloses(ui.claims[58].get_global_rect()) and ui.rows[29].free.has("title"), "tier 30 title reachable")
	state.tier = 30
	state.xp = 3000
	state.claimable = true
	for i in range(8,30):
		state.rows[i].free.ready = true
		state.rows[i].elite.ready = true
	app._on_frame(1151,3,state)
	check(ui.jump_next.disabled and ui.preview_title == state.rows[29].free.title and ui.ready_counts == [22,22], "full tier preview includes title")
	check(ui.collect.get_theme_font("font").get_string_size(ui.preview,HORIZONTAL_ALIGNMENT_LEFT,-1,14).x <= 362, "all four reward totals fit")
	await RenderingServer.frame_post_draw
	if out: check(root.get_texture().get_image().save_png(out.path_join("final-844x390.png")) == OK, "full tier screenshot")
	print("pass_verify: ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
