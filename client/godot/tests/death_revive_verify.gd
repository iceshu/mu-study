extends SceneTree

# X4 death / revive overlay (offline).
# xvfb-run -a ~/workspace/tools/godot/godot --path client/godot --audio-driver Dummy --rendering-method gl_compatibility --script res://tests/death_revive_verify.gd
#
# Covers: HP→0 / EntityDie shows shade + killer line + 3.0s countdown;
# no town-revive button; countdown ticks; _revive_self_at hides overlay;
# stick gate clears on revive; dual-res screenshots.
const OUT := "/home/hatch/workspace/verification/ux-gap/x4"
const SIZES := [Vector2i(1280, 720), Vector2i(844, 390)]

var failures := 0

func check(ok: bool, text: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", text])
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func _overlay(hud) -> Control:
	if hud == null:
		return null
	if hud.has_method("death_overlay"):
		return hud.death_overlay()
	return hud.get_node_or_null("DeathReviveUI")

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
	app.map_id = "lorencia"
	app.my_entity_id = 1
	app.my_pos = Vector2i(50, 55)
	app.hp = 100
	app.max_hp = 100
	app.pk_mode = false

	var world = load("res://scenes/map.tscn").instantiate()
	world.name = "MapWorld"
	root.add_child(world)
	await process_frame
	await process_frame
	var hud = world._hud
	check(hud != null, "MuHud mounted")
	var ui := _overlay(hud)
	check(ui != null, "DeathReviveUI mounted on HUD")
	check(not ui.visible and not ui.is_showing(), "hidden while alive")

	var EV = load("res://scripts/game/entity_view.gd")
	var KILLER := 99011
	var killer = EV.new()
	killer.setup_logical(KILLER, "蜘蛛", 52, 55, 1, 1)
	killer.visible = true
	killer.max_hp = 100
	killer.hp = 80
	world._entities[KILLER] = killer
	world.add_child(killer)

	if not is_instance_valid(world._me):
		world._me = EV.new()
		world._me.setup_logical(1, "hero", 50, 55, 0, 1)
		world.add_child(world._me)

	# --- no killer name ---
	world._handle_self_death(0)
	ui = _overlay(hud)
	var start_rem: float = 0.0
	if ui != null:
		start_rem = ui.remaining()
	await process_frame
	ui = _overlay(hud)
	check(ui != null and ui.is_showing() and ui.visible, "death overlay shows on self death")
	check(ui.message_label.text == "你被击败", "no-killer message 你被击败")
	check(start_rem >= 2.95 and start_rem <= 3.0, "countdown starts near 3.0s (got %.3f)" % start_rem)
	check(ui.get_node_or_null("Panel/TownReviveButton") == null, "no fake town-revive button")
	var has_button := false
	for c in ui.find_children("*", "Button", true, false):
		has_button = true
		break
	check(not has_button, "overlay has no Button children")
	check(world._pickup_dead, "_pickup_dead set")
	check(app.hp == 0, "GameApp.hp forced to 0")

	# Clear and re-show with killer name.
	world._revive_self_at(50, 55, 100, 100)
	await process_frame
	check(not ui.is_showing() and not ui.visible, "revive hides overlay")
	check(not world._pickup_dead, "_pickup_dead cleared on revive")

	world._handle_self_death(KILLER)
	await process_frame
	ui = _overlay(hud)
	check(ui.message_label.text == "你被 蜘蛛 击败", "killer message 你被 蜘蛛 击败")
	check(ui.countdown_label.text.begins_with("复活倒计时"), "countdown label prefix")

	var before: float = ui.remaining()
	await _wait_sec(0.6)
	var after: float = ui.remaining()
	check(after < before - 0.4, "countdown ticks (%.2f -> %.2f)" % [before, after])
	check(ui.is_showing(), "still showing mid-countdown")

	# Stick gate: controller must zero stick while dead.
	if is_instance_valid(world._controller):
		world._controller.set_stick(Vector2(1, 0))
		await process_frame
		await _wait_sec(0.05)
		check(world._controller._stick == Vector2.ZERO, "stick zeroed while dead")

	# Screenshots while overlay visible.
	for sz in SIZES:
		root.size = sz
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		await _shot("%s/death_overlay_%dx%d.png" % [OUT, sz.x, sz.y])

	world._revive_self_at(138, 125, 100, 100)
	await process_frame
	ui = _overlay(hud)
	check(not ui.is_showing() and not ui.visible, "overlay closed after _revive_self_at")
	check(not world._pickup_dead, "movement gate open after revive")
	if is_instance_valid(world._controller):
		world._controller.set_stick(Vector2(0.5, 0))
		await process_frame
		check(world._controller._stick == Vector2(0.5, 0), "stick accepted after revive")
		world._controller.set_stick(Vector2.ZERO)

	print("death_revive_verify failures=%d" % failures)
	quit(0 if failures == 0 else 1)
