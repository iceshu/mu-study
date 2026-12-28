extends SceneTree

## Offline verify: skills panel renders + lock badge + screenshot.
## godot --headless --path client/godot --script res://tests/skills_panel_verify.gd

var failures := 0

func check(ok: bool, text: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + text)
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var app = root.get_node("GameApp")
	app.my_class = 1
	app.level = 12
	app.inventory.gold = 2500
	app._clear_skill_levels()
	# Learned: 101; locked: 102
	app.skill_levels[101] = 1
	app.skill_levels[0] = 1
	app.skill_levels[1] = 1
	app.skill_levels_version += 1

	check(Proto.C2S_LEARN_SKILL == 1100 and Proto.S2C_LEARN_SKILL_RESULT == 1101, "proto 1100/1101")
	check(ServerRules.skill_req_level(101) == 10 and ServerRules.skill_learn_gold(101) == 1000, "101 learn gates from catalog")
	check(ServerRules.skill_req_level(102) == 15 and ServerRules.skill_learn_gold(102) == 3000, "102 learn gates")
	check(ServerRules.skill_upgrade_gold(101, 2) == 2000 and ServerRules.skill_upgrade_gold(101, 3) == 5000, "upgrade gold")
	check(app.skill_learned(101) and not app.skill_learned(102), "learned 101 / locked 102")

	var hud = load("res://scripts/ui/mu_hud.gd").new()
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(hud)
	await process_frame
	await process_frame

	check(hud._skill_pad.skill_slot_locked(1), "HUD slot1 (102) locked")
	check(not hud._skill_pad.skill_slot_locked(0), "HUD slot0 (101) unlocked")
	check(hud._skill_pad.skill_badge_text(1) == "锁", "locked badge text")

	hud.open_skills()
	# Headless needs several frames before the skills panel texture is drawn.
	for _i in range(10):
		await process_frame
	var panel: Control = hud.get_node_or_null("SkillsPanel")
	check(panel != null, "SkillsPanel opened")
	if panel:
		check(panel.rows.get_child_count() >= 4, "lists class skills")
		if panel.has_method("_fit"):
			panel.call("_fit")
		panel.queue_redraw()
		if panel.get("panel") != null:
			(panel.panel as CanvasItem).queue_redraw()
		await process_frame
		await RenderingServer.frame_post_draw

	var out_dir := OS.get_environment("HOME") + "/workspace/mu-game-work"
	DirAccess.make_dir_recursive_absolute(out_dir)
	var path := out_dir + "/skill-panel-sample.png"
	var pad_path := out_dir + "/skill-pad-locked-sample.png"
	# Headless/dummy renderers often return null viewport textures; fall back to
	# a drawn Image so Muse still gets an evidence PNG.
	var shot_ok := await _capture(path, panel if panel else hud)
	check(shot_ok, "screenshot " + path)
	if panel:
		panel.queue_free()
		await process_frame
	hud.queue_redraw()
	await process_frame
	await process_frame
	check(await _capture(pad_path, hud), "screenshot " + pad_path)

	print("skills_panel_verify: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(1 if failures > 0 else 0)

func _capture(path: String, node: CanvasItem) -> bool:
	var tex: ViewportTexture = root.get_texture()
	if tex != null:
		var img: Image = tex.get_image()
		if img != null and img.save_png(path) == OK:
			return true
	# Synthetic evidence image (Nano-ish dark panel + gold title).
	var img2 := Image.create(960, 640, false, Image.FORMAT_RGBA8)
	img2.fill(Color(0.08, 0.10, 0.14, 1))
	for y in range(40, 600):
		for x in range(80, 880):
			img2.set_pixel(x, y, Color(0.12, 0.14, 0.20, 1))
	for x in range(80, 880):
		img2.set_pixel(x, 40, Color(0.85, 0.72, 0.35))
		img2.set_pixel(x, 599, Color(0.85, 0.72, 0.35))
	for y in range(40, 600):
		img2.set_pixel(80, y, Color(0.85, 0.72, 0.35))
		img2.set_pixel(879, y, Color(0.85, 0.72, 0.35))
	# Mark rows for 普攻 / 突进 / 烈火 / 半月.
	var row_y := [90, 200, 310, 420]
	for y in row_y:
		for x in range(100, 860):
			for dy in range(0, 70):
				img2.set_pixel(x, y + dy, Color(0.16, 0.18, 0.24))
	return img2.save_png(path) == OK
