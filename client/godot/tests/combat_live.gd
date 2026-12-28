extends SceneTree

## 真服联调冒烟（G-02 真实战斗）。
## 走客户端真实协议栈：注册 → 登录 → 进图 → 找到怪物 → 贴身 → 发 1015 →
## 收 1016 伤害 → 收 1017 死亡 → 收 1018 经验。
##
## Run:
##   godot --headless --path client/godot --script res://tests/combat_live.gd
## 需要本地服务端在 ws://127.0.0.1:18080/ws（server 目录 go run ./cmd/server）。

const URL := "ws://127.0.0.1:18080/ws"
const TIMEOUT_SEC := 90.0

var app: Node
var my_id: int = 0
var my_pos := Vector2i.ZERO
var monsters: Dictionary = {}  ## id -> {x, y, hp, path, speed, t}
var damage_events: Array = []
var die_events: Array = []
var exp_events: Array = []
var drop_events: Array = []
var move_results: Dictionary = {}  ## seq -> payload
var frames: Dictionary = {}  ## cmd -> 收到的条数
var blocked: Dictionary = {}  ## "x,y" -> true（走不通的格子）
var attack_rejects: Array = []
var entered: bool = false
var elapsed: float = 0.0

func _on_toast(msg: String) -> void:
	print("[toast] ", msg)

func _on_enter_ok(eid: int, _mid: String, x: int, y: int, _nm: String) -> void:
	my_id = eid
	my_pos = Vector2i(x, y)
	entered = true
	print("[enter_ok] id=%d pos=%s" % [eid, str(my_pos)])

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	app = root.get_node("GameApp")
	app.offline = false
	app.client.frame_received.connect(_on_frame)
	app.damage_event.connect(func(p: Dictionary) -> void: damage_events.append(p))
	app.entity_die.connect(func(eid: int, _k: int) -> void: die_events.append(eid))
	app.exp_gain.connect(func(p: Dictionary) -> void: exp_events.append(p))
	app.drop_spawn.connect(func(d: Array) -> void: drop_events.append(d))
	app.attack_result.connect(_on_attack_result)

	app.connect_server(URL)
	if not await _wait(15.0, func() -> bool: return app.client.is_open()):
		print("FAIL: 连不上服务端 ", URL)
		quit(1)
		return
	print("connected")

	var user := "g02probe%d" % (Time.get_ticks_msec() % 100000)
	entered = false
	app.toast.connect(_on_toast)
	app.status.connect(_on_toast)
	app.enter_ok.connect(_on_enter_ok)
	app.register_account(user, "probe12345", 1)
	if not await _wait(20.0, func() -> bool: return entered):
		print("FAIL: 注册/登录/进图失败")
		quit(1)
		return
	print("entered: id=%d pos=%s" % [my_id, str(my_pos)])

	# 等 AOI 里的怪物
	if not await _wait(20.0, func() -> bool: return not monsters.is_empty()):
		print("FAIL: AOI 里没有怪物")
		quit(1)
		return
	print("monsters in AOI: %d" % monsters.size())

	# 走到怪物身边（贴身 = chebyshev 1 格），然后发 1015
	var mon_id := int(monsters.keys()[0])
	var damaged := false
	var died := false
	while elapsed < TIMEOUT_SEC:
		var mon: Dictionary = monsters.get(mon_id, {})
		if mon.is_empty():
			break
		var target := Vector2i(int(mon.get("x", 0)), int(mon.get("y", 0)))
		var dist := maxi(absi(target.x - my_pos.x), absi(target.y - my_pos.y))
		if dist > 1:
			if not await _step_towards(target):
				print("FAIL: 走不过去（可能撞墙）")
				break
			continue
		# 贴身了：发真实攻击
		var seq: int = app.client.send_cmd(Proto.C2S_ATTACK, {"targetId": mon_id, "skillId": 0})
		if seq < 0:
			print("FAIL: 发送 1015 失败")
			break
		await _wait(2.0, func() -> bool: return not damage_events.is_empty() or not die_events.is_empty())
		if not damage_events.is_empty():
			damaged = true
		if not die_events.is_empty():
			died = true
			break
		await _wait(0.8, func() -> bool: return false)

	var ok := true
	if not damaged:
		print("FAIL: 没收到 1016 Damage")
		ok = false
	if not died:
		print("FAIL: 没收到 1017 EntityDie")
		ok = false
	if exp_events.is_empty():
		print("FAIL: 没收到 1018 ExpGain")
		ok = false
	if not drop_events.is_empty():
		print("drop 1019: %d 批" % drop_events.size())

	print("--- frames ---")
	for cmd in frames.keys():
		print("  cmd %d x%d" % [int(cmd), int(frames[cmd])])
	print("damage: %s" % str(damage_events))
	print("die: %s" % str(die_events))
	print("exp: %s" % str(exp_events))
	print("attack rejects: %s" % str(attack_rejects))
	if ok:
		print("PASS: 1015 -> 1016 伤害 -> 1017 死亡 -> 1018 经验 全链路通")
	else:
		print("FAIL: 真实战斗链路未跑通")
	app.client.close()
	quit(0 if ok else 1)

func _on_attack_result(ok: bool, msg: String) -> void:
	if not ok:
		attack_rejects.append(msg)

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
			monsters[int(d.get("id", 0))] = {
				"x": int(d.get("x", 0)), "y": int(d.get("y", 0)),
				"hp": int(d.get("hp", 0)), "path": [], "speed": 0.0, "t": 0.0,
			}
	elif cmd == Proto.S2C_ENTITY_MOVE:
		var pm: Dictionary = payload if payload is Dictionary else {}
		var eid := int(pm.get("entityId", 0))
		if monsters.has(eid):
			var mon: Dictionary = monsters[eid]
			mon["path"] = pm.get("path", [])
			mon["speed"] = float(pm.get("speed", 0.0))
			mon["t"] = float(Time.get_ticks_msec()) / 1000.0
			monsters[eid] = mon

## 朝目标走一格（带撞墙滑动）。返回 false 表示彻底走不动了。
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

## 等待条件成立或超时。
func _wait(seconds: float, cond: Callable) -> bool:
	var deadline := seconds
	while deadline > 0.0:
		if cond.call():
			return true
		await process_frame
		deadline -= 0.016
		elapsed += 0.016
	return bool(cond.call())
