extends SceneTree

# X8 better gear prompt + one-tap equip.
# xvfb-run -a ~/workspace/tools/godot/godot --path client/godot --audio-driver Dummy --rendering-method gl_compatibility --script res://tests/better_gear_verify.gd
#
# 1) Higher-atk weapon → card → Equip sends 1030 → weapon slot updates
# 2) Worse weapon does not prompt
# 3) Same piece prompts only once after dismiss
# 4) 5s idle auto-hides
const OUT := "/home/hatch/workspace/verification/ux-gap/x8"
const SIZES := [Vector2i(1280, 720), Vector2i(844, 390)]

var failures := 0
var commands: Array = []

func check(ok: bool, text: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", text])
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func _prompt(hud) -> Control:
	if hud == null:
		return null
	if hud.has_method("better_gear_prompt"):
		return hud.better_gear_prompt()
	return hud.get_node_or_null("BetterGearPrompt")

func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(path) == OK, "screenshot " + path)

func _wait_sec(sec: float) -> void:
	var elapsed := 0.0
	while elapsed < sec:
		await process_frame
		var d := root.get_process_delta_time()
		if d <= 0.0:
			d = 1.0 / 60.0
		elapsed += d

func run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	var app := root.get_node("GameApp")
	app.offline = true
	app.my_class = 1
	app.level = 50
	app.latest_attrs = {"level": 50, "atk": 10, "def": 5}
	app.map_id = "lorencia"
	app.my_entity_id = 1
	app.my_pos = Vector2i(50, 55)
	app.hp = 100
	app.max_hp = 100
	if not app.inventory_command_requested.is_connected(_on_cmd):
		app.inventory_command_requested.connect(_on_cmd)

	var hud = load("res://scripts/ui/mu_hud.gd").new()
	root.add_child(hud)
	await process_frame
	await process_frame
	var ui := _prompt(hud)
	check(ui != null, "BetterGearPrompt mounted")
	check(not ui.visible and not ui.is_showing(), "hidden before bag change")

	# Baseline: wear weak weapon tpl 1 (atkMax 6).
	app.inventory.apply_sync({
		"gold": 0,
		"slots": [],
		"equip": [{"slot": "weapon", "tplId": 1, "lvl": 0}],
	})
	await process_frame
	check(not ui.is_showing(), "no prompt on equip-only sync")

	# 1) Better weapon tpl 5 (atkMax 18) → card.
	app.inventory.apply_sync({
		"gold": 0,
		"slots": [{"slot": 0, "tplId": 5, "count": 1, "lvl": 0}],
		"equip": [{"slot": "weapon", "tplId": 1, "lvl": 0}],
	})
	await process_frame
	ui = _prompt(hud)
	check(ui != null and ui.is_showing() and ui.visible, "better weapon shows card")
	check(ui.title_label.text == "更好装备 · %s" % ServerRules.item_name(5), "title uses item name")
	check(ui.equip_button != null and ui.equip_button.text == "装备", "Equip button present")
	check(ui.equip_button.size.y >= 44.0 or ui.equip_button.custom_minimum_size.y >= 44.0, "Equip tap target >= 44px")
	check(ui.current_bag_slot() == 0, "prompt targets bag slot 0")
	var kb_hint := false
	for c in ui.find_children("*", "Label", true, false):
		var t := str(c.text)
		if t.contains("快捷键") or t.contains("按 ") or t.contains("[E]") or t.contains("Key"):
			kb_hint = true
	check(not kb_hint, "no keyboard hint on card")

	app.inventory.apply_sync({"slots": [{"slot": 0, "tplId": 5, "count": 1, "powerDelta": 123.0}],
		"equip": [{"slot": "weapon", "tplId": 1}]})
	check(ui.title_label.text.ends_with("战力 +123"), "active card shows server gain")
	check(not ui._is_better_candidate({"tplId": 5, "powerDelta": -10}), "server loss overrides catalog upgrade")
	check(ui._is_better_candidate({"tplId": 1, "powerDelta": 15}), "same template upgrade by power")
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
	for vp in SIZES:
		root.size = vp
		await process_frame
		await process_frame
		ui._fit()
		await _shot("%s/card_%dx%d.png" % [OUT, vp.x, vp.y])

	commands.clear()
	ui.equip_button.pressed.emit()
	await process_frame
	check(not commands.is_empty(), "Equip clicked sends a command")
	if not commands.is_empty():
		check(commands.back()[0] == Proto.C2S_EQUIP, "command is C2S_EQUIP 1030")
		check(commands.back()[1] == {"slot": 0}, "equip payload slot 0")
	check(not ui.is_showing(), "card hides after Equip")
	# Simulate authoritative 1026 after 1030.
	app.inventory.apply_sync({
		"gold": 0,
		"slots": [{"slot": 0, "tplId": 1, "count": 1, "lvl": 0}],
		"equip": [{"slot": "weapon", "tplId": 5, "lvl": 0}],
	})
	await process_frame
	check(int(app.inventory.equip.get("weapon", {}).get("tplId", 0)) == 5, "weapon slot now tpl 5")
	check(not ui.is_showing(), "swapped weak bag item does not prompt")

	# 2) Worse weapon does not prompt (tpl 1 atkMax 6 < worn 5).
	ui.clear_prompted_for_test()
	app.inventory.apply_sync({
		"gold": 0,
		"slots": [{"slot": 1, "tplId": 1, "count": 1, "lvl": 0}],
		"equip": [{"slot": "weapon", "tplId": 5, "lvl": 0}],
	})
	await process_frame
	check(not ui.is_showing(), "worse weapon does not prompt")

	# 3) Same piece only once: show → dismiss → same identity stays quiet.
	ui.clear_prompted_for_test()
	app.inventory.apply_sync({
		"gold": 0,
		"slots": [{"slot": 2, "tplId": 4, "count": 1, "lvl": 0}],
		"equip": [{"slot": "weapon", "tplId": 1, "lvl": 0}],
	})
	await process_frame
	check(ui.is_showing(), "first sight of better piece prompts")
	var key: String = ui.current_item_key()
	ui.hide_prompt()
	check(not ui.is_showing(), "manual hide works")
	check(ui.was_prompted(key), "fingerprint remembered")
	app.inventory.changed.emit()
	await process_frame
	check(not ui.is_showing(), "same piece does not prompt again after dismiss")

	# 4) 5s auto-hide.
	ui.clear_prompted_for_test()
	app.inventory.apply_sync({
		"gold": 0,
		"slots": [{"slot": 3, "tplId": 5, "count": 1, "lvl": 0}],
		"equip": [{"slot": "weapon", "tplId": 1, "lvl": 0}],
	})
	await process_frame
	check(ui.is_showing(), "auto-hide case shows card")
	var start_rem: float = ui.remaining()
	check(start_rem >= 4.9 and start_rem <= 5.0, "timer starts near 5.0s (got %.3f)" % start_rem)
	await _wait_sec(1.0)
	check(ui.remaining() < start_rem - 0.7, "timer ticks")
	check(ui.is_showing(), "still visible mid-timer")
	ui._remaining = 0.05
	await _wait_sec(0.2)
	check(not ui.is_showing(), "auto-hides after 5s")

	print("better_gear_verify: %d failures" % failures)
	quit(1 if failures else 0)

func _on_cmd(cmd: int, payload: Dictionary) -> void:
	commands.append([cmd, payload])
