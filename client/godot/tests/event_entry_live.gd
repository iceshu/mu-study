extends SceneTree

## G1 真服验收（只连本机测试服 ws://127.0.0.1:18080/ws，绝不连生产）。
## 阶段 G1_PHASE=register：注册账号并进图一次，生成存档（外部再把等级改成 15）。
## 阶段 G1_PHASE=enter（默认）：登录 → 走到大天使使者（NPC 6）→ 等入口开放 →
## 通过对话里的「进入 血色城堡」按钮发 1052 → 收 1053 ok、1050 换图到 bloodcastle、1054 状态。
## 账号名/密码由 G1_USER / G1_PASS 传入。

const URL := "ws://127.0.0.1:18080/ws"
const NPC_TPL := 6

var app: Node
var my_pos := Vector2i.ZERO
var npc_pos := Vector2i(-1, -1)
var npc_entity := 0
var entered := false
var move_results: Dictionary = {}
var blocked: Dictionary = {}
var frames: Dictionary = {}
var enter_results: Array = []
var states: Array = []
var schedules: Array = []

func _initialize() -> void:
	call_deferred("_run")

func _fail(msg: String) -> void:
	print("FAIL: ", msg)
	print("frames: ", frames)
	app.client.close()
	quit(1)

func _run() -> void:
	app = root.get_node("GameApp")
	app.offline = false
	# headless --script 下没有 login_ui 来启动静态数据加载；这里自己启动并等就绪，
	# 否则 connect_server 会因 static_data_available() 为假而直接返回。
	app.static_data.start()
	if not await _wait(30.0, func() -> bool: return StaticGameData.is_ready):
		return _fail("静态数据没加载完")
	var phase := OS.get_environment("G1_PHASE")
	var user := OS.get_environment("G1_USER")
	var pw := OS.get_environment("G1_PASS")
	app.client.frame_received.connect(_on_frame)
	app.toast.connect(func(m: String) -> void: print("[toast] ", m))
	app.enter_ok.connect(func(_e: int, _m: String, x: int, y: int, _n: String) -> void:
		my_pos = Vector2i(x, y); entered = true)
	app.connect_server(URL)
	if not await _wait(15.0, func() -> bool: return app.client.is_open()):
		return _fail("连不上本机服务端")
	if phase == "register":
		app.register_account(user, pw, 1)
	else:
		app.login(user, pw)
	if not await _wait(20.0, func() -> bool: return entered):
		return _fail("登录/进图失败")
	print("entered map=%s pos=%s level=%d" % [app.map_id, str(my_pos), app.level])
	if phase == "register":
		await _wait(2.0, func() -> bool: return false)
		print("PASS: registered")
		app.client.close()
		quit(0)
		return
	# 无头 llvmpipe 下进图过渡会卡主线程数秒，服务端发包队列（32）满了会主动断开；
	# GameApp 会自动重连恢复会话。这里等到 PLAYING（game_commands_enabled）再发移动/对话，
	# 否则 send_cmd 直接返回 -1。
	if not await _wait(60.0, func() -> bool: return app.client.game_commands_enabled):
		return _fail("一直没进 PLAYING（game_commands_enabled 始终为假）")
	await _wait(10.0, func() -> bool: return app.level >= 15)
	if app.level < 15:
		return _fail("角色等级 %d < 15" % app.level)
	if not await _wait(20.0, func() -> bool: return npc_entity != 0):
		return _fail("AOI 里没有大天使使者")
	print("npc 6 at %s" % str(npc_pos))
	var guard := 0
	while maxi(absi(npc_pos.x - my_pos.x), absi(npc_pos.y - my_pos.y)) > 2 and guard < 60:
		guard += 1
		if not app.client.game_commands_enabled:
			if not await _wait(20.0, func() -> bool: return app.client.game_commands_enabled):
				return _fail("走路途中掉线后一直没恢复 PLAYING")
			continue
		if not await _step_towards(npc_pos):
			return _fail("走不到 NPC 身边")
	print("at %s next to npc" % str(my_pos))
	if not await _wait(200.0, func() -> bool: return _bc_state() == "open"):
		return _fail("血色城堡入口没开放（schedule=%s）" % str(app.event_schedule))
	print("schedule: ", app.event_schedule)

	# 真实 UI 路径：HUD 对话 → 1033 带 eventId → 进入按钮 → 1052。
	# 掉线重连后 _npc_pending_seq 会失效，且 1033 若晚于 4 秒会被丢弃，循环重试。
	var hud = load("res://scripts/ui/mu_hud.gd").new()
	root.add_child(hud)
	await process_frame
	var found: Array = []
	for attempt in range(4):
		if not app.client.game_commands_enabled:
			if not await _wait(20.0, func() -> bool: return app.client.game_commands_enabled):
				return _fail("对话前掉线后一直没恢复 PLAYING")
		hud.show_npc_dialog(NPC_TPL, "大天使使者")
		hud.request_npc_dialog(NPC_TPL)
		found.clear()
		await _wait(8.0, func() -> bool:
			for b in hud.dialog_actions.get_children():
				if b is Button and b.name == "EventEnterButton" and not b.is_queued_for_deletion():
					found.append(b)
					return true
			return false)
		if not found.is_empty():
			break
		print("dialog attempt %d: no button yet, payload=%s open=%s" % [attempt + 1, str(hud._dialog_payload), str(app.client.is_open())])
	if found.is_empty():
		return _fail("对话里没有「进入」按钮；payload=%s" % str(hud._dialog_payload))
	var button: Button = found[0]
	print("dialog payload eventId=%s button=%s" % [str(hud._dialog_payload.get("eventId", "")), button.text])
	button.pressed.emit()
	# 按下后若掉线，服务端可能已处理 1052；重连会直接进 bloodcastle，1054 每秒推一次。
	if not await _wait(30.0, func() -> bool: return app.map_id == "bloodcastle" and not app.transitioning):
		return _fail("地图没换到 bloodcastle（map=%s results=%s）" % [app.map_id, str(enter_results)])
	if not await _wait(15.0, func() -> bool: return not app.event_state.is_empty()):
		return _fail("没收到 1054")
	print("1053: ", enter_results)
	print("1054: ", app.event_state)
	var banner: Label = null
	for n in root.find_children("EventBanner", "Label", true, false):
		banner = n
	if banner:
		banner.refresh()
		print("banner: ", banner.text, " visible=", banner.visible)
	print("frames: ", frames)
	print("PASS: 1052 → 1053 ok → 1050 map=bloodcastle → 1054 phase=%s" % str(app.event_state.get("phase", "")))
	app.client.close()
	quit(0)

func _bc_state() -> String:
	for row in app.event_schedule:
		if row is Dictionary and str(row.get("id", "")) == "bloodcastle":
			var now_ms := int(Time.get_unix_time_from_system() * 1000.0)
			if int(row.get("opensAt", 0)) <= now_ms and now_ms < int(row.get("startsAt", 0)):
				return "open"
			return str(row.get("state", ""))
	return ""

func _on_frame(cmd: int, seq: int, payload: Variant) -> void:
	frames[cmd] = int(frames.get(cmd, 0)) + 1
	if cmd == Proto.S2C_MOVE_RESULT:
		move_results[seq] = payload
	elif cmd == Proto.S2C_EVENT_ENTER:
		enter_results.append(payload)
	elif cmd == Proto.S2C_AOI_SPAWN and payload is Dictionary:
		for e in payload.get("entities", []):
			if e is Dictionary and str(e.get("kind", "")) == "npc" and int(e.get("tplId", 0)) == NPC_TPL:
				npc_entity = int(e.get("id", 0))
				npc_pos = Vector2i(int(e.get("x", 0)), int(e.get("y", 0)))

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
	candidates.append(my_pos + Vector2i(dx, -dy))
	candidates.append(my_pos + Vector2i(-dx, dy))
	for c in candidates:
		var key := "%d,%d" % [c.x, c.y]
		if blocked.has(key) or c == target:
			continue
		var seq: int = app.client.send_cmd(Proto.C2S_MOVE, {"path": [{"x": c.x, "y": c.y}]})
		if seq < 0:
			return false
		await _wait(1.5, func() -> bool: return move_results.has(seq))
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

func _wait(seconds: float, cond: Callable) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < deadline:
		if cond.call():
			return true
		await process_frame
	return bool(cond.call())
