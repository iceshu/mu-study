extends SceneTree

## G3 真服验收（只连本机测试服 ws://127.0.0.1:18080/ws，绝不连生产）。
## 流程：登录 → 若无剩余点数则下线改测试库 FreePoints=5 后重登
## → 开装备面板点"力量 +" → 等 1044 成功 + 服务端 AttrSync
## → 核对力量 +1、剩余点数 -1、攻击按 AttrSync 刷新。
## 环境变量：G3_USER / G3_PASS；G3_PHASE=register 先注册一次（再跑默认验收）；
## G3_DB（本机测试库路径，默认 ~/workspace/mu-game-work/g3-accept/data/mirserver.db）。

const URL := "ws://127.0.0.1:18080/ws"
const DEFAULT_DB := "/home/hatch/workspace/mu-game-work/g3-accept/data/mirserver.db"

var app: Node
var my_pos := Vector2i.ZERO
var entered := false
var frames: Dictionary = {}
var add_results: Array = []
var attr_syncs: Array = []

func _initialize() -> void:
	call_deferred("_run")

func _fail(msg: String) -> void:
	print("FAIL: ", msg)
	print("frames: ", frames)
	print("1044: ", add_results)
	if app and app.client:
		app.client.close()
	quit(1)

func _run() -> void:
	app = root.get_node("GameApp")
	app.offline = false
	app.static_data.start()
	if not await _wait(30.0, func() -> bool: return StaticGameData.is_ready):
		return _fail("静态数据没加载完")
	var user := OS.get_environment("G3_USER")
	var pw := OS.get_environment("G3_PASS")
	if user.is_empty() or pw.is_empty():
		return _fail("需要 G3_USER / G3_PASS")
	var phase := OS.get_environment("G3_PHASE")
	if phase == "register":
		app.connect_server(URL)
		if not await _wait(15.0, func() -> bool: return app.client.is_open()):
			return _fail("注册阶段连不上本机服务端")
		app.register_account(user, pw, 1)
		await _wait(2.0, func() -> bool: return false)
		print("PASS: registered")
		app.client.close()
		quit(0)
		return
	var db := OS.get_environment("G3_DB")
	if db.is_empty():
		db = DEFAULT_DB
	app.client.frame_received.connect(_on_frame)
	app.toast.connect(func(m: String) -> void: print("[toast] ", m))
	app.enter_ok.connect(func(_e: int, _m: String, x: int, y: int, _n: String) -> void:
		my_pos = Vector2i(x, y); entered = true)
	if not await _login(user, pw):
		return _fail("登录/进图失败")
	print("entered map=%s pos=%s level=%d free=%d str=%d atk=%s" % [
		app.map_id, str(my_pos), app.level, app.free_points, app.stat_str,
		str(app.latest_attrs.get("atk", "?"))])
	if not await _wait(60.0, func() -> bool: return app.client.game_commands_enabled):
		return _fail("一直没进 PLAYING")
	# 没有剩余点数时下线改库再重登（G2 同款做法：服务端落盘后改 SQLite）。
	if app.free_points < 1:
		print("free_points=0; logout, seed FreePoints=5, re-login")
		app.client.close()
		entered = false
		await _wait(1.5, func() -> bool: return false)
		if not _seed_free_points(db, user, 5):
			return _fail("未能种入剩余点数到测试库")
		if not await _login(user, pw):
			return _fail("种点数后登录失败")
		if not await _wait(60.0, func() -> bool: return app.client.game_commands_enabled):
			return _fail("种点数后没进 PLAYING")
		print("after seed free=%d str=%d atk=%s" % [
			app.free_points, app.stat_str, str(app.latest_attrs.get("atk", "?"))])
		if app.free_points < 1:
			return _fail("种点数后仍无剩余点数")

	var str0: int = app.stat_str
	var free0: int = app.free_points
	var atk0: Variant = app.latest_attrs.get("atk", null)
	var hud = load("res://scripts/ui/mu_hud.gd").new()
	root.add_child(hud)
	await process_frame
	hud.open_equip()
	await process_frame
	if hud._panel != "equip":
		return _fail("打不开装备面板")
	var plus: Button = hud._equip_panel.plus_button("str")
	if plus == null or not plus.visible:
		return _fail("力量 + 按钮不可见（free=%d）" % app.free_points)
	# 无头 llvmpipe 下进图过渡会卡主线程、服务端发包队列满会主动断开；
	# GameApp 自动重连恢复会话。点 + 前须确认连接与 PLAYING 就绪，
	# 若中途掉线则等恢复后按服务端最新数值重判，绝不盲目重按（避免多扣点）。
	var added := false
	for attempt in range(3):
		if app.stat_str == str0 + 1 and app.free_points == free0 - 1:
			added = true
			break
		if not await _wait(20.0, func() -> bool: return app.client.is_open() and app.client.game_commands_enabled):
			continue
		if app.stat_str == str0 + 1 and app.free_points == free0 - 1:
			added = true
			break
		add_results.clear()
		var sync_count_before := int(frames.get(Proto.S2C_ATTR_SYNC, 0))
		plus.pressed.emit()
		if await _wait(10.0, func() -> bool: return not add_results.is_empty() and bool(add_results[add_results.size() - 1].get("ok", false))):
			if await _wait(10.0, func() -> bool: return int(frames.get(Proto.S2C_ATTR_SYNC, 0)) > sync_count_before):
				added = true
				break
		print("add attempt %d 未确认，掉线恢复后重判（当前 str=%d free=%d）" % [attempt + 1, app.stat_str, app.free_points])
	if not added:
		return _fail("点 + 后没收到成功 1044 且数值未变：%s" % str(add_results))
	if not add_results.is_empty():
		print("1044: %s" % str(add_results[add_results.size() - 1]))
	else:
		print("1044 未观测到（掉线重连后按数值重判成功）")
	print("after add str=%d (was %d) free=%d (was %d) atk=%s (was %s) latest_attrs.str=%s" % [
		app.stat_str, str0, app.free_points, free0,
		str(app.latest_attrs.get("atk", "?")), str(atk0),
		str(app.latest_attrs.get("str", "?"))])
	if app.stat_str != str0 + 1:
		return _fail("力量未 +1：%d→%d" % [str0, app.stat_str])
	if app.free_points != free0 - 1:
		return _fail("剩余点数未 -1：%d→%d" % [free0, app.free_points])
	if int(app.latest_attrs.get("str", -1)) != str0 + 1:
		return _fail("AttrSync 里的 str 未更新：%s" % str(app.latest_attrs.get("str", "?")))
	if not app.latest_attrs.has("atk"):
		return _fail("AttrSync 里没有 atk")
	var free_lab: Label = hud._equip_panel.free_points_label()
	if free_lab == null or not str(free_lab.text).contains(str(app.free_points)):
		return _fail("面板剩余点数未刷新：%s" % (free_lab.text if free_lab else "null"))
	print("frames: ", frames)
	print("PASS: 力量 %d→%d，剩余点数 %d→%d，atk %s→%s（AttrSync 刷新）" % [
		str0, app.stat_str, free0, app.free_points, str(atk0), str(app.latest_attrs.get("atk", "?"))])
	app.client.close()
	quit(0)

func _login(user: String, pw: String) -> bool:
	app.connect_server(URL)
	if not await _wait(15.0, func() -> bool: return app.client.is_open()):
		print("连不上本机服务端")
		return false
	app.login(user, pw)
	return await _wait(20.0, func() -> bool: return entered)

func _seed_free_points(db_path: String, username: String, points: int) -> bool:
	# 玩家须已下线，服务端落盘后改库，下次登录读到新值。
	var script_path := "/home/hatch/workspace/mu-game-work/g3_seed_points.py"
	var f := FileAccess.open(script_path, FileAccess.WRITE)
	if f == null:
		print("cannot write seed script")
		return false
	f.store_string("import json,sqlite3,sys\ndb,user,pts=sys.argv[1],sys.argv[2],int(sys.argv[3])\ncon=sqlite3.connect(db)\nrow=con.execute('SELECT a.id,p.data FROM accounts a JOIN player_data p ON p.account_id=a.id WHERE a.username=?',(user,)).fetchone()\nif not row:\n\tprint('no row');sys.exit(2)\naid,raw=row\ndata=json.loads(raw)\ndata['freePoints']=pts\ncon.execute('UPDATE player_data SET data=? WHERE account_id=?',(json.dumps(data,ensure_ascii=False),aid))\ncon.commit()\nprint('seeded freePoints=',pts,'for',aid)\n")
	f.close()
	var out: Array = []
	var code := OS.execute("python3", [script_path, db_path, username, str(points)], out, true)
	print("seed out=", out, " code=", code)
	return code == 0

func _on_frame(cmd: int, seq: int, payload: Variant) -> void:
	frames[cmd] = int(frames.get(cmd, 0)) + 1
	if cmd == Proto.S2C_ADD_STAT_RESULT and payload is Dictionary:
		add_results.append(payload.duplicate(true))
	elif cmd == Proto.S2C_ATTR_SYNC and payload is Dictionary:
		attr_syncs.append(payload.duplicate(true))

func _wait(seconds: float, cond: Callable) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < deadline:
		if cond.call():
			return true
		await process_frame
	return bool(cond.call())
