extends SceneTree

class CaptureClient extends MirClient:
	var requests := []
	func is_open() -> bool:
		return true
	func send_cmd(cmd: int, payload: Variant = {}, _seq: int = -1) -> int:
		requests.append([cmd, payload])
		return 1

var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, text: String) -> void:
	print("PASS " if ok else "FAIL ", text)
	if not ok:
		failures += 1

func capture(ui: Control, file: String) -> void:
	await process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
	check(Rect2(Vector2.ZERO, Vector2(root.size)).encloses(ui.panel.get_global_rect()), file + " fits")
	var dir := OS.get_environment("PVP_OUT")
	if dir and DisplayServer.get_name() != "headless":
		check(root.get_texture().get_image().save_png(dir.path_join(file + ".png")) == OK, file)

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1280, 844)
	var app = root.get_node("GameApp")
	app.offline = true
	var daily = load("res://scripts/ui/daily_ui.gd").new()
	root.add_child(daily)
	await process_frame
	daily.panel.get_node("Activities").pressed.emit()
	check(daily.panel.get_node("Bounty").is_visible_in_tree(), "bounty entry")
	daily.panel.get_node("Bounty").pressed.emit()
	var bounty = daily.get_node("BountyUI")
	app._dispatch_frame(1186, 0, {"rows":[], "rank":"猎人", "points":0, "accepted":0, "limit":3, "remaining":2, "msg":""})
	bounty.panel.get_node("contracts_0").pressed.emit()
	var ui = bounty.get_node("PvPBoard")
	var original = app.client
	var client := CaptureClient.new()
	# Keep GameApp's connection ping and heartbeat out of the request trace.
	var processing: bool = app.is_processing()
	app.set_process(false)
	app.client = client
	app.offline = false
	var data := {"board":"contracts", "msg":"", "gold":42000, "rows":[]}
	for i in 4:
		data.rows.append({"id":i + 1, "state":["completed","accepted","available","claimed"][i], "action":["claim","","accept",""][i], "target":["血色骑士","风之旅人","霜月","星河"][i], "hunter":"飞羽", "poster":"北境守望者", "seconds":76343 - i * 7200, "gold":5000 + i * 1000})
	app._dispatch_frame(1901, 0, data)
	check(ui.panel.has_node("接取") and ui.panel.has_node("领奖"), "contract actions")
	await capture(ui, "contracts")
	ui.panel.get_node("领奖").pressed.emit()
	check(ui.panel.has_node("确认"), "claim confirmation")
	await capture(ui, "claim-confirmation")
	check(client.requests.is_empty(), "no claim before confirmation")
	ui.panel.get_node("取消").pressed.emit()
	check(client.requests.is_empty() and ui.panel.has_node("领奖"), "cancel sends nothing")
	ui.panel.get_node("领奖").pressed.emit()
	check(client.requests.is_empty(), "reopening sends nothing")
	ui.panel.get_node("确认").pressed.emit()
	check(client.requests == [[1900, {"board":"contracts", "action":"claim", "id":1, "target":"", "gold":0}]], "one confirmed claim for contract 1")
	ui.target = "星河"
	ui.panel.get_node("发布悬赏").pressed.emit()
	check(ui.panel.has_node("确认") and client.requests.size() == 1, "post confirmation")
	ui.panel.get_node("确认").pressed.emit()
	check(client.requests.size() == 2 and client.requests[1] == [1900, {"board":"contracts", "action":"post", "id":0, "target":"星河", "gold":2000}], "one confirmed post")
	ui.panel.get_node("下一页").pressed.emit()
	check(not ui.panel.has_node("领奖"), "claimed is read only")
	ui.queue_free()
	await process_frame
	bounty.queue_free()
	await process_frame
	daily.panel.get_node("DuelSeason").pressed.emit()
	var season = daily.get_node("DuelBoard")
	season.get_node("Cup").pressed.emit()
	ui = daily.get_node("PvPBoard")
	data = {"board":"cup", "id":5, "phase":"报名中", "status":"观战", "names":["风之旅人","血色骑士"], "seconds":60, "matches":[], "alive":[], "msg":""}
	app._dispatch_frame(1901, 0, data)
	check(not ui.panel.get_node("报名参赛").disabled, "join enabled")
	ui.panel.get_node("报名参赛").pressed.emit()
	check(client.requests.back()[1].action == "join" and client.requests.back()[1].id == 5, "join exact slot")
	data.status = "已报名"
	app._dispatch_frame(1901, 0, data)
	check(ui.panel.has_node("取消报名"), "withdraw enabled")
	await capture(ui, "registration")
	data.phase = "本场结束"
	data.names.append_array(["霜月","飞羽"])
	data.status = "已淘汰"
	data.alive = ["霜月"]
	for pair in [[0,1,0],[2,3,2],[0,2,2]]:
		data.matches.append({"round":2 if pair[1] == 2 else 1, "a":data.names[pair[0]], "b":data.names[pair[1]], "winner":data.names[pair[2]], "rounds":[[100,100],[80,40],[60,0]]})
	app._dispatch_frame(1901, 0, data)
	check(not ui.panel.has_node("报名参赛"), "spectator cannot enter started bracket")
	await capture(ui, "cup")
	ui.panel.get_node("战报").pressed.emit()
	check(ui.panel.has_node("返回对阵"), "replay")
	root.size = Vector2i(844, 390)
	await capture(ui, "mobile-report")
	ui.queue_free()
	await process_frame
	check(season.visible, "return to season")
	app.offline = true
	app.client = original
	app.set_process(processing)
	print("pvp_depth_verify: ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
