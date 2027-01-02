extends SceneTree

var failures := 0

func check(ok: bool, what: String) -> void:
	print("PASS: " if ok else "FAIL: ", what)
	if not ok: failures += 1

func _initialize() -> void:
	run.call_deferred()

func shot(kind: String) -> void:
	for i in 4: await process_frame
	if DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	var dir := OS.get_environment("BOSS_SHOTS")
	if dir.is_empty(): dir = "user://"
	var path := dir.path_join("%s_%dx%d.png" % [kind, root.size.x, root.size.y])
	check(root.get_texture().get_image().save_png(path) == OK, path)

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app := root.get_node("GameApp")
	app.offline = true
	app.map_id = "lorencia"
	app.my_entity_id = 1
	app.my_pos = Vector2i(50, 55)
	app.hp = 100
	app.static_data.start()
	while not StaticGameData.is_ready: await process_frame
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	for i in 6: await process_frame
	var hud = world._hud
	var bar = hud._contest
	var boss := {"id":"world:dark_overlord", "name":"暗黑魔王", "world":true, "tplId":60, "map":"lorencia", "mapName":"勇者大陆", "x":50, "y":35, "alive":true, "nextMs":0}
	var epoch := 1700023500000 # 11-15 12:45 Beijing
	boss.calendar = {"windows":["12:30-13:00", "20:30-21:00"], "endMs":epoch+900000, "fee":0, "minDamage":500, "lastHitGold":10000, "rewards":[
		{"rank":1,"gold":50000,"items":["祝福宝石","灵魂宝石","玛雅之石"]},
		{"rank":3,"gold":30000,"items":["祝福宝石","灵魂宝石"]},
		{"rank":10,"gold":15000,"items":["祝福宝石"]}, {"rank":0,"gold":5000}]}
	boss.calendar.rotation = []
	for i in 6:
		var items: Array = [["祝福宝石","灵魂宝石","玛雅之石"],["灵魂宝石","生命宝石","攻防种子宝石"],["玛雅之石","攻防种子宝石","天空之羽"]][i%3]
		var slot := {"name":["暗黑魔王","冰霜巨蛛","巴卡斯司令官"][i%3], "tplId":[60,38,78][i%3], "startMs":epoch-900000+(i/2)*86400000+(i%2)*28800000, "loot":[]}
		for j in 3: slot.loot.append({"damage":[500,5000,20000][j],"item":items[j]})
		boss.calendar.rotation.append(slot)
	boss.nextMs = epoch+27900000
	app.boss_warning_sec = 300
	app._on_frame(1113, 0, {"serverMs":epoch,"bosses":[boss]})
	app.timed_offset_ms = epoch - Time.get_ticks_msec()
	app.timed_rows = [{"name":"双倍经验", "schedule":"每日  12:00-14:00", "endMs":epoch+4500000, "nextMs":epoch+81900000}, {"name":"双倍掉落", "schedule":"每周六、日  全天", "endMs":0, "nextMs":epoch+125000000}]
	var now := int(Time.get_unix_time_from_system() * 1000)
	app.event_schedule = [{"id":"bloodcastle", "name":"血色城堡", "minLevel":10, "state":"closed", "opensAt":now+450000}, {"id":"devilsquare", "name":"恶魔广场", "minLevel":20, "state":"running", "endsAt":now+300000}]
	var data := {"id":boss.id, "live":true, "hp":38600, "maxHp":100000, "minDamage":500, "players":[], "guilds":[], "champion":"永夜王庭", "killer":""}
	var names := ["星落", "北境之刃", "曙光", "月下追风", "银翼"]
	var guilds := ["永夜王庭", "破晓之誓", "银月骑士团", "远征军", "烈焰"]
	for i in 5:
		data.players.append({"rank":i+1,"name":names[i],"damage": [20100,16200,11400,8100,5600][i]})
		data.guilds.append({"rank":i+1,"name":guilds[i],"damage": data.players[i].damage})
	data.encounter = boss.calendar.rotation[0]
	data.me = data.players[2]
	app._on_frame(1154, 0, data)
	var progress = load("res://scripts/ui/boss_progress.gd")
	check(progress.beijing(epoch + 40500000) == "11-16 00:00", "Beijing midnight rollover")
	check(progress.spawn_hint(epoch + 300000, epoch, 300, false, false).contains("下轮"), "late subscription at warning boundary")
	check(progress.spawn_hint(epoch, epoch, 300, true, false).contains("待服务器"), "no stale reminder after deadline")
	var sample := data.duplicate(true)
	sample.me = {"rank":11,"damage":499}
	check(progress.contribution(sample, boss.calendar.rewards).contains("还差 1 伤害"), "below minimum")
	sample.me.damage = 500
	for rank in [1, 3, 10, 11]:
		sample.me.rank = rank
		check(progress.tier(sample, boss.calendar.rewards) == [1, 3, 10, 11].find(rank), "inclusive tier %d" % rank)
	sample.live = false
	check(progress.tier(sample, boss.calendar.rewards) == -1, "withdrawal gives no tier")
	check(progress.countdown(epoch, "距刷新").contains("等待"), "expired deadline waits for server")
	for dims in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = dims
		await shot("hud")
		var rect := Rect2(Vector2.ZERO, Vector2(dims))
		check(bar.visible and bar.hp.value == data.hp and rect.encloses(bar.get_global_rect()), "live HP and bounds")
		bar.pressed.emit()
		await shot("panel")
		check(rect.encloses(bar.panel.get_global_rect()) and bar.panel.get_global_rect().encloses(bar.go.get_global_rect()), "panel and travel fit")
		check(bar.columns.get_child_count() == 2 and bar.personal.text.contains("11400") and bar.banner.text.contains(data.champion), "personal and guild scores, title")
		check(bar.personal.text.contains("30000") and bar.personal.text.contains("8701") and bar.banner.text.contains("距撤离"), "live tier, damage to overtake, withdrawal")
		check(bar.personal.text.contains("8600") and bar.personal.text.contains("灵魂宝石"), "damage loot and next threshold")
		data.me.damage += 1
		app._on_frame(1154, 0, data)
		check(bar.personal.text.contains("11401") and bar.go.text.contains("传送"), "live contribution refresh and warp")
		data.me.damage -= 1
		bar.overlay.queue_free()
		await process_frame
		var ui = hud.open_bosses()
		ui.find_child("Loot", true, false).pressed.emit()
		app._on_frame(1213, 0, {"warningSec":300,"ids":[boss.id]})
		var detail = ui.find_child("RotationLoot", true, false)
		check(detail.text.contains("玛雅之石"), "live loot")
		detail.get_parent().get_child(detail.get_index()-1).get_child(1).pressed.emit()
		await shot("calendar")
		check(ui.find_child("RotationLoot", true, false).text.contains("攻防种子宝石") and ui.spoils.text.contains("灵魂宝石"), "preview another opening without changing live rewards")
		check(ui.find_child("Subscribe", true, false).text.contains("取消") and ui.hint.text.contains("已订阅 1"), "confirmed subscription and cancel action")
		check(ui.tiers[1].text.contains("当前档") and ui.projection.text.contains("8701"), "preview marks live tier and next target")
		check(ui.spawn_notes[0].text.contains("20:30") and ui.spawn_notes[0].text.contains("20:25"), "next spawn and warning times")
		data.me = {"rank":6,"damage":450}
		app._on_frame(1154, 0, data)
		check(ui.projection.text.contains("还差 50") and ui.tiers[1].text.is_empty(), "preview reacts to below-threshold score")
		data.me = data.players[2]
		app._on_frame(1154, 0, data)
		app._on_frame(1213, 0, {"warningSec":300,"ids":[]})
		check(ui.find_child("Subscribe", true, false).text == "订阅提醒", "confirmed unsubscribe")
		check(ui.preview and rect.encloses(ui.find_child("Travel", true, false).get_global_rect()), "loot and warp fit")
		ui.queue_free()
		await process_frame
		var events = hud.open_events()
		await shot("events")
		check(events.agenda.get_child_count() == 3 and rect.encloses(events.panel.get_global_rect()), "combined board fits")
		events.queue_free()
		await process_frame
	data.hp = 0
	data.live = false
	data.killer = "星落"
	app._on_frame(1154, 0, data)
	boss.alive = false
	boss.calendar.rotation.pop_front()
	boss.name = "冰霜巨蛛"
	boss.tplId = 38
	boss.calendar.endMs = 0
	app._on_frame(1113, 0, {"serverMs":epoch+100000,"bosses":[boss]})
	check(not bar.visible, "end hides HP")
	for dims in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = dims
		var schedule = hud.open_bosses()
		await shot("respawn")
		check(schedule.spawn_notes[0].text.contains("现在订阅"), "unsubscribed reminder guidance")
		check(schedule.find_child("LastRound", true, false).text.contains("击败"), "last round defeated")
		schedule.find_child("Loot", true, false).pressed.emit()
		check(schedule.projection.text.contains("上轮") and schedule.tiers[1].text.contains("上轮档"), "completed round preview")
		check(schedule.clocks[0].text.contains("距刷新  07:") and schedule.find_child("Travel", true, false).text == "前往", "server respawn countdown and navigation only")
		schedule.find_child("Contribution", true, false).pressed.emit()
		await shot("settlement")
		check(bar.title.text.contains("暗黑魔王") and bar.personal.text.contains("灵魂宝石"), "last result retains boss and loot")
		check(bar.banner.text.contains("距刷新") and bar.personal.text.contains("上轮"), "previous tier and respawn on board")
		if dims.x == 1280:
			bar.overlay.queue_free()
			await process_frame
	check(bar.status.text.contains("星落"), "last hit from schedule")
	bar.go.pressed.emit()
	check(world._adventure.navigation_goal.get("tile") == Vector2i(50,35), "server destination")
	app._on_frame(1017, 0, {"entityId":app.my_entity_id, "killerId":0, "respawnSec":5})
	check(hud.death_overlay().remaining() == 5.0, "zone respawn countdown from server")
	world.queue_free()
	await process_frame
	print("worldboss_verify: ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
