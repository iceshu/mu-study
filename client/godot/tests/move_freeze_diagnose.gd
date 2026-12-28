extends SceneTree
# Movement authority + net session regression; localhost accounts only.
# Merged from wt/move-authority-fix (17 authority assertions) and
# wt/net-session-fix (9 session assertions). Run against a local server
# on 127.0.0.1:18081, never production.
var failures := 0
var suppressed_since := 0
func check(ok: bool, label: String) -> void:
	print("%s %s" % ["PASS" if ok else "FAIL", label])
	if not ok:
		failures += 1
var app: Node
var entered := false
var results := 0
var rejects: Array = []
var echoes := 0
var reverse_frames := 0
var world: Node
var delayed: Array = []
var delay_ms := 0
var suppress_pong := false
func _initialize() -> void:
	call_deferred("run")
func wait_real(seconds: float) -> void:
	var until := Time.get_ticks_msec() + int(seconds * 1000)
	while Time.get_ticks_msec() < until:
		await process_frame
func incoming(cmd: int, seq: int, payload: Variant) -> void:
	if suppress_pong and cmd == Proto.S2C_PONG:
		# Injection is above decode: undo the transport's receipt timestamp too.
		app.client.last_pong_ms = suppressed_since
		return
	# Artificial delivery latency, no game code changes.
	if delay_ms > 0:
		delayed.append([Time.get_ticks_msec() + delay_ms, cmd, seq, payload])
	else:
		app._on_frame(cmd, seq, payload)
	if cmd == Proto.S2C_MOVE_RESULT:
		results += 1
		if not payload.get("ok", false): rejects.append(payload)
	if cmd == Proto.S2C_ENTITY_MOVE and int(payload.get("entityId", 0)) == app.my_entity_id:
		echoes += 1
func _process(_delta: float) -> bool:
	while not delayed.is_empty() and delayed[0][0] <= Time.get_ticks_msec():
		var f: Array = delayed.pop_front()
		app._on_frame(f[1], f[2], f[3])
	return false
func run() -> void:
	RenderingServer.render_loop_enabled = false
	Engine.max_fps = 120
	app = root.get_node("GameApp")
	app.enter_ok.connect(func(_a, _b, _c, _d, _e): entered = true)
	app.client.frame_received.disconnect(app._on_frame)
	app.client.frame_received.connect(incoming)
	app.connect_server("ws://127.0.0.1:18081/ws")
	await wait_real(1.0)
	app.toast.connect(func(s): print("TOAST ",s))
	app.register_account("wp%d" % (int(Time.get_unix_time_from_system()) % 10000000), "probe12345", 1)
	await wait_real(2.0)
	if not entered:
		print("FAIL local login")
		quit(1)
		return
	world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	world.set_process(false)
	world._me.set_height_sampler(Callable())
	world._controller.set_process_unhandled_input(false)
	await wait_real(1.0)
	# Stick transformed into exact +X via real camera axes.
	var axes: Dictionary = world._controller.camera_rig.move_axes()
	var right: Vector3 = axes.right
	var forward: Vector3 = axes.forward
	var stick := Vector2(right.x, -forward.x).normalized()
	for lag in [0, 250]:
		delay_ms = lag
		var before_results := results
		var before_echoes := echoes
		var back := 0
		var worst := 0.0
		var start: Vector3 = world._me.position
		var previous := start.x
		world._controller.set_stick(stick)
		var until := Time.get_ticks_msec() + 1400
		while Time.get_ticks_msec() < until:
			await physics_frame
			var x: float = world._me.position.x
			if x < previous - 0.001:
				back += 1
				worst = maxf(worst, previous - x)
			previous = x
		world._controller.set_stick(Vector2.ZERO)
		await wait_real(0.8)
		check(back == 0, "no reverse frames lag=%d" % lag)
		check(results > before_results, "received movement ACKs")
		check(echoes == before_echoes, "no ordinary self echo")
		check(world._me.position.x - start.x <= 8.0 * 1.4 + 0.2, "prediction bounded by 8 tiles/sec")
		print("ONLINE lag_ms=%d start=%s end=%s backwards_frames=%d worst_reverse_step=%.3f results=%d self_echoes=%d rejects=%s" % [lag,start,world._me.position,back,worst,results-before_results,echoes-before_echoes,rejects])
	# Feed the real self handler a historical remaining path: mechanism proof.
	world._me.set_tile_instant(55,55)
	world._on_entity_move(app.my_entity_id,[{"x":53,"y":55},{"x":54,"y":55},{"x":55,"y":55}],8.0)
	await wait_real(0.25)
	print("STALE_SELF_PATH from=55 x_after_250ms=%.3f" % world._me.position.x)
	check(absf(world._me.position.x - 55.0) < 0.01, "historical self path ignored")
	await wait_real(0.5)
	# A real invalid request must recover via 1008, including authority path.
	delay_ms = 0
	var before_rejects := rejects.size()
	world.send_predicted_move([{"x": 999, "y": 999}])
	await wait_real(0.8)
	check(rejects.size() > before_rejects, "invalid request rejected")
	if rejects.size() > before_rejects:
		var state: Dictionary = rejects.back()
		var target: Dictionary = state.path.back() if not state.get("path", []).is_empty() else state.position
		check(Vector2(world._me.position.x - float(target.x), world._me.position.z - float(target.y)).length() < 0.1, "rejection rebuilds authority path")
		var current: Vector3 = world._me.position
		app._dispatch_frame(Proto.S2C_MOVE_RESULT, world._move_ack_seq - 1, state)
		await wait_real(0.1)
		check(world._me.position.distance_to(current) < 0.01, "stale rejection cannot overwrite recovery")
	# Small errors tween; large errors snap once then rebuild, with pending
	# input replay retained only when adjacent to the authority queue.
	world._me.set_tile_instant(50, 55)
	var seq: int = world._move_ack_seq + 10
	world._move_pending = [{"seq": seq + 1, "path": [{"x": 52, "y": 55}]}]
	world.reconcile_move(seq, {"entityId": app.my_entity_id, "ok": false, "tile": {"x": 50, "y": 55}, "position": {"x": 50.25, "y": 55}, "path": [{"x": 51, "y": 55}], "speed": 8.0})
	check(absf(world._me.position.x - 50.0) < 0.01, "small error does not snap")
	await wait_real(0.4)
	check(absf(world._me.position.x - 52.0) < 0.01, "small correction replays newer adjacent input")
	world._me.set_tile_instant(55, 55)
	world.reconcile_move(seq + 2, {"entityId": app.my_entity_id, "ok": false, "tile": {"x": 50, "y": 55}, "position": {"x": 50.5, "y": 55}, "path": [{"x": 51, "y": 55}], "speed": 8.0})
	check(absf(world._me.position.x - 50.5) < 0.01, "large error explicitly corrects")
	await wait_real(0.2)
	check(absf(world._me.position.x - 51.0) < 0.01, "large correction rebuilds remaining path")
	# Half-open/no-pong simulation: ping is never invalidated while OPEN.
	delay_ms = 0
	await wait_real(0.5)
	suppress_pong = true
	app.apply_pong(Time.get_ticks_msec()-25)
	suppressed_since = app.client.last_pong_ms
	var frame_before := Engine.get_process_frames()
	await wait_real(3.05)
	print("LIVENESS scale=%s frames_3s=%d ping=%d open=%s" % [Engine.time_scale,Engine.get_process_frames()-frame_before,app.last_rtt_ms,app.client.is_open()])
	check(app.last_rtt_ms == -1, "PONG absent 3s clears stale ping")
	# Even world traffic must not hide missing PONGs.
	await wait_real(7.1)
	check(app.my_entity_id == 0 and not app.client.game_commands_enabled, "10s PONG watchdog drops session")
	suppress_pong = false
	await wait_playing()
	check(app.session_state == app.SessionState.PLAYING, "watchdog reconnect restores PLAYING after AOI")
	# Force a separate transport drop; stock automatic reconnect must restore it.
	app.client._ws.close()
	await wait_real(0.2)
	check(app.my_entity_id == 0, "disconnect clears old entity")
	check(app.client.send_cmd(Proto.C2S_MOVE, {"path": []}) == -1, "game command rejected without session")
	await wait_playing()
	check(app.session_state == app.SessionState.PLAYING, "transport reconnect restores PLAYING")
	var r_before := results
	rejects.clear()
	# A neighbouring tile on the safe spawn plaza.
	app.send_move([{"x": app.my_pos.x + 1, "y": app.my_pos.y}])
	await wait_real(0.5)
	check(results > r_before and rejects.is_empty(), "restored session accepts MOVE, not 'not in game'")
	# Invalid in-memory credential must fail closed, not keep the old world.
	app._password = "deliberately-invalid"
	app.client._ws.close()
	await wait_real(4.0)
	check(app.session_state == app.SessionState.LOGGED_OUT and app.my_entity_id == 0, "restore failure clears session")
	check(current_scene != null and current_scene.scene_file_path == "res://scenes/boot.tscn", "restore failure returns to login")
	app.client.close()
	print("MOVE_FREEZE failures=%d" % failures)
	quit(1 if failures else 0)

func wait_playing() -> void:
	var deadline := Time.get_ticks_msec() + 35000
	while Time.get_ticks_msec() < deadline:
		if app.session_state == app.SessionState.PLAYING:
			return
		await process_frame
