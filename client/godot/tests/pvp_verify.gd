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

func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1

func capture(panel: Control, tag: String) -> void:
	for dims in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = dims
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		check(panel.is_visible_in_tree() and Rect2(Vector2.ZERO, Vector2(dims)).encloses(panel.get_global_rect()), "%s fits %s" % [tag,dims])
		var out := OS.get_environment("PVP_OUT")
		if out:
			var image := root.get_texture().get_image()
			check(image.get_size() == dims and image.save_png(out.path_join("%s-%dx%d.png" % [tag,dims.x,dims.y])) == OK, "capture")

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app = root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_name = "破晓剑士"
	app.map_id = "lorencia"
	app.my_pos = Vector2i(50,55)
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await process_frame
	var hud = world._hud
	hud._ensure_hud_phase2()
	var arena = hud.open_arena()
	var data := {"rank":18,"points":1268,"free":3,"fee":0,"band":10,"seconds":120,"power":14000,"choices":[]}
	for i in 3:
		data.choices.append({"id":90+i,"name":["暮光之刃","霜月","林间回响"][i],"class":i+1,"level":68-i*3,"rank":12+i*4,"points":1320-i*34,"power":16700-i*2500,"rebirth":2-i})
	app._on_frame(1119,0,data)
	var streak := {"current":2,"first":3000,"claimed":false,"best":7,"milestones":[{"wins":3,"gold":2000},{"wins":5,"gold":5000}]}
	app._on_frame(1207,0,streak)
	check(arena._reward_hint().contains("+5000"), "first and milestone stack")
	streak.claimed = true
	app._on_frame(1207,0,streak)
	check(arena._reward_hint().contains("+2000"), "no repeat first bonus")
	await capture(arena.panel, "arena")
	var old = app.client
	var net := CaptureClient.new()
	app.client = net
	app.offline = false
	data.fee = 5000
	data.free = 0
	app._on_frame(1119,0,data)
	arena.buttons[1].pressed.emit()
	check(net.requests.back() == [1118,{"action":"challenge","target":91,"fee":5000}], "exact target and fee")
	app.offline = true
	arena.queue_free()
	await process_frame
	hud._top_bar.pk_button.pressed.emit()
	var dialog = hud.get_node("PkConfirm")
	await capture(dialog.get_node("Panel"), "pk")
	check(dialog.content.get_line_count() == 4, "PK warning has no orphan lines")
	dialog.secondary_btn.pressed.emit()
	await process_frame
	var duel = app.party_ui.get_parent().get_node("DuelUI")
	app.party_ui.show_player_menu(2,"霜月")
	app.offline = false
	app.party_ui.find_child("DuelWatch",true,false).pressed.emit()
	check(net.requests.back() == [1234,{"action":"watch","target":2,"token":0,"gold":0}], "watch nearby player")
	app.offline = true
	var result := {"phase":"watch","name":"暮光之刃","fighter":"霜月","winner":"霜月","wins":0,"losses":0,"gold":0,"rounds":[[980,810],[740,532],[512,204],[286,0]]}
	app._on_frame(1235,0,result.duplicate())
	duel._process(6)
	check(duel.note.text.contains("霜月") and duel.rematch == null, "read-only spectator")
	await capture(duel.panel,"watch")
	result.erase("fighter")
	result.merge({"target":2,"cooldown":5,"phase":"win","gold":1000},true)
	app._on_frame(1235,0,result)
	duel._process(2)
	check(duel.rematch.disabled, "cooldown outlasts short duel")
	duel._process(4)
	await capture(duel.panel,"rematch")
	app.offline = false
	duel.rematch.pressed.emit()
	check(net.requests.back() == [1234,{"action":"invite","target":2,"token":0,"gold":0}], "rematch never reuses stake")
	app.offline = true
	app.client = old
	world.queue_free()
	await process_frame
	print("pvp_verify: ", "PASS" if not failures else "FAIL")
	quit(1 if failures else 0)
