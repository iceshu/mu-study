extends SceneTree

const OUT := "/home/hatch/workspace/mu-game-work/travel2-g286/after/"
var failures := 0

func check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func settle() -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw

func run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app := root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.map_id = "lorencia"
	app.level = 26
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await settle()
	var hud = world._hud
	hud.open_map()
	await create_timer(0.4).timeout
	var ui = hud._travel
	var points := []
	var names := ["勇者大陆", "仙踪林", "冰风谷", "地下城", "冰霜之城", "罗兰峡谷", "狼魂要塞", "幻术园"]
	var ids := ["lorencia", "noria", "devias", "dungeon", "raklion", "loren", "crywolf", "elbeland"]
	for i in names.size():
		points.append({"name":names[i], "mapId":ids[i], "minLevel":[0,10,20,30,100,70,97,110][i], "current":i == 0, "unlocked":i < 3, "fee":300, "spawnSafe":true})
	app.boss_schedule = []
	for i in 4:
		app.boss_schedule.append({"id":ids[i], "map":ids[i], "name":["暗黑魔王", "哥布林王", "冰后", "骷髅王"][i], "alive":i != 1})
	app.timed_rows = [{"kind":"hunt", "schedule":"每日", "nextMs":0, "location":"冰风谷 (32,35)", "name":"黄金哥布林追猎", "endMs":Time.get_ticks_msec() + app.timed_offset_ms + 120000}]
	var data := {"points":points, "gold":18540, "remaining":0, "cooldownSec":60}
	for dims in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = dims
		await settle()
		ui.tab.pressed.emit()
		app._dispatch_frame(1215, 1, data)
		await settle()
		check(ui.expanded and ui.rows.get_child_count() == points.size(), "map tab and protocol rows")
		check(Rect2(Vector2.ZERO, Vector2(dims)).encloses(ui.get_global_rect()), "panel bounds %s" % dims)
		check(ui.scroll.get_v_scroll_bar().visible and not ui.scroll.get_h_scroll_bar().visible, "vertical scrolling")
		for i in 4:
			var b: Button = ui.rows.get_child(i).get_child(0).get_child(2)
			check(b.disabled == (i == 0 or i == 3) and b.size.y >= 44, "row %d gate and touch size" % i)
		check(ui.unlocked_count == 3 and ui.rows.get_child(4).get_meta("point").mapId == "loren", "unlock total and ascending gates")
		var ice = ui.rows.get_child(2).get_child(0)
		check(ice.get_child(0).get_child(1).text.contains("20–36  ·  适合你"), "recommended hunting band")
		check(ice.get_child(2).text.contains("300 金币"), "explicit cost")
		check(ice.get_node("Markers").get_child(1).text.contains("进行中") and not ui.rows.get_child(1).get_child(0).get_node("Markers").get_child(1).text.contains("进行中"), "only actual hunt location flagged live")
		var image := root.get_texture().get_image()
		check(image.get_size() == dims and image.save_png(OUT + "travel-%dx%d.png" % [dims.x,dims.y]) == OK, "screenshot")
		check(ui.rows.get_child(3).get_child(0).get_child(2).text.contains("需 Lv.30"), "unvisited and low-level gate")
		ice.get_child(2).pressed.emit()
		await settle()
		check(ui.preview.visible and not ui.scroll.visible and not ui.pending, "first press only previews")
		check(ui.destination.text.contains("落点安全") and ui.details.text.contains("寒冰魔") and ui.details.text.contains("需 Lv.20") and ui.details.text.contains("18240"), "arrival, encounters, level and balance before payment")
		check(ui.get_global_rect().encloses(ui.confirm.get_global_rect()) and not ui.confirm.disabled, "confirmation fits")
		check(root.get_texture().get_image().save_png(OUT + "confirm-%dx%d.png" % [dims.x,dims.y]) == OK, "confirmation screenshot")
		var hp = app.hp
		app.hp = 0
		await settle()
		check(ui.confirm.disabled and ui.confirm.text.contains("复活"), "death blocks confirmation")
		app.hp = hp
		ui.cancel.pressed.emit()
		check(ui.scroll.visible and ui.selected.is_empty(), "cancel without travel")
		check(ui._safety({"spawnSafe":false}) == "落点危险" and ui._safety({}) == "落点未知", "unsafe and legacy snapshots")
		app.boss_schedule[2].alive = false
		app.boss_schedule_changed.emit()
		check(ice.get_node("Markers").get_child(0).text.contains("待刷新"), "live boss change")
		app.boss_schedule[2].alive = true
		app._dispatch_frame(1215, 2, {"points":points, "gold":299})
		var poor = ui.rows.get_child(1).get_child(0).get_child(2)
		check(poor.disabled and poor.text.contains("金币不足"), "insufficient funds")
		app._dispatch_frame(1215, 3, {"points":points, "remaining":30, "gold":300})
		check(ui.rows.get_child(1).get_child(0).get_child(2).disabled, "cooldown blocks")
		ui.deadline = 0
		await settle()
		check(not ui.rows.get_child(1).get_child(0).get_child(2).disabled, "cooldown expires")
		ui.tab.pressed.emit()
		check(not ui.expanded and hud._panel == "map", "back to map")
	print("travel_verify ", "PASS" if failures == 0 else "FAIL")
	quit(int(failures > 0))
