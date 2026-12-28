extends SceneTree

## G6 真服验收（只连本机测试服 ws://127.0.0.1:18080/ws，绝不连生产）。
## 单客户端：剑士账号连续释放 102 半月弯刀（cd 5 秒、蓝 8/次）直到收到
## 1041（Lv1→2 需 30 次成功释放），验证 skill_levels + 飘字 + 角标。
##   注册：G6_PHASE=register + G6_USER/G6_PASS（跑一次）。
##   验收：G6_USER/G6_PASS 登录后自动打怪。
## 本脚本只写、由协调员跑；本跑不启动测试服。

const URL := "ws://127.0.0.1:18080/ws"
const SKILL_ID := 102
const SKILL_CD_SEC := 5.2
const SKILL_MP := 8
const NEED_CASTS := 30
const TIMEOUT_SEC := 600.0

var app: Node
var my_id: int = 0
var my_pos := Vector2i.ZERO
var monsters: Dictionary = {} ## id -> {x, y}
var move_results: Dictionary = {}
var blocked: Dictionary = {}
var frames: Dictionary = {}
var level_ups: Array = []
var ok_casts: int = 0
var entered := false
var elapsed := 0.0
var hud: Control = null

func _initialize() -> void:
	call_deferred("_run")

func _fail(msg: String) -> void:
	print("FAIL: ", msg)
	print("frames: ", frames)
	print("ok_casts=%d level_ups=%s skill_levels=%s" % [ok_casts, str(level_ups), str(app.skill_levels)])
	if app and app.client:
		app.client.close()
	quit(1)

func _run() -> void:
	app = root.get_node("GameApp")
	app.offline = false
	app.static_data.start()
	if not await _wait(30.0, func() -> bool: return StaticGameData.is_ready):
		return _fail("静态数据没加载完")
	var phase := OS.get_environment("G6_PHASE")
	if phase == "register":
		var user := OS.get_environment("G6_USER")
		var pw := OS.get_environment("G6_PASS")
		if user.is_empty() or pw.is_empty():
			return _fail("注册阶段需要 G6_USER / G6_PASS")
		app.connect_server(URL)
		if not await _wait(15.0, func() -> bool: return app.client.is_open()):
			return _fail("注册阶段连不上本机服务端")
		app.register_account(user, pw, 1)
		await _wait(2.0, func() -> bool: return false)
		print("PASS: registered ", user)
		app.client.close()
		quit(0)
		return
	var user := OS.get_environment("G6_USER")
	var pw := OS.get_environment("G6_PASS")
	if user.is_empty() or pw.is_empty():
		return _fail("需要 G6_USER / G6_PASS")
	app.client.frame_received.connect(_on_frame)
	app.enter_ok.connect(_on_enter_ok)
	app.attack_result.connect(_on_attack_result)
	app.entity_die.connect(_on_entity_die)
	app.skill_level_up.connect(func(skill_id: int, level: int) -> void:
		level_ups.append({"skillId": skill_id, "level": level})
		print("[1041] skill=%d level=%d ok_casts=%d" % [skill_id, level, ok_casts])
	)
	app.toast.connect(func(m: String) -> void: print("[toast] ", m))
	app.connect_server(URL)
	if not await _wait(15.0, func() -> bool: return app.client.is_open()):
		return _fail("连不上本机服务端")
	app.login(user, pw)
	if not await _wait(20.0, func() -> bool: return entered):
		return _fail("登录/进图失败")
	if not await _wait(60.0, func() -> bool: return app.client.game_commands_enabled):
		return _fail("一直没进 PLAYING")
	print("entered: id=%d pos=%s mp=%d/%d" % [my_id, str(my_pos), app.mp, app.max_mp])

	# 挂 HUD（只为验飘字与角标；离线单测已验过挂载）。
	hud = load("res://scripts/ui/mu_hud.gd").new()
	root.add_child(hud)
	await process_frame

	if not await _wait(20.0, func() -> bool: return not monsters.is_empty()):
		return _fail("AOI 里没有怪物")
	print("monsters in AOI: %d" % monsters.size())

	var ok := await _cast_until_levelup()
	if app.client:
		app.client.close()
	quit(0 if ok else 1)

func _cast_until_levelup() -> bool:
	var last_cast_ms := 0
	var deadline_ms := Time.get_ticks_msec() + int(TIMEOUT_SEC * 1000.0)
	while Time.get_ticks_msec() < deadline_ms:
		if not level_ups.is_empty():
			return _verify_levelup()
		# 掉线重连后等 PLAYING 再发。
		if not app.client.is_open() or not app.client.game_commands_enabled:
			if not await _wait(30.0, func() -> bool: return app.client.is_open() and app.client.game_commands_enabled):
				print("FAIL: 重连后一直没回 PLAYING")
				return false
			continue
		# 死了等复活（AttrSync 回血即复活）。
		if app.hp <= 0:
			print("[dead] waiting revive, hp=%d" % app.hp)
			if not await _wait(30.0, func() -> bool: return app.hp > 0):
				print("FAIL: 死了 30 秒没复活")
				return false
			print("[revived] hp=%d pos=%s" % [app.hp, str(my_pos)])
			continue
		var target_id := _nearest_in_range(2)
		if target_id == 0:
			if monsters.is_empty():
				if not await _wait(10.0, func() -> bool: return not monsters.is_empty()):
					print("FAIL: AOI 里没怪了")
					return false
				continue
			if not await _step_towards_nearest():
				print("FAIL: 走向最近怪物失败")
				return false
			continue
		# 等 cd 与蓝。
		var now_ms := Time.get_ticks_msec()
		var wait_ms := last_cast_ms + int(SKILL_CD_SEC * 1000.0) - now_ms
		if wait_ms > 0:
			await _wait(float(wait_ms) / 1000.0 + 0.1, func() -> bool: return false)
		if app.mp < SKILL_MP:
			await _wait(5.0, func() -> bool: return app.mp >= SKILL_MP)
			continue
		if not app.send_attack(target_id, SKILL_ID):
			await _wait(0.5, func() -> bool: return false)
			continue
		last_cast_ms = Time.get_ticks_msec()
		# 等一次 attack_result（成功才算一次；失败如 out of range 不计）。
		# 1041 一到立即跳出——飘字 1.5 秒后消失，须在它还在时验。
		await _wait(2.0, func() -> bool: return not level_ups.is_empty())
		if ok_casts > NEED_CASTS + 5:
			print("FAIL: 成功释放 %d 次仍没收到 1041" % ok_casts)
			return false
	print("FAIL: %d 秒内没等到 1041（ok_casts=%d）" % [int(TIMEOUT_SEC), ok_casts])
	return false

func _verify_levelup() -> bool:
	var ok := true
	if level_ups.size() != 1:
		print("FAIL: 1041 应恰好 1 条，收到 %d 条" % level_ups.size())
		ok = false
	elif int(level_ups[0]["skillId"]) != SKILL_ID or int(level_ups[0]["level"]) != 2:
		print("FAIL: 1041 内容不对：%s" % str(level_ups[0]))
		ok = false
	if app.skill_level(SKILL_ID) != 2:
		print("FAIL: skill_level(102) 应为 2，实际 %d" % app.skill_level(SKILL_ID))
		ok = false
	if hud != null:
		var pad: RefCounted = hud._skill_pad
		var slot := -1
		for i in range(4):
			if ServerRules.slot_skill_id(app.my_class, i + 1) == SKILL_ID:
				slot = i
		if slot < 0:
			print("FAIL: 102 不在技能槽里")
			ok = false
		elif pad.skill_badge_text(slot) != "Lv2":
			print("FAIL: 角标应为 Lv2，实际 '%s'" % pad.skill_badge_text(slot))
			ok = false
		var float_node: Control = hud.get_node_or_null("SkillLevelUpFloat")
		var found := false
		if float_node != null:
			for child in float_node.get_children():
				if child is Label and str(child.text).contains("Lv2"):
					found = true
		if not found:
			print("FAIL: 飘字里没找到 Lv2")
			ok = false
	if ok:
		print("PASS: 102 连放 %d 次 → 1041 Lv2，skill_levels/飘字/角标全对" % ok_casts)
	return ok

func _nearest_in_range(max_dist: int) -> int:
	var best := 0
	var best_d := 999
	for id in monsters.keys():
		var m: Dictionary = monsters[id]
		var d := maxi(absi(int(m.get("x", 0)) - my_pos.x), absi(int(m.get("y", 0)) - my_pos.y))
		if d <= max_dist and d < best_d:
			best_d = d
			best = int(id)
	return best

func _step_towards_nearest() -> bool:
	var best := 0
	var best_d := 999
	for id in monsters.keys():
		var m: Dictionary = monsters[id]
		var d := maxi(absi(int(m.get("x", 0)) - my_pos.x), absi(int(m.get("y", 0)) - my_pos.y))
		if d < best_d:
			best_d = d
			best = int(id)
	if best == 0:
		return false
	var m: Dictionary = monsters[best]
	var target := Vector2i(int(m.get("x", 0)), int(m.get("y", 0)))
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
		if blocked.has(key):
			continue
		var seq: int = app.client.send_cmd(Proto.C2S_MOVE, {"path": [{"x": c.x, "y": c.y}]})
		if seq < 0:
			return false
		var deadline := 1.5
		while deadline > 0.0 and not move_results.has(seq):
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

func _on_enter_ok(eid: int, _mid: String, x: int, y: int, _nm: String) -> void:
	my_id = eid
	my_pos = Vector2i(x, y)
	entered = true

func _on_attack_result(ok: bool, msg: String) -> void:
	if ok:
		ok_casts += 1
	else:
		print("[attack reject] ", msg)

func _on_entity_die(eid: int, _killer: int) -> void:
	monsters.erase(eid)

func _on_frame(cmd: int, seq: int, payload: Variant) -> void:
	frames[cmd] = int(frames.get(cmd, 0)) + 1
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
	elif cmd == Proto.S2C_AOI_DESPAWN:
		var pd: Dictionary = payload if payload is Dictionary else {}
		for id in pd.get("ids", []):
			monsters.erase(int(id))
	elif cmd == Proto.S2C_ENTITY_MOVE:
		var pm: Dictionary = payload if payload is Dictionary else {}
		var eid := int(pm.get("entityId", 0))
		if monsters.has(eid):
			var mon: Dictionary = monsters[eid]
			var path: Array = pm.get("path", [])
			if not path.is_empty():
				var last: Dictionary = path[path.size() - 1]
				mon["x"] = int(last.get("x", mon["x"]))
				mon["y"] = int(last.get("y", mon["y"]))
			monsters[eid] = mon

func _wait(seconds: float, cond: Callable) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < deadline:
		if cond.call():
			return true
		await process_frame
	return bool(cond.call())
