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
	app._on_frame(1113, 0, {"serverMs":1700000000000,"bosses":[boss]})
	var data := {"id":boss.id, "live":true, "hp":38600, "maxHp":100000, "minDamage":500, "players":[], "guilds":[], "champion":"永夜王庭", "killer":""}
	var names := ["星落", "北境之刃", "曙光", "月下追风", "银翼"]
	var guilds := ["永夜王庭", "破晓之誓", "银月骑士团", "远征军", "烈焰"]
	for i in 5:
		data.players.append({"rank":i+1,"name":names[i],"damage": [20100,16200,11400,8100,5600][i]})
		data.guilds.append({"rank":i+1,"name":guilds[i],"damage": data.players[i].damage})
	data.me = data.players[2]
	app._on_frame(1154, 0, data)
	for dims in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = dims
		await shot("hud")
		var rect := Rect2(Vector2.ZERO, Vector2(dims))
		check(bar.visible and bar.hp.value == data.hp and rect.encloses(bar.get_global_rect()), "live HP and bounds")
		bar.pressed.emit()
		await shot("panel")
		check(rect.encloses(bar.panel.get_global_rect()) and bar.panel.get_global_rect().encloses(bar.go.get_global_rect()), "panel and travel fit")
		check(bar.columns.get_child_count() == 2 and bar.personal.text.contains("11400") and bar.banner.text.contains(data.champion), "personal and guild scores, title")
		bar.overlay.queue_free()
		await process_frame
	data.hp = 0
	data.live = false
	data.killer = "星落"
	app._on_frame(1154, 0, data)
	check(not bar.visible, "end hides HP")
	var schedule = hud.open_bosses()
	schedule.list.get_child(0).get_child(0).get_child(-2).pressed.emit()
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
