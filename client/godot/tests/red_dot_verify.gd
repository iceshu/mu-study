extends SceneTree

## X10 red-dot registry.
## xvfb-run -a ~/workspace/tools/godot/godot --path client/godot --audio-driver Dummy --rendering-method gl_compatibility --script res://tests/red_dot_verify.gd
##
## 1) New mail → menu + mail dots; open_mail clears both
## 2) Deliverable quest → quest + menu dots; open quest panel clears
## 3) Guild invite → guild + menu dots; open_guild clears
## 4) Event open → event + menu dots; open_events clears
## 5) freePoints still drives menu dot (stat_points contract)
const OUT := "/home/hatch/workspace/verification/ux-gap/x10"
const SIZES := [Vector2i(1280, 720), Vector2i(844, 390)]

var failures := 0

func check(ok: bool, text: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", text])
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(path) == OK, "screenshot " + path)

func _fn(hud, key: String) -> Button:
	for b in hud._fn_buttons:
		if b != null and str(b.name) == "FnButton_" + key:
			return b
	return null

func _dot_on(node: Node, name_: String = "RedDot") -> ColorRect:
	if node == null:
		return null
	return node.get_node_or_null(name_) as ColorRect

func _menu_dot(hud) -> ColorRect:
	return _dot_on(hud._menu_button, "FreePointsDot")

func run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	var app := root.get_node("GameApp")
	app.offline = true
	app.my_class = 1
	app.level = 50
	app.map_id = "lorencia"
	app.my_entity_id = 1
	app.my_pos = Vector2i(50, 55)
	app.hp = 100
	app.max_hp = 100
	app.free_points = 0
	app.guild_incoming = {}
	app.event_schedule = []
	app.quest_state.reset()

	var hud = load("res://scripts/ui/mu_hud.gd").new()
	root.add_child(hud)
	await process_frame
	await process_frame

	var reg = hud.red_dots()
	check(reg != null, "RedDotRegistry attached")
	var menu_dot := _menu_dot(hud)
	check(menu_dot != null, "menu FreePointsDot exists")
	check(not menu_dot.visible, "menu dot hidden at start")

	var mail_btn := _fn(hud, "mail")
	var guild_btn := _fn(hud, "guild")
	var equip_btn := _fn(hud, "equip")
	check(mail_btn != null and guild_btn != null and equip_btn != null, "mail/guild/equip fn buttons")
	check(hud._event_button != null, "event button")
	check(hud.quest_tracker != null, "quest tracker")

	# ---- 1) Mail notify → menu + mail; open clears ----
	app._on_frame(Proto.S2C_MAIL_NOTIFY, 0, {"id": 9, "title": "系统补偿", "msg": "新邮件"})
	await process_frame
	var mail_dot := _dot_on(mail_btn)
	check(mail_dot != null and mail_dot.visible, "mail RedDot visible after notify")
	check(menu_dot.visible, "menu dot visible after mail notify")
	check(reg.is_pending("mail"), "registry mail pending")

	hud.open_menu()
	await process_frame
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
	for vp in SIZES:
		root.size = vp
		hud._test_vp = Vector2(vp)
		hud._layout_touch_ui()
		await process_frame
		await process_frame
		await _shot("%s/mail_dots_%dx%d.png" % [OUT, vp.x, vp.y])

	hud.open_mail()
	await process_frame
	check(not reg.is_pending("mail"), "mail pending cleared on open_mail")
	check(mail_dot != null and not mail_dot.visible, "mail RedDot hidden after open")
	check(not menu_dot.visible, "menu dot hidden after mail cleared")

	# ---- 2) Deliverable quest ----
	app.quest_state.apply_sync({"quests": [{"id": 1, "kills": [{"tplId": 1, "count": 10}], "done": false}]})
	await process_frame
	var quest_dot := _dot_on(hud.quest_tracker)
	check(app.quest_state.status_text(1) == "可交", "quest 1 deliverable")
	check(reg.is_pending("quest"), "registry quest pending")
	check(quest_dot != null and quest_dot.visible, "quest tracker RedDot visible")
	check(menu_dot.visible, "menu dot visible for quest")

	hud._open_quest_panel(1)
	await process_frame
	check(not reg.is_pending("quest"), "quest pending cleared on open")
	check(quest_dot != null and not quest_dot.visible, "quest RedDot hidden after open")
	check(not menu_dot.visible, "menu dot hidden after quest cleared")

	# ---- 3) Guild invite ----
	app._on_frame(Proto.S2C_GUILD_INVITE, 0, {
		"fromId": 42, "fromName": "盟主甲", "guildId": 7, "guildName": "黄金战盟"
	})
	await process_frame
	var guild_dot := _dot_on(guild_btn)
	check(not app.guild_incoming.is_empty(), "guild_incoming stored")
	check(reg.is_pending("guild"), "registry guild pending")
	check(guild_dot != null and guild_dot.visible, "guild RedDot visible")
	check(menu_dot.visible, "menu dot visible for guild")

	hud.open_menu()
	await process_frame
	for vp in SIZES:
		root.size = vp
		hud._test_vp = Vector2(vp)
		hud._layout_touch_ui()
		await process_frame
		await process_frame
		await _shot("%s/guild_dots_%dx%d.png" % [OUT, vp.x, vp.y])

	hud.open_guild()
	await process_frame
	check(not reg.is_pending("guild"), "guild pending cleared on open_guild")
	check(guild_dot != null and not guild_dot.visible, "guild RedDot hidden after open")
	check(not menu_dot.visible, "menu dot hidden after guild cleared")

	# ---- 4) Event open (bonus coverage for 活动开门中) ----
	app.apply_event_schedule({"events": [
		{"id": "bloodcastle", "name": "血色城堡", "minLevel": 15, "state": "open", "startsAt": 0},
	]})
	await process_frame
	var event_dot := _dot_on(hud._event_button)
	check(reg.is_pending("event"), "registry event pending")
	check(event_dot != null and event_dot.visible, "event RedDot visible")
	check(menu_dot.visible, "menu dot visible for event")
	hud.open_events()
	await process_frame
	check(not reg.is_pending("event"), "event pending cleared on open_events")
	check(event_dot != null and not event_dot.visible, "event RedDot hidden after open")

	# ---- 5) freePoints still drives menu / equip dots ----
	app._apply_vitals({
		"str": 28, "agi": 20, "vit": 25, "ene": 10, "freePoints": 3,
		"atk": 11, "def": 5, "hp": 100, "maxHp": 100, "mp": 30, "maxMp": 30, "level": 2
	})
	await process_frame
	var equip_dot := _dot_on(equip_btn)
	check(reg.is_pending("equip"), "equip pending when freePoints>0")
	check(menu_dot != null and menu_dot.visible, "menu FreePointsDot visible when freePoints>0")
	check(equip_dot != null and equip_dot.visible, "equip RedDot visible when freePoints>0")
	hud.open_equip()
	await process_frame
	check(reg.is_pending("equip") and menu_dot.visible, "equip/menu dots persist after open_equip")
	app.apply_add_stat_result({
		"ok": false, "msg": "no points", "stat": "str",
		"str": 28, "agi": 20, "vit": 25, "ene": 10, "freePoints": 0
	})
	await process_frame
	check(not reg.is_pending("equip"), "equip pending cleared at freePoints=0")
	check(not menu_dot.visible, "menu dot hidden at freePoints=0")

	hud.queue_free()
	await process_frame
	print("red_dot_verify: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)
