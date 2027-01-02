extends SceneTree
var failures := 0

func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok: failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app = root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_name = "苍穹"
	app.map_id = "lorencia"
	app.my_pos = Vector2i(50,55)
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await process_frame
	var ui = app.dungeon_ui
	app._on_frame(1122, 0, {"phase":"lobby", "free":2, "waves":4, "seconds":300})
	check(ui.mode.visible and ui.mode.text.contains("团队"), "raid entry")
	var data := {"phase":"lobby", "raid":true, "boss":"哥布林王", "loot":"祝福宝石 ×1  ·  18000 金币", "check":9, "leader":true, "waves":3, "seconds":480, "members":[]}
	for i in 8:
		data.members.append({"class":i+1, "name":["苍穹", "寒霜之刃", "星夜", "流火", "银月", "暮色游侠", "风之歌", "凛冬"][i], "level":97-i*3, "leader":i==0, "ready":i in [1,3,4,6]})
		app._on_frame(1122, 0, data)
		check(ui.primary.disabled == (i < 3), "roster %d" % (i+1))
	check(ui._raid_needs(data.members, false).contains("齐备"), "lobby counts all professions")
	check(ui._raid_tip(data.members, false).contains("60 秒"), "leader sees muster deadline before opening")
	check(ui._raid_tip([], false).contains("找队伍"), "short party directed to finder")
	data.locked = true
	data.msg = "本周已通关，周一重置"
	app._on_frame(1122, 0, data)
	check(ui.primary.disabled, "weekly lock")
	check(ui._raid_tip(data.members, false) == data.msg, "server lock reason takes priority")
	data.erase("msg")
	data.locked = false
	data.phase = "check"
	app._on_frame(1122, 0, data)
	check(ui._raid_needs(data.members, true) == "缺少：治疗", "pending healers do not cover signed roster")
	check(ui.primary.disabled, "missing healer blocks launch")
	check(ui._raid_tip(data.members, true).contains("治疗「星夜」"), "suggest pending healer by name")
	data.members[2].ready = true
	data.members.append({"role":"dps", "class":7, "name":"晨曦", "level":88, "ready":true})
	data.members.append({"role":"dps", "class":8, "name":"夜雨", "level":88, "ready":true})
	app._on_frame(1122, 0, data)
	var out := OS.get_environment("RAID_OUT")
	for dims in [Vector2i(1280,844), Vector2i(1280,720), Vector2i(844,390)]:
		root.size = dims
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		check(ui.visible and Rect2(Vector2.ZERO,Vector2(dims)).encloses(ui.panel.get_global_rect()), "panel fits %s" % dims)
		check(ui.primary.size.y >= 44 and not ui.primary.disabled and ui.action == "start", "leader start")
		if not out.is_empty():
			check(root.get_texture().get_image().save_png(out.path_join("raid-%dx%d.png" % [dims.x,dims.y])) == OK, "screenshot")
			var lobby := data.duplicate(true)
			lobby.phase = "lobby"
			lobby.members.resize(2)
			lobby.members[1].ready = false
			app._on_frame(1122, 0, lobby)
			await RenderingServer.frame_post_draw
			check(root.get_texture().get_image().save_png(out.path_join("signup-%dx%d.png" % [dims.x,dims.y])) == OK, "lobby screenshot")
			app._on_frame(1122, 0, data)
	data.members.resize(8)
	data.members[2].ready = false
	data.members[0].ready = true
	data.members[4].ready = false
	data.members[6].ready = false
	app._on_frame(1122, 0, data)
	check(ui.primary.disabled, "three signups cannot depart even if leader marked ready")
	data.leader = false
	app._on_frame(1122, 0, data)
	check(ui.action == "confirm" and ui.primary.text.contains("确认报名"), "member consent")
	check(ui._raid_tip(data.members, true).contains("队长所在地图"), "member sees same-map requirement")
	data.ready = true
	app._on_frame(1122, 0, data)
	check(ui.action == "decline" and ui.primary.text == "撤回报名", "member withdrawal")
	app._on_frame(1122, 0, {"phase":"run", "raid":true, "form":"狂怒", "wave":3, "waves":3, "seconds":108, "dead":true})
	await process_frame
	check(ui.visible and ui.action == "leave" and not ui.shade.visible, "spectate HUD")
	root.size = Vector2i(1280,844)
	app._on_frame(1122, 0, {"phase":"run", "raid":true, "form":"狂怒", "wave":3, "waves":3, "seconds":108, "enrage":2, "dead":false})
	await RenderingServer.frame_post_draw
	if out: check(root.get_texture().get_image().save_png(out.path_join("enrage.png")) == OK, "enrage screenshot")
	var vote := {"phase":"council", "raid":true, "check":42, "loot":"祝福宝石 ×1", "seconds":24, "rolls":[]}
	for m in data.members:
		vote.rolls.append({"name":m.name})
	vote.rolls[1].merge({"choice":"roll", "roll":86})
	vote.rolls[3].choice = "pass"
	app._on_frame(1122, 0, vote)
	check(ui.visible and ui.action == "roll" and ui.skip_roll.visible, "council vote")
	await RenderingServer.frame_post_draw
	if out: check(root.get_texture().get_image().save_png(out.path_join("council.png")) == OK, "council screenshot")
	vote.ready = true
	app._on_frame(1122, 0, vote)
	check(ui.primary.disabled and not ui.skip_roll.visible, "vote locked")
	app._on_frame(1122, 0, {"phase":"result", "raid":true, "rolls":vote.rolls, "winner":"寒霜之刃", "msg":"团队通关 · 本周战利品已寄至邮箱"})
	check(ui.visible and not ui.primary.visible and ui.close.visible, "result")
	world.queue_free()
	await process_frame
	print("raid_verify: ", "PASS" if failures == 0 else "FAIL")
	quit(1 if failures else 0)
