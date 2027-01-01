extends SceneTree

var failed := 0
var out := OS.get_environment("DUNGEON_OUT")

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, what: String) -> void:
	print("PASS " if ok else "FAIL ", what)
	if not ok:
		failed += 1

func shots(tag: String, panel: Control) -> void:
	for dims in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = dims
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		check(panel.is_visible_in_tree() and Rect2(Vector2.ZERO,Vector2(dims)).encloses(panel.get_global_rect()), tag + str(dims))
		if not out.is_empty():
			check(root.get_texture().get_image().save_png(out.path_join("%s-%dx%d.png" % [tag,dims.x,dims.y])) == OK, "capture")

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app = root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_name = "勇者"
	app.level = 60
	for mid in ["lorencia","bloodcastle","devilsquare"]:
		app.map_id = mid
		app.my_pos = Vector2i(50,55) if mid == "lorencia" else Vector2i(20,7)
		var world = load("res://scenes/map.tscn").instantiate()
		root.add_child(world)
		await process_frame
		var hud = world._hud
		hud._ensure_hud_phase2()
		var now := int(Time.get_unix_time_from_system()*1000)
		if mid == "lorencia":
			app.my_pos = Vector2i(57,54)
			app._dispatch_frame(1055,0,{"events":[
				{"id":"bloodcastle","name":"血色城堡","minLevel":15,"state":"open","startsAt":now+120000,"npcId":6,"map":mid,"x":57,"y":54,"range":3,"preview":"通关 3000 金币 · 3000 经验 · 祝福宝石｜破晶加灵魂、玛雅"},
				{"id":"devilsquare","name":"恶魔广场","minLevel":20,"state":"closed","opensAt":now+360000,"npcId":7,"map":mid,"x":43,"y":56,"range":3,"preview":"每分 30 金币 · 60 经验｜前三名另获宝石"}]})
			hud.open_events()
			var ui = hud.get_node("EventUI")
			await shots("rewards",ui.panel)
			var row: Label = ui.rows.get_child(0)
			check(row.get_theme_font("font").get_string_size(row.text.split("\n")[1], HORIZONTAL_ALIGNMENT_LEFT, -1, row.get_theme_font_size("font_size")).x < row.get_node("Enter").position.x, "preview clears button")
			check(not ui.rows.get_child(0).get_node("Enter").disabled and ui.rows.get_child(1).get_node("Enter").disabled,"schedule gates")
		else:
			var castle: bool = mid == "bloodcastle"
			var data := {"eventId":mid,"name":"血色城堡" if castle else "恶魔广场","phase":"kill" if castle else "fight","kills":13,"need":25,"wave":3,"nextWaveAt":now+14000,"warning":"下波精英 疾行·移速+50%" if castle else "狂暴·攻击间隔−25% / 下波疾行","score":45,"rank":2,"endsAt":now+245000,"preview":"通关奖励"}
			app._dispatch_frame(1054,0,data)
			var banner = hud._event_banner
			check(banner.text.contains(data.warning) and banner.text.contains("第 3 波"),"wave + warning")
			check(app.event_banner_text(data,now).contains("00:14") and app.event_banner_text(data,now+1000).contains("00:13"),"countdown advances")
			await shots(mid,banner)
			app.apply_event_state({})
			if not castle:
				var tower = hud.get_node("TowerBanner")
				var state := {"floor":9,"remaining":3,"fee":5000,"wave":1,"nextWaveAt":int(Time.get_unix_time_from_system()*1000)+20000,"warning":"疾行·移速+50%"}
				app._dispatch_frame(1115,0,state)
				await shots("reinforcements",tower.panel)
				check(not tower.repeat.visible and tower.primary.disabled,"live wave cannot restart")
				app._dispatch_frame(1115,0,{"floor":9,"remaining":0,"fee":5000,"canRepeat":true,"previewGold":2300,"previewExp":150})
				await shots("repeat",tower.panel)
				check(tower.repeat.visible and tower.repeat.text.contains("5000") and not tower.primary.disabled,"priced repeat after clear")
		world.queue_free()
		await process_frame
	print("dungeon_verify: ","PASS" if failed == 0 else "FAIL")
	quit(1 if failed else 0)
