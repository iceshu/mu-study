extends SceneTree

const OUT := "/home/hatch/workspace/mu-game-work/siege2-g150/after/"
var failures := 0

func check(ok: bool, label: String) -> void:
	print("PASS: " if ok else "FAIL: ", label)
	if not ok: failures += 1

func _initialize() -> void:
	call_deferred("run")

func capture(tag: String, dims: Vector2i) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	check(img.get_size() == dims and img.save_png(OUT + "%s_%dx%d.png" % [tag,dims.x,dims.y]) == OK, tag)

func run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app := root.get_node("GameApp")
	app.offline = true
	app.my_account_id = 1
	app.guild_leader_id = 1
	app.guild_id = 7
	app.map_id = "loren"
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await process_frame
	var lobby = world._hud.get_node("GuildWar")
	world._me.set_tile_instant(40,42)
	var data := {"start":43200,"end":45000,"lord":{"id":7,"name":"苍穹"},"capture":5,"radius":3,"hold":1,"kill":10,"tax":1000000,"revive":0,"slots":8,"wave":15,"bid":20,"exp":5,"gold":8,"crystal":5,
		"bids":[{"id":7,"name":"苍穹","amount":120},{"id":3,"name":"赤焰骑士团","amount":80}],
		"scores":[{"id":3,"name":"赤焰骑士团","score":1670},{"id":7,"name":"苍穹","score":1256}],
		"flags":[{"x":24,"y":40,"owner":7,"challenger":0,"progress":0},{"x":40,"y":40,"owner":0,"challenger":7,"progress":3},{"x":56,"y":40,"owner":3,"challenger":0,"progress":0}]}
	data.merge({"open":true,"inside":false,"now":44125})
	var top := [{"rank":1,"name":"霜月","count":5},{"rank":2,"name":"星河","count":4},{"rank":3,"name":"风之旅人","count":3}]
	var state := {"season":{"month":"2027-01","gold":[100000,60000,30000],"top":top,"me":top[1]}}
	for dims in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = dims
		app._dispatch_frame(1135, 0, data)
		app.open_war.emit()
		await process_frame
		var entry: Button = lobby.season
		var screen := Rect2(Vector2.ZERO,Vector2(dims))
		check(entry.is_visible_in_tree() and screen.encloses(lobby.panel.get_global_rect()) and entry.size.y >= 44 and not entry.get_global_rect().intersects(lobby.enter.get_global_rect()), "siege entry fits")
		await capture("siege", dims)
		entry.pressed.emit()
		var ui = lobby.get_node("SiegeBoard")
		check(not lobby.panel.visible and ui.personal.text.contains("连接服务器"), "offline")
		app._dispatch_frame(1135, 1, JSON.parse_string(JSON.stringify(state)))
		await capture("season", dims)
		check(ui.is_visible_in_tree() and screen.encloses(ui.get_global_rect()), "board fits")
		for child in ui.get_children():
			if not ui.get_global_rect().encloses(child.get_global_rect()) or (child is Button and child.size.y < 44):
				check(false, child.name + " bounds")
		check(ui.month.text.contains("攻城赛季") and ui.personal.text.contains("第 2 名") and ui.rows[2].text == "5" and ui.rows[11].text == "30000", "rank, kills, gold")
		ui.reload_board.pressed.emit()
		app._dispatch_frame(1135, 1, {"season":{"month":"2027-02","gold":[100000,60000,30000],"top":[],"me":{"rank":0}}})
		check(ui.personal.text.contains("未上榜") and ui.rows[1].text == "虚位以待", "empty")
		await capture("empty", dims)
		app._dispatch_frame(1135, 1, {"season":{"msg":"查询失败"}})
		check(ui.personal.text == "查询失败", "retry")
		app._dispatch_frame(1135, 1, {"season":null})
		check(ui.personal.text.contains("暂未开放"), "disabled")
		for child in ui.get_children():
			if child is Button and child.text == "返回攻城": child.pressed.emit()
		await process_frame
		await process_frame
		app._dispatch_frame(1135, 1, state)
		check(lobby.panel.visible and not lobby.has_node("SiegeBoard") and app.war_state == data, "return and late reply preserve siege")
	print("siegeseason_verify: ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
