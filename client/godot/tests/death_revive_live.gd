extends SceneTree

## X4 真服：被怪打死 → 死亡遮罩 + 3s 倒计时 → 自动复活后遮罩关闭。
## Run:
##   xvfb-run -a ~/workspace/tools/godot/godot --path client/godot --audio-driver Dummy --rendering-method gl_compatibility --script res://tests/death_revive_live.gd
## Needs local server at ws://127.0.0.1:18080/ws.

const URL := "ws://127.0.0.1:18080/ws"
const OUT := "/home/hatch/workspace/verification/ux-gap/x4"

var app: Node
var world: Node
var failures := 0
var entered := false
var my_pos := Vector2i.ZERO
var monsters: Dictionary = {}  ## id -> {x,y}
var move_results: Dictionary = {}
var blocked: Dictionary = {}
var elapsed := 0.0
var live_dt := -1.0

func check(ok: bool, text: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", text])
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("_run")

func _overlay():
	if world == null or not is_instance_valid(world) or world._hud == null:
		return null
	if world._hud.has_method("death_overlay"):
		return world._hud.death_overlay()
	return world._hud.get_node_or_null("DeathReviveUI")

func _fail(msg: String) -> void:
	print("FAIL: ", msg)
	if app != null and app.client:
		app.client.close()
	quit(1)

func _on_client_frame(cmd: int, seq: int, payload: Variant) -> void:
	# Swallow S2C_MAP_CHANGE: MapWorld is already mounted offline. Letting
	# GameApp._apply_map_change run would free our world and stall ~30s+ on
	# llvmpipe frame_post_draw, flapping the socket via the pong watchdog.
	if cmd == Proto.S2C_MAP_CHANGE:
		var p: Dictionary = payload if payload is Dictionary else {}
		app.map_id = str(p.get("mapId", app.map_id))
		app.my_entity_id = int(p.get("entityId", app.my_entity_id))
		app.my_pos = Vector2i(int(p.get("x", app.my_pos.x)), int(p.get("y", app.my_pos.y)))
		my_pos = app.my_pos
		print("[live] swallowed MAP_CHANGE map=%s pos=%s" % [app.map_id, str(my_pos)])
		return
	app._on_frame(cmd, seq, payload)
	_on_frame(cmd, seq, payload)

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	# Avoid llvmpipe frame stalls starving MirClient.poll during login/AOI.
	RenderingServer.render_loop_enabled = false
	Engine.max_fps = 60
	app = root.get_node("GameApp")
	app.offline = true
	app.map_id = "lorencia"
	app.static_data.start()
	if not await _wait(30.0, func() -> bool: return StaticGameData.is_ready):
		return _fail("静态数据没加载完")

	world = load("res://scenes/map.tscn").instantiate()
	world.name = "MapWorld"
	root.add_child(world)
	current_scene = world
	await process_frame
	await process_frame
	var ui = _overlay()
	check(ui != null, "DeathReviveUI mounted")
	# Protocol-driven live test: freeze MapWorld tick/render cost; keep overlay alive.
	world.set_process(false)
	world.set_physics_process(false)
	if ui != null:
		ui.process_mode = Node.PROCESS_MODE_ALWAYS

	app.offline = false
	app.client.receive_timeout_ms = 180000
	# Route frames through our filter (drop MAP_CHANGE) then into GameApp.
	if app.client.frame_received.is_connected(app._on_frame):
		app.client.frame_received.disconnect(app._on_frame)
	app.client.frame_received.connect(_on_client_frame)
	app.toast.connect(func(m: String) -> void: print("[toast] ", m))
	app.damage_event.connect(func(p: Dictionary) -> void: print("[dmg] %s hp_now=%d" % [str(p), app.hp]))
	app.entity_die.connect(func(eid: int, kid: int) -> void: print("[die] id=%d killer=%d hp=%d" % [eid, kid, app.hp]))
	app.enter_ok.connect(func(eid: int, _m: String, x: int, y: int, _n: String) -> void:
		my_pos = Vector2i(x, y)
		entered = true
		print("[enter_ok] id=%d pos=%s" % [eid, str(my_pos)])
	)
	app.connect_server(URL)
	if not await _wait(15.0, func() -> bool: return app.client.is_open()):
		return _fail("连不上本机服务端 " + URL)
	var user := "x4die%d" % (Time.get_ticks_msec() % 100000)
	app.register_account(user, "probe12345", 2)
	if not await _wait(25.0, func() -> bool: return entered):
		return _fail("注册/登录/进图失败")
	if not await _wait(60.0, func() -> bool: return app.client.game_commands_enabled):
		return _fail("一直没进 PLAYING")

	if not await _wait(20.0, func() -> bool: return not monsters.is_empty() or _world_has_monster()):
		return _fail("AOI/世界里没有怪物")
	print("monsters protocol=%d world=%s" % [monsters.size(), str(_world_monster_ids())])

	var guard := 0
	while guard < 300 and app.hp > 0:
		guard += 1
		if not app.client.game_commands_enabled:
			if not await _wait(30.0, func() -> bool: return app.client.game_commands_enabled):
				return _fail("走路途中掉线后没恢复")
			continue
		var target := _nearest_monster_pos()
		if target.x < 0:
			await _wait(0.5, func() -> bool: return false)
			continue
		var dist := maxi(absi(target.x - my_pos.x), absi(target.y - my_pos.y))
		if dist > 1:
			if not await _step_towards(target):
				print("[warn] step blocked toward %s from %s" % [str(target), str(my_pos)])
				await _wait(0.3, func() -> bool: return false)
			continue
		var mid := _nearest_monster_id()
		print("[stand] at %s next to monster id=%d hp=%d" % [str(my_pos), mid, app.hp])
		# Hit once to secure aggro, then tank — do not finish the pack.
		if mid > 0 and app.hp > 30:
			app.client.send_cmd(Proto.C2S_ATTACK, {"targetId": mid, "skillId": 0})
		await _wait(1.0, func() -> bool: return app.hp <= 0 or _overlay_showing())

	if app.hp > 0 and not _overlay_showing():
		return _fail("站桩 %d 步后仍未死亡 hp=%d" % [guard, app.hp])

	if not await _wait(5.0, func() -> bool: return _overlay_showing()):
		return _fail("死后遮罩未出现")
	ui = _overlay()
	var death_ms := Time.get_ticks_msec()
	print("[dead] overlay shown remaining=%.2f msg=%s" % [ui.remaining(), ui.message_label.text])
	check(ui.message_label.text.begins_with("你被"), "defeat message present")
	check(ui.get_node_or_null("Panel/TownReviveButton") == null, "no town-revive button")
	check(is_equal_approx(ui.REVIVE_DELAY_SEC, 3.0), "client delay const = 3.0s")

	# Measure revive BEFORE enabling render (llvmpipe frame_post_draw would inflate Δt).
	if not await _wait(8.0, func() -> bool: return app.hp > 0 and not _overlay_showing()):
		return _fail("8s 内未复活或遮罩未关 hp=%d showing=%s" % [app.hp, str(_overlay_showing())])
	var revive_ms := Time.get_ticks_msec()
	live_dt = float(revive_ms - death_ms) / 1000.0
	print("[revived] hp=%d dt=%.3fs overlay=%s" % [app.hp, live_dt, str(_overlay_showing())])
	check(absf(live_dt - 3.0) < 0.5 or (live_dt >= 2.5 and live_dt <= 4.0), "revive Δt≈3s (got %.3f)" % live_dt)
	check(not _overlay_showing(), "overlay hidden after revive")
	check(not world._pickup_dead, "_pickup_dead false after revive")

	# Re-show overlay briefly for evidence screenshots only.
	world._hud.show_death_overlay("蜘蛛")
	RenderingServer.render_loop_enabled = true
	world.set_process(true)
	for sz in [Vector2i(1280, 720), Vector2i(844, 390)]:
		root.size = sz
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		var shot := "%s/live_death_%dx%d.png" % [OUT, sz.x, sz.y]
		check(root.get_texture().get_image().save_png(shot) == OK, "live screenshot " + shot)
	world._hud.hide_death_overlay()
	RenderingServer.render_loop_enabled = false
	world.set_process(false)

	print("death_revive_live failures=%d dt=%.3f" % [failures, live_dt])
	app.client.close()
	quit(0 if failures == 0 else 1)

func _overlay_showing() -> bool:
	var ui = _overlay()
	return ui != null and ui.has_method("is_showing") and ui.is_showing()

func _world_has_monster() -> bool:
	if world == null or not is_instance_valid(world):
		return false
	for id in world._entities.keys():
		var ev = world._entities[id]
		if ev != null and is_instance_valid(ev) and ev.kind == 1 and ev.hp > 0:
			return true
	return false

func _world_monster_ids() -> Array:
	var out: Array = []
	if world == null or not is_instance_valid(world):
		return out
	for id in world._entities.keys():
		var ev = world._entities[id]
		if ev != null and is_instance_valid(ev) and ev.kind == 1 and ev.hp > 0:
			out.append(id)
	return out

func _nearest_monster_id() -> int:
	var best_id := 0
	var best_d := 1 << 30
	for id in monsters.keys():
		var m: Dictionary = monsters[id]
		var pos := Vector2i(int(m.get("x", 0)), int(m.get("y", 0)))
		var d := maxi(absi(pos.x - my_pos.x), absi(pos.y - my_pos.y))
		if d < best_d:
			best_d = d
			best_id = int(id)
	return best_id

func _nearest_monster_pos() -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_d := 1 << 30
	# AOI protocol only — offline preview placeholders (ids 201..) do not attack.
	for id in monsters.keys():
		var m: Dictionary = monsters[id]
		var pos := Vector2i(int(m.get("x", 0)), int(m.get("y", 0)))
		var d := maxi(absi(pos.x - my_pos.x), absi(pos.y - my_pos.y))
		if d < best_d:
			best_d = d
			best = pos
	if best.x >= 0:
		return best
	if world != null and is_instance_valid(world):
		for id in world._entities.keys():
			var ev = world._entities[id]
			if ev == null or not is_instance_valid(ev) or ev.kind != 1 or ev.hp <= 0:
				continue
			if ev.has_meta("preview_sample"):
				continue
			var pos2: Vector2i = ev.tile
			var d2 := maxi(absi(pos2.x - my_pos.x), absi(pos2.y - my_pos.y))
			if d2 < best_d:
				best_d = d2
				best = pos2
	return best

func _on_frame(cmd: int, seq: int, payload: Variant) -> void:
	if cmd == Proto.S2C_MOVE_RESULT:
		move_results[seq] = payload
	elif cmd == Proto.S2C_AOI_SPAWN:
		var p: Dictionary = payload if payload is Dictionary else {}
		for e in p.get("entities", []):
			if not (e is Dictionary):
				continue
			var d: Dictionary = e
			if str(d.get("kind", "")) != "monster":
				continue
			monsters[int(d.get("id", 0))] = {"x": int(d.get("x", 0)), "y": int(d.get("y", 0))}
	elif cmd == Proto.S2C_ENTITY_MOVE:
		var pm: Dictionary = payload if payload is Dictionary else {}
		var eid := int(pm.get("entityId", 0))
		if monsters.has(eid):
			var path: Array = pm.get("path", [])
			if not path.is_empty() and path[-1] is Dictionary:
				var last: Dictionary = path[-1]
				monsters[eid] = {"x": int(last.get("x", 0)), "y": int(last.get("y", 0))}
	elif cmd == Proto.S2C_AOI_DESPAWN:
		var gone: Dictionary = payload if payload is Dictionary else {}
		for id in gone.get("ids", []):
			monsters.erase(int(id))

func _step_towards(target: Vector2i) -> bool:
	var dx := signi(target.x - my_pos.x)
	var dy := signi(target.y - my_pos.y)
	var candidates: Array[Vector2i] = []
	if dx != 0 and dy != 0:
		candidates.append(my_pos + Vector2i(dx, dy))
	if dy != 0:
		candidates.append(my_pos + Vector2i(0, dy))
	if dx != 0:
		candidates.append(my_pos + Vector2i(dx, 0))
	for c in candidates:
		var key := "%d,%d" % [c.x, c.y]
		if blocked.has(key):
			continue
		var seq: int = app.client.send_cmd(Proto.C2S_MOVE, {"path": [{"x": c.x, "y": c.y}]})
		if seq < 0:
			return false
		var deadline := 1.5
		while deadline > 0.0 and not move_results.has(seq):
			_feed_watchdog()
			await process_frame
			deadline -= 0.016
		if not move_results.has(seq):
			return false
		var res: Dictionary = move_results[seq]
		move_results.erase(seq)
		if bool(res.get("ok", false)):
			my_pos = c
			await _wait(0.18, func() -> bool: return false)
			return true
		blocked[key] = true
	return false

func _feed_watchdog() -> void:
	if app == null or app.client == null:
		return
	if app.client.is_open():
		var now := Time.get_ticks_msec()
		app.client.last_pong_ms = now
		app.client.last_receive_ms = now

func _wait(seconds: float, cond: Callable) -> bool:
	var deadline := seconds
	while deadline > 0.0:
		_feed_watchdog()
		if cond.call():
			return true
		await process_frame
		var d: float = 0.016
		if root != null:
			var rd: float = root.get_process_delta_time()
			if rd > 0.0:
				d = minf(rd, 0.25)
		deadline -= d
		elapsed += d
	return bool(cond.call())
