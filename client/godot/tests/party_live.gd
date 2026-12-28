extends SceneTree

## G4 真服验收（只连本机测试服 ws://127.0.0.1:18080/ws，绝不连生产）。
## 双客户端进程，进程间只靠服务端协调：
##   注册：G4_PHASE=register + G4_USER/G4_PASS（每个账号各跑一次）。
##   验收：同时跑两个进程——
##     G4_ROLE=inviter（账号 G4_USER_A）：登录 → 等 AOI 里出现被邀方
##       → 发 1057 → 等双方 1061 成员数为 2 → PK 开/关各一次（等 1072，
##       GameApp.pk_mode 跟着变）→ 等被邀方离队后 1061 成员数回到 1。
##     G4_ROLE=invitee（账号 G4_USER_B）：登录 → 等 1058 → 回 1059 接受
##       → 等 1061 成员数为 2 → 3 秒后发 1060 离队 → 等 1061 成员为空。
## 环境变量：G4_USER_A / G4_PASS_A / G4_USER_B / G4_PASS_B；
##   G4_ROLE=inviter|invitee；G4_PHASE=register 时只注册 G4_USER/G4_PASS。
## 先起 invitee 进程，约 10 秒后再起 inviter 进程。

const URL := "ws://127.0.0.1:18080/ws"

var app: Node
var entered := false
var frames: Dictionary = {}
var party_syncs: Array = []
var party_results: Array = []
var pk_states: Array = []
var invites: Array = []
var aoi_players: Dictionary = {} # name -> entity id（最近一次 AOI 所见）

func _initialize() -> void:
	call_deferred("_run")

func _fail(msg: String) -> void:
	print("FAIL: ", msg)
	print("frames: ", frames)
	print("1061: ", party_syncs)
	print("1062: ", party_results)
	print("1072: ", pk_states)
	print("1058: ", invites)
	if app and app.client:
		app.client.close()
	quit(1)

func _fail_here(msg: String) -> bool:
	print("FAIL: ", msg)
	print("frames: ", frames)
	print("1061: ", party_syncs)
	print("1062: ", party_results)
	print("1072: ", pk_states)
	print("1058: ", invites)
	return false

func _run() -> void:
	app = root.get_node("GameApp")
	app.offline = false
	app.static_data.start()
	if not await _wait(30.0, func() -> bool: return StaticGameData.is_ready):
		return _fail("静态数据没加载完")
	var phase := OS.get_environment("G4_PHASE")
	if phase == "register":
		var user := OS.get_environment("G4_USER")
		var pw := OS.get_environment("G4_PASS")
		if user.is_empty() or pw.is_empty():
			return _fail("注册阶段需要 G4_USER / G4_PASS")
		app.connect_server(URL)
		if not await _wait(15.0, func() -> bool: return app.client.is_open()):
			return _fail("注册阶段连不上本机服务端")
		app.register_account(user, pw, 1)
		await _wait(2.0, func() -> bool: return false)
		print("PASS: registered ", user)
		app.client.close()
		quit(0)
		return
	var role := OS.get_environment("G4_ROLE")
	var user_a := OS.get_environment("G4_USER_A")
	var pass_a := OS.get_environment("G4_PASS_A")
	var user_b := OS.get_environment("G4_USER_B")
	var pass_b := OS.get_environment("G4_PASS_B")
	if user_a.is_empty() or pass_a.is_empty() or user_b.is_empty() or pass_b.is_empty():
		return _fail("需要 G4_USER_A/G4_PASS_A/G4_USER_B/G4_PASS_B")
	var me := user_a if role == "inviter" else user_b
	var pw := pass_a if role == "inviter" else pass_b
	app.client.frame_received.connect(_on_frame)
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
	print("entered role=%s user=%s party=%d pk=%s" % [role, me, app.party_members.size(), str(app.pk_mode)])
	# 子流程返回 bool（quit() 只推迟到帧末才退出，不能靠它截断流程）。
	var ok := false
	if role == "inviter":
		ok = await _run_inviter(user_a, user_b)
	else:
		ok = await _run_invitee(user_b)
	if app.client:
		app.client.close()
	quit(0 if ok else 1)

func _run_inviter(user_a: String, user_b: String) -> bool:
	# 等被邀方出现在 AOI（同图同出生点，应很快；给 60 秒容忍对方晚起）。
	if not await _wait(60.0, func() -> bool: return aoi_players.has(user_b)):
		return _fail_here("AOI 里一直没出现被邀方 " + user_b + "（seen=" + str(aoi_players.keys()) + ")")
	print("found invitee entity=%s" % str(aoi_players.get(user_b, -1)))
	var joined := false
	for attempt in range(3):
		if not await _wait(20.0, func() -> bool: return app.client.is_open() and app.client.game_commands_enabled):
			continue
		var target: int = int(aoi_players.get(user_b, -1))
		if target <= 0:
			continue
		party_syncs.clear()
		app.request_party_invite(target)
		if await _wait(15.0, func() -> bool: return _party_size() == 2):
			joined = true
			break
		print("invite attempt %d 未成队（当前成员 %d）" % [attempt + 1, _party_size()])
	if not joined:
		return _fail_here("邀请 3 次后仍未成队，1061=" + str(party_syncs))
	var names := _party_names()
	print("party formed: ", names)
	if not (user_a in names and user_b in names):
		return _fail_here("1061 成员名不对：%s（want %s + %s）" % [str(names), user_a, user_b])
	# PK 开关：1071 on → 1072 → pk_mode true；再关 → false。
	if not await _wait(20.0, func() -> bool: return app.client.is_open() and app.client.game_commands_enabled):
		return _fail_here("PK 测试前连接未就绪")
	pk_states.clear()
	app.request_pk_mode(true)
	if not await _wait(10.0, func() -> bool: return app.pk_mode == true):
		return _fail_here("1071 on 后 pk_mode 未变 true，1072=" + str(pk_states))
	pk_states.clear()
	app.request_pk_mode(false)
	if not await _wait(10.0, func() -> bool: return app.pk_mode == false):
		return _fail_here("1071 off 后 pk_mode 未变 false，1072=" + str(pk_states))
	print("pk toggle ok (on->off, 1072 跟随）")
	# 等被邀方离队：服务端规则（party.go:152-155）是剩 1 人即解散队伍，
	# 双方都收到空 1061，所以这里等成员数到 0，不是回到 1。
	if not await _wait(60.0, func() -> bool: return _party_size() == 0):
		return _fail_here("被邀方离队后 1061 未清空，1061=" + str(party_syncs))
	print("party after leave: ", _party_names())
	print("frames: ", frames)
	print("PASS: inviter 邀请→成队→PK 开关→对方离队后队伍解散（1061 为空），全程正确")
	return true

func _run_invitee(_user_b: String) -> bool:
	if not await _wait(120.0, func() -> bool: return not invites.is_empty()):
		return _fail_here("120 秒内没收到 1058 邀请")
	var inv: Dictionary = invites[invites.size() - 1]
	print("got invite: ", inv)
	if not await _wait(20.0, func() -> bool: return app.client.is_open() and app.client.game_commands_enabled):
		return _fail_here("回 1059 前连接未就绪")
	app.request_party_reply(true)
	if not await _wait(30.0, func() -> bool: return _party_size() == 2):
		return _fail_here("接受后 30 秒内 1061 成员数未到 2，1061=" + str(party_syncs))
	print("invitee joined: ", _party_names())
	await _wait(3.0, func() -> bool: return false)
	if not await _wait(20.0, func() -> bool: return app.client.is_open() and app.client.game_commands_enabled):
		return _fail_here("离队前连接未就绪")
	app.request_party_leave()
	if not await _wait(30.0, func() -> bool: return _party_size() == 0):
		return _fail_here("离队后 30 秒内 1061 未清空，1061=" + str(party_syncs))
	print("frames: ", frames)
	print("PASS: invitee 收到邀请→接受→成队→离队，1061 全程正确")
	return true

func _party_size() -> int:
	return app.party_members.size()

func _party_names() -> Array:
	var names: Array = []
	for row in app.party_members:
		if row is Dictionary:
			names.append(str(row.get("name", "?")))
	return names

func _on_frame(cmd: int, seq: int, payload: Variant) -> void:
	frames[cmd] = int(frames.get(cmd, 0)) + 1
	if cmd == Proto.S2C_PARTY_SYNC and payload is Dictionary:
		party_syncs.append(payload.duplicate(true))
	elif cmd == Proto.S2C_PARTY_RESULT and payload is Dictionary:
		party_results.append(payload.duplicate(true))
	elif cmd == Proto.S2C_PK_STATE and payload is Dictionary:
		pk_states.append(payload.duplicate(true))
	elif cmd == Proto.S2C_PARTY_INVITE and payload is Dictionary:
		invites.append(payload.duplicate(true))
	elif cmd == Proto.S2C_AOI_SPAWN and payload is Dictionary:
		for e in payload.get("entities", []):
			if e is Dictionary and str(e.get("kind", "")) == "player":
				aoi_players[str(e.get("name", ""))] = int(e.get("id", 0))
	elif cmd == Proto.S2C_AOI_DESPAWN and payload is Dictionary:
		for id in payload.get("ids", []):
			for k in aoi_players.keys():
				if int(aoi_players[k]) == int(id):
					aoi_players.erase(k)

func _wait(seconds: float, cond: Callable) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < deadline:
		if cond.call():
			return true
		await process_frame
	return bool(cond.call())
