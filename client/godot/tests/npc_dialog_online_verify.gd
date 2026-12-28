extends SceneTree

var failures := 0

func check(ok: bool, message: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", message])
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var app := root.get_node("GameApp")
	app.offline = true
	var hud = load("res://scripts/ui/mu_hud.gd").new()
	root.add_child(hud)
	hud.show_npc_dialog(9201, "武器商人")
	var fallback: String = hud._npc_body
	hud._npc_pending_seq = 100
	hud._npc_pending_id = 9201
	hud._on_npc_frame(1033, 99, {"ok": true, "npcId": 9201, "text": ["stale"]})
	check(hud._npc_body == fallback, "wrong sequence ignored")
	hud._on_npc_frame(1033, 100, {"ok": true, "npcId": 9202, "text": ["wrong NPC"]})
	check(hud._npc_body == fallback, "wrong NPC ignored")
	hud._npc_pending_seq = 101
	hud._on_npc_frame(1033, 101, {"ok": false, "msg": "too far", "text": []})
	check(hud._npc_body == fallback, "failure retains offline fallback")
	hud._npc_pending_seq = 102
	hud._on_npc_frame(1033, 102, {"ok": true, "npcId": 9201, "text": ["在线第一行", "在线第二行"]})
	check(hud._npc_body == "在线第一行\n在线第二行", "lower camel Go text array applied")
	# 2482a99 appends the NPC subtitle to the title shown in the dialog
	# ("武器商人 · 冰风谷 · 远征军武器匠"); the online frame must retain the
	# portrait and the titled NPC, not the bare pre-subtitle string.
	check(hud._npc_portrait is Texture2D and hud._npc_title.begins_with("武器商人"), "portrait/title retained")
	hud.show_npc_dialog(9202, "老板娘")
	var newer: String = hud._npc_body
	hud._on_npc_frame(1033, 102, {"ok": true, "npcId": 9201, "text": ["late previous NPC"]})
	check(hud._npc_body == newer, "new click invalidates previous request")
	hud._npc_pending_seq = 103
	hud._npc_pending_id = 9202
	hud._panel = ""
	hud._on_npc_frame(1033, 103, {"ok": true, "npcId": 9202, "text": ["closed"]})
	check(hud._npc_body == newer, "closed dialog not overwritten")
	hud.show_npc_dialog(9203, "露茜")
	hud.request_npc_dialog(9203)
	check(hud._npc_pending_seq == -1 and hud._npc_body == ServerRules.NPC_GREETINGS[9203], "offline request keeps catalog greeting")
	hud.queue_free()
	await process_frame
	print("npc_dialog_online_verify: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)
