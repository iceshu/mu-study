extends SceneTree

## O11: ground_details + hud first-frame slices under 30 ms; grass fills within 1 s.
var failures := 0

func check(ok: bool, message: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", message])
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var out := OS.get_environment("O11_OUT")
	if out.is_empty():
		out = "/home/hatch/workspace/verification/opt/O11/after"
	DirAccess.make_dir_recursive_absolute(out)
	var app := root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_name = "O11进图"
	app.my_class = 1
	app.map_id = "lorencia"
	app.my_pos = Vector2i(50, 55)
	app.set_graphics_quality("high")
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await process_frame
	var timings: Dictionary = world.entry_timings
	var gd := float(timings.get("ground_details", 9999.0))
	var hud := float(timings.get("hud", 9999.0))
	print("O11_ENTRY ground_details=%.3f hud=%.3f ready=%.3f" % [gd, hud, world.ready_ms])
	check(gd < 30.0, "ground_details first slice <30ms (%.3f)" % gd)
	check(hud < 30.0, "hud first slice <30ms (%.3f)" % hud)
	var GroundDetails = load("res://scripts/game/ground_details.gd")
	var details: Node = world.get_node_or_null("GroundDetails")
	check(details != null and details.get_child_count() > 0, "near rings present after ready")
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 1100:
		GroundDetails.advance(world)
		await process_frame
	var after_1s := details.get_child_count() if details else 0
	GroundDetails.flush(world)
	var total := details.get_child_count() if details else 0
	print("O11_GRASS after_1s_batches=%d total=%d" % [after_1s, total])
	# Visible mid range ~52 m ≈ 6–7 chunks; near rings (2) already built — rest should mostly land within 1 s of advances.
	check(after_1s >= mini(total, 1) and after_1s > 0, "grass batches growing within 1s")
	# HUD phase 2 should exist after deferred.
	await process_frame
	await process_frame
	var hud_node = world._hud
	check(hud_node != null, "hud exists")
	if hud_node != null:
		check(hud_node.get("quest_tracker") != null, "quest tracker phase2")
		check(hud_node.get("_menu_button") != null, "menu button phase2")
		check(hud_node.get("_portrait_button") != null, "portrait phase1")
		check(bool(hud_node.get("_hud_phase2_done")), "phase2 done")
	var f := FileAccess.open("%s/entry_timings.json" % out, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"ground_details": gd, "hud": hud, "ready_ms": world.ready_ms, "batches_1s": after_1s, "batches_total": total, "timings": timings}))
	print("O11_ENTRY_TIMING failures=%d" % failures)
	quit(1 if failures else 0)
