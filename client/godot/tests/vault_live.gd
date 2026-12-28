extends SceneTree

## G2 真服验收（只连本机测试服 ws://127.0.0.1:18080/ws，绝不连生产）。
## 环境变量：
##   G2_PHASE=register — 注册并进图一次，方便外部给背包塞物品
##   G2_PHASE=vault（默认）— 登录 → 走到仓库管理员（NPC 2）→ 仓库按钮
##     → 存入一件 → 重登 → 取出，核对背包/仓库数量。
##   G2_USER / G2_PASS 账号；G2_DB 可选，指向本机测试库以便脚本内种物品。

const URL := "ws://127.0.0.1:18080/ws"
const NPC_TPL := 2
const ITEM_TPL := 101

var app: Node
var my_pos := Vector2i.ZERO
var npc_pos := Vector2i(-1, -1)
var npc_entity := 0
var entered := false
var move_results: Dictionary = {}
var blocked: Dictionary = {}
var frames: Dictionary = {}
var vault_payloads: Array = []
var inv_syncs: Array = []

func _initialize() -> void:
	call_deferred("_run")

func _fail(msg: String) -> void:
	print("FAIL: ", msg)
	print("frames: ", frames)
	print("vault: ", vault_payloads)
	if app and app.client:
		app.client.close()
	quit(1)

func _run() -> void:
	app = root.get_node("GameApp")
	app.offline = false
	app.static_data.start()
	if not await _wait(30.0, func() -> bool: return StaticGameData.is_ready):
		return _fail("静态数据没加载完")
	var phase := OS.get_environment("G2_PHASE")
	var user := OS.get_environment("G2_USER")
	var pw := OS.get_environment("G2_PASS")
	if user.is_empty() or pw.is_empty():
		return _fail("需要 G2_USER / G2_PASS")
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
	print("entered map=%s pos=%s bag=%d vault=%d gold=%d" % [
		app.map_id, str(my_pos), app.inventory.bag.size(), app.vault_slots.size(), app.inventory.gold])
	if phase == "register":
		await _wait(2.0, func() -> bool: return false)
		print("PASS: registered")
		app.client.close()
		quit(0)
		return
	if not await _wait(60.0, func() -> bool: return app.client.game_commands_enabled):
		return _fail("一直没进 PLAYING")
	# 若外部已种物品则跳过；否则尝试用脚本内 DB 补种后要求重跑。
	if app.inventory.bag.is_empty():
		var db := OS.get_environment("G2_DB")
		if db.is_empty():
			return _fail("背包空且未设 G2_DB（本机测试库路径）")
		# 先下线让服务端落盘，再改 SQLite，否则内存存档会覆盖种入的物品。
		print("bag empty; logout, seed sqlite, re-login")
		app.client.close()
		entered = false
		await _wait(1.5, func() -> bool: return false)
		if not _seed_bag_item(db, user):
			return _fail("未能种入物品到测试库")
		app.connect_server(URL)
		if not await _wait(15.0, func() -> bool: return app.client.is_open()):
			return _fail("重连失败")
		app.login(user, pw)
		if not await _wait(20.0, func() -> bool: return entered):
			return _fail("种物品后登录失败")
		if not await _wait(60.0, func() -> bool: return app.client.game_commands_enabled):
			return _fail("种物品后没进 PLAYING")
		if app.inventory.bag.is_empty():
			return _fail("种物品后背包仍空")
	var bag_before := _bag_count(ITEM_TPL)
	var vault_before := _vault_count(ITEM_TPL)
	print("before put bag=%d vault=%d item=%s" % [bag_before, vault_before, str(app.inventory.bag)])
	if bag_before < 1:
		return _fail("没有可存入的 tplId=%d" % ITEM_TPL)
	if not await _wait(20.0, func() -> bool: return npc_entity != 0):
		return _fail("AOI 里没有仓库管理员")
	print("npc 2 at %s" % str(npc_pos))
	var guard := 0
	while maxi(absi(npc_pos.x - my_pos.x), absi(npc_pos.y - my_pos.y)) > 2 and guard < 80:
		guard += 1
		if not app.client.game_commands_enabled:
			if not await _wait(20.0, func() -> bool: return app.client.game_commands_enabled):
				return _fail("走路途中掉线后一直没恢复 PLAYING")
			continue
		if not await _step_towards(npc_pos):
			return _fail("走不到 NPC 身边")
	print("at %s next to vault npc" % str(my_pos))

	var hud = load("res://scripts/ui/mu_hud.gd").new()
	root.add_child(hud)
	await process_frame
	var ui = await _open_vault_ui(hud)
	if ui == null:
		return _fail("打不开仓库 UI；payload=%s" % str(hud._dialog_payload))
	var bag_slot := _first_bag_slot(ITEM_TPL)
	if bag_slot < 0:
		return _fail("找不到背包格子")
	vault_payloads.clear()
	inv_syncs.clear()
	ui.pending = false
	ui._on_bag_pressed(bag_slot)
	if not await _wait(10.0, func() -> bool: return _last_vault_ok()):
		return _fail("存入后没收到成功 1076: %s" % str(vault_payloads))
	await _wait(3.0, func() -> bool: return _bag_count(ITEM_TPL) < bag_before)
	var bag_after_put := _bag_count(ITEM_TPL)
	var vault_after_put := _vault_count(ITEM_TPL)
	print("after put bag=%d vault=%d" % [bag_after_put, vault_after_put])
	if vault_after_put <= vault_before or bag_after_put >= bag_before:
		return _fail("存入后数量不对 bag %d→%d vault %d→%d" % [bag_before, bag_after_put, vault_before, vault_after_put])
	ui.queue_free()
	hud.queue_free()
	await process_frame

	# 重登
	print("re-login…")
	app.client.close()
	entered = false
	npc_entity = 0
	npc_pos = Vector2i(-1, -1)
	blocked.clear()
	await _wait(1.5, func() -> bool: return false)
	app.connect_server(URL)
	if not await _wait(15.0, func() -> bool: return app.client.is_open()):
		return _fail("重登连接失败")
	app.login(user, pw)
	if not await _wait(20.0, func() -> bool: return entered):
		return _fail("重登进图失败")
	if not await _wait(60.0, func() -> bool: return app.client.game_commands_enabled):
		return _fail("重登后没进 PLAYING")
	if not await _wait(20.0, func() -> bool: return npc_entity != 0):
		return _fail("重登后 AOI 无仓库 NPC")
	guard = 0
	while maxi(absi(npc_pos.x - my_pos.x), absi(npc_pos.y - my_pos.y)) > 2 and guard < 80:
		guard += 1
		if not app.client.game_commands_enabled:
			if not await _wait(20.0, func() -> bool: return app.client.game_commands_enabled):
				return _fail("重登走路掉线未恢复")
			continue
		if not await _step_towards(npc_pos):
			return _fail("重登后走不到 NPC")
	hud = load("res://scripts/ui/mu_hud.gd").new()
	root.add_child(hud)
	await process_frame
	ui = await _open_vault_ui(hud)
	if ui == null:
		return _fail("重登后打不开仓库")
	var vault_after_relogin := _vault_count(ITEM_TPL)
	var bag_after_relogin := _bag_count(ITEM_TPL)
	print("after relogin bag=%d vault=%d" % [bag_after_relogin, vault_after_relogin])
	if vault_after_relogin != vault_after_put:
		return _fail("重登后仓库数量变了 %d→%d" % [vault_after_put, vault_after_relogin])
	var vault_slot := _first_vault_slot(ITEM_TPL)
	if vault_slot < 0:
		return _fail("重登后仓库里找不到物品")
	vault_payloads.clear()
	ui.pending = false
	ui._on_vault_pressed(vault_slot)
	if not await _wait(10.0, func() -> bool: return _last_vault_ok()):
		return _fail("取出后没收到成功 1076")
	await _wait(3.0, func() -> bool: return _bag_count(ITEM_TPL) > bag_after_relogin)
	var bag_final := _bag_count(ITEM_TPL)
	var vault_final := _vault_count(ITEM_TPL)
	print("after take bag=%d vault=%d" % [bag_final, vault_final])
	if bag_final != bag_before or vault_final != vault_before:
		return _fail("取出后数量未回到初始 bag %d→%d (want %d) vault %d→%d (want %d)" % [
			bag_after_relogin, bag_final, bag_before, vault_after_relogin, vault_final, vault_before])
	print("frames: ", frames)
	print("PASS: put→relogin→take bag=%d vault=%d restored" % [bag_final, vault_final])
	app.client.close()
	quit(0)

func _open_vault_ui(hud) -> Control:
	var found: Array = []
	for attempt in range(4):
		if not app.client.game_commands_enabled:
			if not await _wait(20.0, func() -> bool: return app.client.game_commands_enabled):
				return null
		hud.show_npc_dialog(NPC_TPL, "仓库管理员")
		hud.request_npc_dialog(NPC_TPL)
		found.clear()
		await _wait(8.0, func() -> bool:
			for b in hud.dialog_actions.get_children():
				if b is Button and b.name == "VaultButton" and not b.is_queued_for_deletion():
					found.append(b)
					return true
			return false)
		if not found.is_empty():
			break
		print("dialog attempt %d: no VaultButton, payload=%s" % [attempt + 1, str(hud._dialog_payload)])
	if found.is_empty():
		return null
	print("dialog hasVault=%s button=%s" % [str(hud._dialog_payload.get("hasVault", false)), found[0].text])
	vault_payloads.clear()
	found[0].pressed.emit()
	var ui_holder: Array = []
	await _wait(8.0, func() -> bool:
		var ui = hud.get_node_or_null("VaultUI")
		if ui != null and ui.visible:
			ui_holder.append(ui)
			return true
		return false)
	if ui_holder.is_empty():
		return null
	# 等 1076 打开同步
	await _wait(8.0, func() -> bool: return not vault_payloads.is_empty())
	return ui_holder[0]

func _last_vault_ok() -> bool:
	if vault_payloads.is_empty():
		return false
	var last: Dictionary = vault_payloads[vault_payloads.size() - 1]
	return bool(last.get("ok", false))

func _seed_bag_item(db_path: String, username: String) -> bool:
	# Player must be offline so next login reloads patched JSON.
	var script_path := "/tmp/g2_seed_vault.py"
	var f := FileAccess.open(script_path, FileAccess.WRITE)
	if f == null:
		print("cannot write seed script")
		return false
	f.store_string("import json,sqlite3,sys\ndb,user=sys.argv[1],sys.argv[2]\ncon=sqlite3.connect(db)\nrow=con.execute('SELECT a.id,p.data FROM accounts a JOIN player_data p ON p.account_id=a.id WHERE a.username=?',(user,)).fetchone()\nif not row:\n\tprint('no row');sys.exit(2)\naid,raw=row\ndata=json.loads(raw)\ninv=[s for s in (data.get('inventory') or []) if int(s.get('slot',-1))!=0]\ninv.append({'slot':0,'tplId':101,'count':3})\ndata['inventory']=inv\ndata['gold']=max(int(data.get('gold') or 0),100)\ncon.execute('UPDATE player_data SET data=? WHERE account_id=?',(json.dumps(data,ensure_ascii=False),aid))\ncon.commit()\nprint('seeded',aid,data['inventory'])\n")
	f.close()
	var out: Array = []
	var code := OS.execute("python3", [script_path, db_path, username], out, true)
	print("seed out=", out, " code=", code)
	return code == 0

func _bag_count(tpl: int) -> int:
	return _count_map(app.inventory.bag, tpl)

func _vault_count(tpl: int) -> int:
	return _count_map(app.vault_slots, tpl)

func _count_map(items: Dictionary, tpl: int) -> int:
	var n := 0
	for slot in items:
		var it: Dictionary = items[slot]
		if int(it.get("tplId", 0)) == tpl:
			n += int(it.get("count", 0))
	return n

func _slot_count(items: Dictionary, slot: int, tpl: int) -> int:
	var it: Dictionary = items.get(slot, {})
	if int(it.get("tplId", 0)) == tpl:
		return int(it.get("count", 0))
	return 0

func _first_bag_slot(tpl: int) -> int:
	for slot in app.inventory.bag.keys():
		if int(app.inventory.bag[slot].get("tplId", 0)) == tpl:
			return int(slot)
	return -1

func _first_vault_slot(tpl: int) -> int:
	for slot in app.vault_slots.keys():
		if int(app.vault_slots[slot].get("tplId", 0)) == tpl:
			return int(slot)
	return -1

func _on_frame(cmd: int, seq: int, payload: Variant) -> void:
	frames[cmd] = int(frames.get(cmd, 0)) + 1
	if cmd == Proto.S2C_MOVE_RESULT:
		move_results[seq] = payload
	elif cmd == Proto.S2C_VAULT_SYNC and payload is Dictionary:
		vault_payloads.append(payload.duplicate(true))
	elif cmd == Proto.S2C_INVENTORY_SYNC and payload is Dictionary:
		inv_syncs.append(payload.duplicate(true))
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
