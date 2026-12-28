extends SceneTree

## G3 离线单测：装备面板属性/剩余点数、1043 载荷、1044 成功/失败刷新、freePoints=0 无 "+"、菜单红点。
## Run: godot --headless --path client/godot --script res://tests/stat_points_verify.gd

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

	check(Proto.C2S_ADD_STAT_POINT == 1043 and Proto.S2C_ADD_STAT_RESULT == 1044, "proto 1043/1044")
	var payload: Dictionary = app.add_stat_payload("str")
	check(payload == {"stat": "str"}, "1043 payload shape")
	check(typeof(app.add_stat_payload("agi")["stat"]) == TYPE_STRING, "1043 stat is string")

	# AttrSync seeds base stats + free points; equip panel must show them.
	app._apply_vitals({
		"str": 28, "agi": 20, "vit": 25, "ene": 10, "freePoints": 3,
		"atk": 11, "def": 5, "hp": 100, "maxHp": 100, "mp": 30, "maxMp": 30, "level": 2
	})
	await process_frame
	hud.open_equip()
	await process_frame
	check(hud._panel == "equip", "open_equip sets panel")
	var free_lab: Label = hud._equip_panel.free_points_label()
	check(free_lab != null and free_lab.visible, "剩余点数 label visible")
	check(free_lab.text.contains("3"), "剩余点数 shows 3: " + free_lab.text)
	var host: Node = hud.get_node_or_null("PanelHost")
	var seen := {"str": false, "agi": false, "vit": false, "ene": false}
	if host:
		for c in host.get_children():
			if c is Label and str(c.name).begins_with("StatLabel_"):
				var key := str(c.name).substr("StatLabel_".length())
				if seen.has(key):
					seen[key] = c.visible
					check(c.visible and str(c.text).contains(str(_expected_stat(app, key))), "label %s: %s" % [key, c.text])
	check(seen["str"] and seen["agi"] and seen["vit"] and seen["ene"], "four stat labels visible")

	var plus_str: Button = hud._equip_panel.plus_button("str")
	check(plus_str != null and plus_str.visible, "freePoints>0 shows + for str")
	for k in ["agi", "vit", "ene"]:
		var b: Button = hud._equip_panel.plus_button(k)
		check(b != null and b.visible, "+ visible for " + k)

	# Menu red dot while points remain.
	var dot: ColorRect = hud._menu_button.get_node_or_null("FreePointsDot") as ColorRect
	check(dot != null and dot.visible, "menu red dot visible when freePoints>0")

	# Click "力量 +" emits 1043.
	sent.clear()
	plus_str.pressed.emit()
	check(sent.size() == 1 and int(sent[0]["cmd"]) == 1043, "+ click emits 1043")
	if sent.size() == 1:
		check(sent[0]["payload"] == {"stat": "str"}, "1043 payload {stat:str}")

	# Illegal local reject.
	sent.clear()
	var bad: bool = app.request_add_stat("luck")
	check(not bad and sent.is_empty(), "invalid stat blocked locally")

	# 1044 success refreshes panel numbers and keeps "+".
	app.apply_add_stat_result({
		"ok": true, "msg": "ok", "stat": "str",
		"str": 29, "agi": 20, "vit": 25, "ene": 10, "freePoints": 2
	})
	await process_frame
	check(app.stat_str == 29 and app.free_points == 2, "1044 success updates GameApp")
	check(free_lab.text.contains("2"), "label after success: " + free_lab.text)
	var str_lab: Label = host.get_node_or_null("StatLabel_str") as Label if host else null
	check(str_lab != null and str_lab.text.contains("29"), "力量 label -> 29: " + (str_lab.text if str_lab else ""))
	check(plus_str.visible, "+ still visible at freePoints=2")

	# 1044 failure toast + numbers from payload; "+" hides at 0.
	var toasts: Array = []
	app.toast.connect(func(m: String) -> void: toasts.append(m))
	app.apply_add_stat_result({
		"ok": false, "msg": "no points", "stat": "str",
		"str": 29, "agi": 20, "vit": 25, "ene": 10, "freePoints": 0
	})
	await process_frame
	check(app.free_points == 0, "1044 failure applies freePoints=0")
	check(toasts.size() >= 1 and str(toasts[0]).begins_with("加点失败"), "1044 failure toast")
	check(not plus_str.visible, "freePoints=0 hides +")
	check(dot != null and not dot.visible, "menu red dot hidden at freePoints=0")
	check(free_lab.visible and free_lab.text.contains("0"), "剩余点数 shows 0 while panel open")

	# Closing equip hides labels/buttons.
	hud.close_panel()
	# Wait close tween (~0.08s) to clear _panel.
	await _wait(0.25, func() -> bool: return hud._panel == "")
	hud._equip_panel.refresh()
	await process_frame
	check(not free_lab.visible, "free label hidden after close")
	check(not plus_str.visible, "+ hidden after close")

	hud.queue_free()
	await process_frame
	print("stat_points_verify: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)

func _expected_stat(app: Node, key: String) -> int:
	match key:
		"str":
			return app.stat_str
		"agi":
			return app.stat_agi
		"vit":
			return app.stat_vit
		"ene":
			return app.stat_ene
	return -1

func _wait(sec: float, pred: Callable) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(sec * 1000.0):
		if pred.call():
			return true
		await process_frame
	return pred.call()
