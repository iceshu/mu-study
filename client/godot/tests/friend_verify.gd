extends SceneTree

const OUT := "/home/hatch/workspace/mu-game-work/friend2-g266/after"
var failures := 0

class FarmClient extends MirClient:
	var visited := ""
	func is_open() -> bool:
		return true
	func send_cmd(cmd: int, payload: Variant = {}, _seq: int = -1) -> int:
		if cmd == Proto.C2S_FARM and payload.action == "info": visited = payload.peer
		return 1

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ",label)
	if not ok: failures += 1

func capture(ui,dim: Vector2i,kind: String) -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	check(ui.panel.get_global_rect().size.x >= 780 and Rect2(Vector2.ZERO,Vector2(dim)).encloses(ui.panel.get_global_rect()),"fits %s" % dim)
	var img := root.get_texture().get_image()
	check(img.get_size()==dim and img.save_png(OUT+"/%s_%dx%d.png" % [kind,dim.x,dim.y])==OK,kind)

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app := root.get_node("GameApp")
	app.offline = true
	app.map_id = "raklion"
	var map_path := "res://assets/map_data.json"
	StaticGameData.tables[map_path] = JSON.parse_string(FileAccess.get_file_as_string(map_path))
	var hud = load("res://scripts/ui/mu_hud.gd").new()
	root.add_child(hud)
	await process_frame
	hud._ensure_hud_phase2()
	var handler = load("res://scripts/net/handlers/social.gd").new(app)
	var route = handler.routes()[1141]
	check(Proto.C2S_FRIEND == 1140 and route.is_valid(),"protocol")
	DirAccess.make_dir_recursive_absolute(OUT)
	var now := int(Time.get_unix_time_from_system())
	for dim in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = dim
		await process_frame
		var rows := []
		for i in 4:
			rows.append({"name":["苍月剑心","霜羽","风之旅人","夜阑"][i],"kind":"friend","online":i<2,"map":["raklion","devias","",""][i],"last":now-960*i,"points":[378,215,96,43][i],"unread":3 if i==0 else 0})
		rows.append({"kind":"request","name":"墨白"})
		rows.append({"kind":"block","name":"陌路"})
		route.call(1141,0,{"rows":rows})
		check(hud._friend_badge.visible and hud._friend_badge.text=="4","unread & requests")
		hud._friend_button.pressed.emit()
		var ui = hud.get_node("FriendUI")
		ui.tabs[1].pressed.emit()
		check(ui.list.get_child_count()==1 and ui.tab=="request","requests")
		ui.tabs[2].pressed.emit()
		check(ui.list.get_child_count()==1 and ui.tab=="block","blocks")
		ui.tabs[0].pressed.emit()
		check(ui.list.get_child(0).get_child(0).text == "苍月剑心" and ui.list.get_child(1).get_child(0).text == "霜羽", "online friends sorted first")
		check(ui.list.get_child(0).get_child(3).text == "邀组队", "quick invite is explicit")
		check(ui.summary.text == "在线 2    同图 1    离线 2" and ui.help_hint.visible, "presence and watering hint")
		check(ui.list.get_child(0).get_child(4).text == "冰霜之城", "localized map name")
		check(ui.list.get_child(1).get_child(3).text == "同图可邀", "no cross-map invite")
		await capture(ui,dim,"friends")
		var offline = ui.list.get_child(2)
		check(offline.get_child(1).text == "离线" and "分钟前" in offline.get_child(3).text, "offline age")
		var original = app.client
		var client := FarmClient.new()
		app.client = client
		app.offline = false
		offline.get_child(5).pressed.emit()
		app.offline = true
		app.client = original
		var farm = ui.get_node("FarmUI")
		check(not ui.panel.visible and client.visited == offline.get_child(0).text, "visit selected offline friend")
		farm.queue_free()
		await process_frame
		check(ui.panel.visible, "return to roster")
		ui.list.get_child(0).get_child(-1).pressed.emit()
		var safety = ui.panel.get_node("Safety")
		check(safety.visible and safety.get_child(0).get_child(-1).text == "确认屏蔽", "block requires confirmation")
		safety.get_child(0).get_child(-3).pressed.emit()
		await process_frame
		check(not ui.panel.has_node("Safety"), "cancel returns to friends")
		ui._chat("苍月剑心")
		var history := []
		for s in ["冰霜之城的队伍还缺人吗？","还差一位魔法师，你来吗？","好，我去仓库取点药水。","北门见，等你一起出发！"]:
			history.append({"mine":history.size()%2==1,"text":s,"sent":now-180+history.size()*60})
		rows[0].unread=0
		rows.remove_at(4)
		route.call(1141,0,{"rows":rows,"peer":"苍月剑心","history":history})
		check(ui.message.visible and ui.list.get_child_count()==4 and not hud._friend_badge.visible,"chat & read")
		check(not ui.summary.visible and not ui.help_hint.visible, "no roster overlay in chat")
		await capture(ui,dim,"chat")
		var first = ui.list.get_child(0).get_child(0).get_child(0)
		check(first.size.y >= 22 and first.size.x >= 120,"bubble text area")
		ui.queue_free()
		await process_frame
	print("friend_verify: ","PASS" if failures==0 else "FAIL")
	quit(1 if failures else 0)
