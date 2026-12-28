extends SceneTree

# NIGHT_QUEUE #169: at 844x390 the item detail panel's last requirements row
# ("职业 · 剑士") was half-covered by the gold action button. Locks in:
# (a) dual_row sits fully above buttons_row with >=2px gap,
# (b) the whole panel fits inside the 844x390 viewport,
# (c) body_plain() still contains the requirement rows (dual_row lives
#     outside body since the fix, but its text must stay in body_plain),
# (d) the body scrollbar appears when body content exceeds its budget.
# Run: tools/run_godot_tests.sh item_detail_844_verify.gd

var failures := 0

func check(ok: bool, text: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", text])
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	root.size = Vector2i(844, 390)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
	var app := root.get_node("GameApp")
	app.offline = true
	app.inventory.apply_sync({
		"slots": [{"slot": 1, "tplId": 2, "count": 1, "lvl": 9, "exc": ["atk_rate"]}],
		"gold": 3622,
	})
	var hud = load("res://scripts/ui/mu_hud.gd").new()
	root.add_child(hud)
	await process_frame
	await process_frame
	hud.open_bag()
	await process_frame
	await process_frame
	hud._on_item_pressed(1)
	await process_frame
	await process_frame
	await process_frame

	var detail = hud.item_detail
	var panel: PanelContainer = detail.panel
	var body_scroll: ScrollContainer = detail.body_scroll
	var buttons_row: HBoxContainer = detail.buttons_row
	var dual_row: HBoxContainer = detail.dual_row
	check(panel != null and body_scroll != null and buttons_row != null and dual_row != null,
		"detail nodes exist")
	if panel != null:
		var prect := panel.get_global_rect()
		check(prect.size.y <= 390.0 and prect.end.y <= 390.0,
			"panel fits 844x390 viewport (size=%s)" % str(prect.size))
	if dual_row != null and buttons_row != null:
		var drect := dual_row.get_global_rect()
		var brect := buttons_row.get_global_rect()
		check(not drect.intersects(brect), "dual_row does not intersect buttons_row")
		check(drect.end.y <= brect.position.y - 2.0,
			"dual_row bottom >=2px above buttons_row top (%.1f vs %.1f)" % [drect.end.y, brect.position.y])
	var plain: String = detail.body_plain()
	check(plain.contains("需要力量") and plain.contains("职业"),
		"body_plain keeps requirement rows")
	if body_scroll != null:
		var vsb: VScrollBar = body_scroll.get_v_scroll_bar()
		var body_h: float = detail.body.get_combined_minimum_size().y
		var vp_h: float = body_scroll.get_global_rect().size.y
		if body_h > vp_h:
			check(vsb != null and vsb.visible,
				"scrollbar visible when body (%.1f) exceeds viewport (%.1f)" % [body_h, vp_h])
	hud.queue_free()
	await process_frame
	print("item_detail_844_verify: %d failures" % failures)
	quit(1 if failures else 0)
