extends SceneTree

## G2 离线单测：hasVault 按钮、1073–1075 payload 整数、1076 刷新双栏、点击发 1074/1075。
## Run: godot --headless --path client/godot --script res://tests/vault_verify.gd

var failures := 0
var sent: Array = []

func check(ok: bool, message: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", message])
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var app := root.get_node("GameApp")
	app.offline = true
	app.inventory_command_requested.connect(func(cmd: int, payload: Dictionary) -> void:
		sent.append({"cmd": cmd, "payload": payload.duplicate(true)})
	)
	var hud = load("res://scripts/ui/mu_hud.gd").new()
	root.add_child(hud)
	await process_frame

	# 复现：无 hasVault 时没有仓库按钮
	hud.show_npc_dialog(2, "仓库管理员")
	hud._npc_pending_seq = 1
	hud._npc_pending_id = 2
	hud._on_npc_frame(1033, 1, {"ok": true, "npcId": 2, "kind": "shop", "hasShop": true, "text": ["药在这儿。"]})
	var none := true
	for b in hud.dialog_actions.get_children():
		if b is Button and b.name == "VaultButton":
			none = false
	check(none, "no hasVault -> no 仓库 button")

	# hasVault -> 仓库按钮
	hud.show_npc_dialog(2, "仓库管理员")
	hud._npc_pending_seq = 2
	hud._npc_pending_id = 2
	hud._on_npc_frame(1033, 2, {
		"ok": true, "npcId": 2, "kind": "shop", "hasShop": true, "hasVault": true,
		"text": ["东西放不下就存我这儿"]
	})
	var vault_btn: Button = null
	for b in hud.dialog_actions.get_children():
		if b is Button and b.name == "VaultButton":
			vault_btn = b
	check(vault_btn != null and vault_btn.text == "仓库", "hasVault adds 仓库 button")

	# payload 整数（Godot JSON 前 int）
	var open_p: Dictionary = app.vault_req_payload(2.0, 0.0)
	check(typeof(open_p["npcId"]) == TYPE_INT and open_p["npcId"] == 2, "1073 npcId int")
	check(typeof(open_p["slot"]) == TYPE_INT and open_p["slot"] == 0, "1073 slot int")
	var put_p: Dictionary = app.vault_req_payload(2, 3.0)
	check(typeof(put_p["slot"]) == TYPE_INT and put_p["slot"] == 3, "1074 slot int")
	check(Proto.C2S_VAULT_OPEN == 1073 and Proto.C2S_VAULT_PUT == 1074 and Proto.C2S_VAULT_TAKE == 1075 and Proto.S2C_VAULT_SYNC == 1076, "proto 1073-1076")

	# 点仓库按钮 -> 打开 VaultUI（离线 request 失败但 UI 仍开）
	vault_btn.pressed.emit()
	await process_frame
	var ui = hud.get_node_or_null("VaultUI")
	check(ui != null and ui.visible, "VaultButton opens VaultUI")
	if ui == null:
		print("vault_verify: FAIL (no ui)")
		quit(1)
		return
	check(ui.bag_buttons.size() == 40 and ui.vault_buttons.size() == 40, "dual pane 40/40 slots")
	check(ui.bag_helper != null and ui.bag_helper.has_method("_item_text") and ui.bag_helper.has_method("_bag_rect"), "reuses BagPanel helper")

	# 1076 刷新仓库栏；1026 风格背包
	app.inventory.apply_sync({
		"gold": 100,
		"slots": [{"slot": 0, "tplId": 101, "count": 5}],
		"equip": []
	})
	app._dispatch_frame(1076, 0, {
		"ok": true, "msg": "ok",
		"slots": [{"slot": 1, "tplId": 102, "count": 2, "lvl": 0}]
	})
	ui._fit()
	ui._refresh()
	await process_frame
	check(app.vault_slots.has(1) and int(app.vault_slots[1]["tplId"]) == 102, "1076 fills vault_slots")
	var bag_tip := str(ui.bag_buttons[0].tooltip_text)
	check(not ui.bag_buttons[0].disabled and (bag_tip.contains("×5") or bag_tip.contains("x5") or bag_tip.contains("5")), "bag cell shows item via BagPanel text: " + bag_tip)
	check(not ui.vault_buttons[1].disabled, "vault cell shows synced item")
	check(ui.vault_buttons[0].disabled, "empty vault cell disabled")

	# 点击背包发 1074（离线仍走 inventory_command_requested）
	sent.clear()
	ui.pending = false
	ui._on_bag_pressed(0)
	check(sent.size() == 1 and int(sent[0]["cmd"]) == 1074, "bag click emits 1074")
	if sent.size() == 1:
		check(sent[0]["payload"] == {"npcId": 2, "slot": 0}, "1074 payload")

	# 点击仓库发 1075
	sent.clear()
	ui.pending = false
	ui._on_vault_pressed(1)
	check(sent.size() == 1 and int(sent[0]["cmd"]) == 1075, "vault click emits 1075")
	if sent.size() == 1:
		check(sent[0]["payload"] == {"npcId": 2, "slot": 1}, "1075 payload")

	# 失败 1076 提示
	var toasts: Array = []
	app.toast.connect(func(m: String) -> void: toasts.append(m))
	app._dispatch_frame(1076, 0, {"ok": false, "msg": "too far", "slots": []})
	check(toasts.has("仓库：too far"), "1076 failure toast")

	hud.queue_free()
	await process_frame
	print("vault_verify: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)
