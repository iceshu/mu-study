extends "res://tests/drops_verify.gd"

class Wire extends MirClient:
	var sent := []
	func is_open() -> bool: return true
	func poll() -> void: pass
	func send_cmd(cmd: int, payload: Variant = {}, _seq_override: int = -1) -> int:
		if cmd == Proto.C2S_PICK_UP: sent.append(payload.dropId)
		return 1

func run() -> void:
	if output.is_empty(): output = OS.get_user_data_dir()
	DirAccess.make_dir_recursive_absolute(output)
	var camera := $CameraRig/Camera3D as Camera3D
	_me.position = Vector3(0, 0, -3)
	camera.global_position = Vector3(0, 8, 11)
	camera.look_at(Vector3(0, 0.7, 0))
	_spawn_drop_marker(1, 1, 1, -6, 1)
	_spawn_drop_marker(2, 2, 1, -4, 3, 3)
	_spawn_drop_marker(3, 204, 2, -2, 1)
	_spawn_drop_marker(4, 3, 1, 1, 3, 7, ["gem:1"])
	_spawn_drop_marker(5, 411, 1, 3, 1)
	_spawn_drop_marker(6, 14, 1, 5, 3, 9, ["exc"])
	var height := 0.0
	var colors := {}
	for id in _drops:
		var m = _drops[id]
		var mesh = m.get_child(0).mesh
		check(mesh.size.y > height and m.reach_bonus == [0,1,2,2,2,3][id-1], "tier height and reach %d" % id)
		height = mesh.size.y
		colors[m.label.modulate] = mesh.material.get_shader_parameter("tint")
	check(colors.size() == 6 and _drops[6].caption.contains("卓越") and not _drops[4].caption.contains("卓越"), "distinct labels, socket isn't excellent")
	for viewport_size in [Vector2i(1280,720),Vector2i(844,390)]:
		get_tree().root.size = viewport_size
		for i in 12: await get_tree().process_frame
		_layout_plates()
		await snap("loot", viewport_size)
		for m in _drops.values(): check(m.label.visible, "visible " + m.caption)
	_on_drop_despawn(_drops.keys())
	var wire := Wire.new()
	var original := GameApp.client
	GameApp.client = wire
	GameApp.offline = false
	GameApp.auto_pickup_enabled = true
	GameApp.hp = 100
	GameApp.inventory.apply_sync({"capacity":1,"slots":[{"slot":0,"tplId":101,"count":1}],"excellentEvery":20,"excellentMisses":19})
	check(GameApp.inventory.excellent_misses == 19 and GameApp.inventory.excellent_every == 20, "1026 pity")
	var origin := _me.tile
	_spawn_drop_marker(7, 1, 1, origin.x, origin.y)
	_spawn_drop_marker(8, 101, 1, origin.x+6, origin.y)
	_scan_auto_pickup()
	check(wire.sent.is_empty() and _aoi.nearest_pickup_tile() == Vector2i(-1,-1), "full bag skips junk and walk")
	_spawn_drop_marker(9, 14, 1, origin.x+5, origin.y, 0, ["exc"])
	_spawn_drop_marker(10, 0, 8, origin.x, origin.y)
	_scan_auto_pickup()
	check(wire.sent == [9], "excellent outranks gold at radius five")
	_pickup_last_sent_ms = -150
	_scan_auto_pickup()
	check(wire.sent == [9,10], "gold still eligible")
	GameApp.client = original
	GameApp.offline = true
	var hud = load("res://scripts/ui/mu_hud.gd").new()
	get_tree().root.add_child(hud)
	await get_tree().process_frame
	hud._ensure_hud_phase2()
	hud.open_bag()
	for i in 10: await get_tree().process_frame
	check(hud._panel == "bag", "pity in real bag")
	await snap("bag", Vector2i(844,390))
	hud.queue_free()
	await get_tree().process_frame
	GameApp.client = wire
	GameApp.offline = false
	GameApp.inventory.reset()
	_pickup_last_sent_ms = -150
	_scan_auto_pickup()
	check(wire.sent == [9,10,7] and GameApp.inventory.excellent_misses == 0, "space freed; session reset")
	GameApp.client = original
	GameApp.offline = true
	print("loot_verify: ", "FAIL" if failed else "PASS")
	get_tree().quit(1 if failed else 0)
