extends SceneTree

## G5 真服验收（只连本机测试服 ws://127.0.0.1:18080/ws，绝不连生产）。
## 双客户端进程，进程间只靠服务端协调：
##   注册：G5_PHASE=register + G5_USER/G5_PASS（每个账号各跑一次）。
##   验收：同时跑两个进程——
##     G5_ROLE=alice（账号 G5_USER_A）：登录 → 发世界消息 → 等 bob 回覆入框
##       → 空消息不发（本地）→ 长消息（200 字）本地拦截。
##     G5_ROLE=bob（账号 G5_USER_B）：登录 → 等 alice 世界消息入框 → 回一条。
## 环境变量：G5_USER_A / G5_PASS_A / G5_USER_B / G5_PASS_B；
##   G5_ROLE=alice|bob；G5_PHASE=register 时只注册 G5_USER/G5_PASS。
## 先起 bob 进程，约 10 秒后再起 alice 进程。
## 本脚本只写、由协调员跑；本跑不启动测试服。

const URL := "ws://127.0.0.1:18080/ws"

var app: Node
var entered := false
var frames: Dictionary = {}
var chat_inbox: Array = [] # 1014 payloads
var sys_notices: Array = []
var sent_cmds: Array = []

func _initialize() -> void:
	call_deferred("_run")

func _fail(msg: String) -> void:
	print("FAIL: ", msg)
	print("frames: ", frames)
	print("1014: ", chat_inbox)
	if app and app.client:
		app.client.close()
	quit(1)

func _fail_here(msg: String) -> bool:
	print("FAIL: ", msg)
	print("frames: ", frames)
	print("1014: ", chat_inbox)
	return false

func _run() -> void:
	app = root.get_node("GameApp")
	app.offline = false
	app.static_data.start()
	if not await _wait(30.0, func() -> bool: return StaticGameData.is_ready):
		return _fail("静态数据没加载完")
	var phase := OS.get_environment("G5_PHASE")
	if phase == "register":
		var user := OS.get_environment("G5_USER")
		var pw := OS.get_environment("G5_PASS")
		if user.is_empty() or pw.is_empty():
			return _fail("注册阶段需要 G5_USER / G5_PASS")
		app.connect_server(URL)
		if not await _wait(15.0, func() -> bool: return app.client.is_open()):
			return _fail("注册阶段连不上本机服务端")
		app.register_account(user, pw, 1)
		await _wait(2.0, func() -> bool: return false)
		print("PASS: registered ", user)
		app.client.close()
		quit(0)
		return
	var role := OS.get_environment("G5_ROLE")
	var user_a := OS.get_environment("G5_USER_A")
	var pass_a := OS.get_environment("G5_PASS_A")
	var user_b := OS.get_environment("G5_USER_B")
	var pass_b := OS.get_environment("G5_PASS_B")
	if user_a.is_empty() or pass_a.is_empty() or user_b.is_empty() or pass_b.is_empty():
		return _fail("需要 G5_USER_A/G5_PASS_A/G5_USER_B/G5_PASS_B")
	if role != "alice" and role != "bob":
		return _fail("G5_ROLE 须为 alice|bob")
	var me := user_a if role == "alice" else user_b
	var pw := pass_a if role == "alice" else pass_b
	app.client.frame_received.connect(_on_frame)
	app.inventory_command_requested.connect(func(cmd: int, payload: Dictionary) -> void:
		sent_cmds.append({"cmd": cmd, "payload": payload.duplicate(true)})
	)
	app.toast.connect(func(m: String) -> void: print("[toast] ", m))
	app.enter_ok.connect(func(_e: int, _m: String, _x: int, _y: int, _n: String) -> void:
		entered = true)
	app.connect_server(URL)
	if not await _wait(15.0, func() -> bool: return app.client.is_open()):
		return _fail("连不上本机服务端")
	app.login(me, pw)
	if not await _wait(20.0, func() -> bool: return entered):
		return _fail("登录/进图失败 role=" + role)
	if not await _wait(60.0, func() -> bool: return app.client.game_commands_enabled):
		return _fail("一直没进 PLAYING role=" + role)
	print("entered role=%s user=%s chat=%d" % [role, me, app.chat_messages.size()])
	var ok := false
	if role == "alice":
		ok = await _run_alice(user_a, user_b)
	else:
		ok = await _run_bob(user_a, user_b)
	if app.client:
		app.client.close()
	quit(0 if ok else 1)

func _run_alice(user_a: String, user_b: String) -> bool:
	if not await _wait(20.0, func() -> bool: return app.client.is_open() and app.client.game_commands_enabled):
		return _fail_here("alice 发送前连接未就绪")
	var marker := "g5-hello-%d" % Time.get_ticks_msec()
	chat_inbox.clear()
	var sent_ok := false
	for attempt in range(3):
		if not await _wait(15.0, func() -> bool: return app.client.is_open() and app.client.game_commands_enabled):
			continue
		# 避开节流：每次尝试前等 1.1s
		await _wait(1.1, func() -> bool: return false)
		app._chat_last_sent_ms = 0
		if app.request_chat("world", marker):
			sent_ok = true
			break
		print("alice send attempt %d failed" % [attempt + 1])
	if not sent_ok:
		return _fail_here("alice 未能发出世界消息")
	# 自己也会收到全服广播 1014
	if not await _wait(20.0, func() -> bool: return _has_chat_from(user_a, marker)):
		return _fail_here("alice 自己未收到 1014 回显 marker=" + marker)
	print("alice echo ok: ", marker)
	# 等 bob 回复
	var reply_prefix := "g5-reply-"
	if not await _wait(90.0, func() -> bool: return _has_chat_from_prefix(user_b, reply_prefix)):
		return _fail_here("90 秒内未收到 bob 回复，inbox=" + str(chat_inbox))
	print("alice got bob reply")
	# 空消息不发
	var before: int = _count_from(user_b)
	sent_cmds.clear()
	app._chat_last_sent_ms = 0
	var empty_sent: bool = app.request_chat("world", "")
	if empty_sent:
		return _fail_here("empty should be rejected")
	var emitted_empty := false
	for row in sent_cmds:
		if int(row.get("cmd", 0)) == 1013:
			emitted_empty = true
	if emitted_empty:
		return _fail_here("empty must not emit 1013")
	await _wait(2.0, func() -> bool: return false)
	if _count_from(user_b) != before:
		return _fail_here("empty somehow added remote chat")
	# 长消息（200 字）客户端拦截
	sent_cmds.clear()
	app._chat_last_sent_ms = 0
	var long_text := "字".repeat(200)
	var long_ok: bool = app.request_chat("world", long_text)
	if long_ok:
		return _fail_here("200 runes should be rejected")
	var emitted_long := false
	for row2 in sent_cmds:
		if int(row2.get("cmd", 0)) == 1013:
			emitted_long = true
	if emitted_long:
		return _fail_here("200 runes must not emit 1013")
	print("frames: ", frames)
	print("PASS: alice 发世界消息 → 收到 bob 回复；空/长消息本地拦截")
	return true

func _run_bob(user_a: String, user_b: String) -> bool:
	var hello_prefix := "g5-hello-"
	if not await _wait(120.0, func() -> bool: return _has_chat_from_prefix(user_a, hello_prefix)):
		return _fail_here("120 秒内未收到 alice 世界消息")
	print("bob got alice hello")
	if not await _wait(20.0, func() -> bool: return app.client.is_open() and app.client.game_commands_enabled):
		return _fail_here("bob 回复前连接未就绪")
	await _wait(1.1, func() -> bool: return false)
	app._chat_last_sent_ms = 0
	var reply := "g5-reply-%d" % Time.get_ticks_msec()
	var sent_ok := false
	for attempt in range(3):
		if not await _wait(15.0, func() -> bool: return app.client.is_open() and app.client.game_commands_enabled):
			continue
		await _wait(1.1, func() -> bool: return false)
		app._chat_last_sent_ms = 0
		if app.request_chat("world", reply):
			sent_ok = true
			break
	if not sent_ok:
		return _fail_here("bob 未能发出回复")
	if not await _wait(20.0, func() -> bool: return _has_chat_from(user_b, reply)):
		return _fail_here("bob 自己未收到 1014 回显")
	print("frames: ", frames)
	print("PASS: bob 收到 alice 消息并回复，1014 全程正确")
	return true

func _has_chat_from(from_name: String, text: String) -> bool:
	for row in app.chat_messages:
		if not (row is Dictionary):
			continue
		var m: Dictionary = row
		if str(m.get("channel", "")) != "world":
			continue
		if str(m.get("fromName", "")) == from_name and str(m.get("text", "")) == text:
			return true
	return false

func _has_chat_from_prefix(from_name: String, prefix: String) -> bool:
	for row in app.chat_messages:
		if not (row is Dictionary):
			continue
		var m: Dictionary = row
		if str(m.get("channel", "")) != "world":
			continue
		if str(m.get("fromName", "")) == from_name and str(m.get("text", "")).begins_with(prefix):
			return true
	return false

func _count_from(from_name: String) -> int:
	var n := 0
	for row in app.chat_messages:
		if row is Dictionary and str(row.get("fromName", "")) == from_name:
			n += 1
	return n

func _on_frame(cmd: int, _seq: int, payload: Variant) -> void:
	frames[cmd] = int(frames.get(cmd, 0)) + 1
	if cmd == Proto.S2C_CHAT and payload is Dictionary:
		chat_inbox.append(payload.duplicate(true))
	elif cmd == Proto.S2C_SYS_NOTICE and payload is Dictionary:
		sys_notices.append(payload.duplicate(true))

func _wait(seconds: float, cond: Callable) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < deadline:
		if cond.call():
			return true
		await process_frame
	return bool(cond.call())
