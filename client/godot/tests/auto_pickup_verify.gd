extends SceneTree

const OUT := "/home/hatch/workspace/verification/auto-pickup"
class RecordingClient extends MirClient:
	var open := true
	var requests: Array = []
	func is_open() -> bool:
		return open
	func poll() -> void:
		pass
	func send_cmd(cmd: int, payload: Variant = {}, _seq_override: int = -1) -> int:
		if cmd == Proto.C2S_PICK_UP:
			requests.append(payload.duplicate())
		return 1

var fixture_tweens: Array = []
var failures := 0
func spawn_fixture(world: Node, drops: Array) -> void:
	var before := get_processed_tweens()
	world._on_drop_spawn(drops)
	for tween in get_processed_tweens():
		if not before.has(tween): fixture_tweens.append(tween)
func stop_fixture_tweens() -> void:
	# Existing renderer binds looping tweens to world, not marker. Clean test fixtures
	# before deleting targets without changing drop rendering in this batch.
	for tween in fixture_tweens:
		if tween.is_valid(): tween.kill()
	fixture_tweens.clear()
func check(ok: bool, text: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", text])
	if not ok: failures += 1
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	var app := root.get_node("GameApp")
	var settings_path: String = app.SETTINGS_PATH
	var existed := FileAccess.file_exists(settings_path)
	var backup := FileAccess.get_file_as_bytes(settings_path) if existed else PackedByteArray()
	var previous_enabled: bool = app.auto_pickup_enabled
	app.set_auto_pickup(false)
	app.auto_pickup_enabled = true
	app.load_pickup_settings()
	check(not app.auto_pickup_enabled, "OFF persists through ConfigFile reload")
	app.set_auto_pickup(true)
	app.auto_pickup_enabled = false
	app.load_pickup_settings()
	check(app.auto_pickup_enabled, "ON persists through ConfigFile reload")
	app.offline = true
	app.map_id = "devias"
	app.my_entity_id = 1
	app.my_pos = Vector2i(37, 12)
	app.hp = 100
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await process_frame
	world.set_process(false)
	var original: MirClient = app.client
	var wire := RecordingClient.new()
	app.client = wire
	app.offline = false
	var origin: Vector2i = world._me.tile
	spawn_fixture(world, [{"id": 701, "tplId": 101, "count": 1, "x": origin.x + 2, "y": origin.y + 2}, {"id": 702, "tplId": 101, "count": 1, "x": origin.x + 3, "y": origin.y}])
	world._scan_auto_pickup()
	check(wire.requests == [{"dropId": 701, "auto": true}], "diagonal Chebyshev boundary sends exactly one real 1021 path")
	world._scan_auto_pickup()
	check(wire.requests.size() == 1, "immediate scan is globally throttled")
	await create_timer(0.26).timeout
	world._scan_auto_pickup()
	check(wire.requests.size() == 1, "pending drop never repeats; beyond 2 tiles never sends")
	app.pick_up_result.emit({"dropId": 701, "ok": false, "msg": "背包已满"})
	check(not world._pickup_pending.has(701), "1022 clears pending mark")
	check(world.tip.text == "拾取失败：背包已满", "rejection uses existing tip")
	world.tip.text = "sentinel"
	app.pick_up_result.emit({"dropId": 701, "ok": false, "msg": "背包已满"})
	check(world.tip.text == "sentinel", "duplicate rejection does not repeat tip")
	world._scan_auto_pickup()
	check(wire.requests.size() == 1, "bag-full result does not permit retry")
	spawn_fixture(world, [{"id": 703, "tplId": 101, "count": 1, "x": origin.x, "y": origin.y}])
	# X1: the pickup switch lives in 设置 → 操作, no longer on the top-right chrome.
	check(world._hud.get("_auto_pickup_button") == null, "top-right pickup button removed (X1)")
	var settings = world._hud.open_settings()
	await process_frame
	var button: CheckButton = settings.controls["auto_pickup"]
	button.button_pressed = false
	world._scan_auto_pickup()
	check(wire.requests.size() == 1 and not app.auto_pickup_enabled, "settings OFF prevents requests")
	button.button_pressed = true
	check(app.auto_pickup_enabled, "settings ON re-enables pickup")
	settings.close()
	world._handle_self_death(99)
	world._scan_auto_pickup()
	check(wire.requests.size() == 1, "death event blocks pickup even before HP sync")
	world._revive_self_at(origin.x, origin.y, 100, 100)
	app.hp = 0
	world._scan_auto_pickup()
	app.hp = 100
	app.offline = true
	world._scan_auto_pickup()
	check(not app.send_pick_up(703), "offline send_pick_up still returns false")
	app.offline = false
	wire.open = false
	world._scan_auto_pickup()
	check(wire.requests.size() == 1, "dead, offline and disconnected never auto-send")
	wire.open = true
	app.set_auto_pickup(false)
	world._handle_world_click(world._drops[703].position)
	check(wire.requests.back() == {"dropId": 703, "auto": false}, "manual world click uses same send_pick_up / C2S_PICK_UP path while OFF or ON")
	await create_timer(0.16).timeout
	world._scan_auto_pickup()
	check(wire.requests.size() == 2, "manual attempt also suppresses auto duplicate")
	stop_fixture_tweens()
	world._on_drop_despawn([701, 702, 703])
	check(world._pickup_pending.is_empty() and world._pickup_attempted.is_empty(), "despawn clears lifetime and pending records")
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
	for vp in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = vp
		await process_frame
		world._hud._layout_touch_ui()
		# X1: the toggle now lives in 设置 → 操作; check its touch target there.
		var vp_settings = world._hud.open_settings()
		await process_frame
		await process_frame
		var toggle: CheckButton = vp_settings.controls["auto_pickup"]
		var toggle_rect := toggle.get_global_rect()
		check(toggle.size.x >= 44 and toggle.size.y >= 44, "settings touch target >=44 at %s" % vp)
		check(not toggle_rect.intersects(world._hud._menu_button.get_global_rect()) and Rect2(Vector2.ZERO, Vector2(vp)).encloses(toggle_rect), "toggle does not overlap menu, inside viewport at %s" % vp)
		vp_settings.free()
		await process_frame
		app.set_auto_pickup(false)
		await shot("off_%dx%d.png" % [vp.x, vp.y])
		app.set_auto_pickup(true)
		var id: int = 800 + vp.x
		spawn_fixture(world, [{"id": id, "tplId": 101, "count": 1, "x": origin.x + 1, "y": origin.y + 1}])
		await shot("on_before_%dx%d.png" % [vp.x, vp.y])
		await create_timer(0.16).timeout
		world._scan_auto_pickup()
		check(wire.requests.back() == {"dropId": id, "auto": true}, "screenshot drop auto-request captured")
		spawn_fixture(world, [{"id": id + 1, "tplId": 101, "count": 1, "x": origin.x, "y": origin.y}])
		var sent_count := wire.requests.size()
		# Spawning the fixture costs 60-100ms of wall time under llvmpipe, so the
		# 150ms throttle may already have expired since scan #1. Re-arm it to
		# "just sent" so this asserts the throttle gate itself, not spawn cost.
		world._pickup_last_sent_ms = Time.get_ticks_msec()
		world._scan_auto_pickup()
		check(wire.requests.size() == sent_count, "global 150ms throttle blocks another eligible drop")
		# Remove the extra fixture so before/after captures describe one drop.
		stop_fixture_tweens()
		world._on_drop_despawn([id + 1])
		# Controlled protocol fixture, NOT a live server acceptance.
		app.pick_up_result.emit({"dropId": id, "ok": true, "tplId": 101, "count": 1})
		stop_fixture_tweens()
		app.drop_despawn.emit([id])
		await shot("on_after_%dx%d.png" % [vp.x, vp.y])
	world.queue_free()
	await process_frame
	app.client = original
	app.offline = true
	app.auto_pickup_enabled = previous_enabled
	if existed:
		var file := FileAccess.open(settings_path, FileAccess.WRITE)
		file.store_buffer(backup)
		file.close()
	else:
		DirAccess.remove_absolute(settings_path)
	print("auto_pickup_verify: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(1 if failures else 0)
func shot(filename: String) -> void:
	await process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png(OUT.path_join(filename)) == OK, "saved " + filename)
