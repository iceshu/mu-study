extends SceneTree

var OUT := OS.get_environment("LFG_OUT") if OS.has_environment("LFG_OUT") else "/home/hatch/workspace/mu-game-work/mentor2-g268/after"
var bad := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok: bad += 1

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app := root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_name = "一叶知秋"
	app.map_id = "devias"
	app.my_pos = Vector2i(37, 12)
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	for i in 5: await process_frame
	var hud = world._hud
	hud._ensure_hud_phase2()
	var handler = load("res://scripts/net/handlers/social.gd").new(app)
	var route = handler.routes()[1137]
	check(Proto.C2S_MENTOR == 1136 and route.is_valid(), "protocol")
	var data := {"points":785,"title":"一代名师","paid":0,"cooldown":0,"level":158,"invite":"","rules":{"hours":24,"gap":30,"min":100,"below":80,"bonus":20,"capacity":3,"points":5,"rewards":[{"level":50,"gold":50000,"gems":1},{"level":80,"gold":100000,"gems":2},{"level":100,"gold":200000,"gems":3}]},"rows":[{"role":"徒弟","name":"苍月剑心","online":true,"level":87},{"role":"徒弟","name":"风之旅人","online":false,"level":54},{"role":"徒弟","name":"霜羽","online":true,"level":28}]}
	data.rows[0].paid = 80
	data.rows[1].paid = 50
	data.rows[2].paid = 0
	data.serial = 1
	data.rules.shop = {"bonuses":[50,100,150],"offers":[{"id":201,"name":"祝福宝石","cost":50},{"id":202,"name":"灵魂宝石","cost":80},{"id":204,"name":"生命宝石","cost":120}]}
	DirAccess.make_dir_recursive_absolute(OUT)
	for dim in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = dim
		await process_frame
		hud._mentor_button.pressed.emit()
		var ui = hud.get_node("MentorUI")
		route.call(1137,0,data)
		for i in 5: await process_frame
		check(ui.is_visible_in_tree() and ui.panel.get_global_rect().size.x > 750, "visible mentor panel")
		await RenderingServer.frame_post_draw
		check(Rect2(Vector2.ZERO,Vector2(dim)).encloses(ui.panel.get_global_rect()), "fits %s" % dim)
		check(ui.jumps[0].visible and not ui.jumps[1].visible, "only online pupils can be visited")
		check(ui.remove[2].visible and ui.invite.visible and not ui.accept.visible,"roster actions")
		var img := root.get_texture().get_image()
		check(img.get_size()==dim and img.save_png(OUT+"/mentor_%dx%d.png" % [dim.x,dim.y])==OK,"screenshot")
		check(ui.task_paid == 80 and ui.next_level == 100 and ui.task_level == 87, "first pupil milestones, not teacher paid")
		check(ui.remaining_rewards == "每人还可得 20万 金币、祝福宝石 ×3", "only unpaid milestones counted")
		ui.roster[1].pressed.emit()
		check(ui.remaining_rewards == "每人还可得 30万 金币、祝福宝石 ×5", "remaining totals follow selection")
		check(ui.task_paid == 50 and ui.next_level == 80 and ui.guidance.contains("离线"), "offline pupil tasks")
		var refreshed := data.duplicate(true)
		refreshed.rows.reverse()
		refreshed.rows[1].online = true
		refreshed.rows[1].level = 81
		refreshed.rows[1].paid = 80
		refreshed.rows.push_front(refreshed.rows.pop_back())
		route.call(1137,0,refreshed)
		check(ui.focus_name == "风之旅人" and ui.next_level == 100 and ui.guidance.contains("同图"), "selection follows name across refresh")
		var pupil := data.duplicate(true)
		pupil.rows = [{"role":"师父","name":"月下剑客","level":158,"paid":100,"online":false}]
		pupil.level = 62
		pupil.paid = 50
		pupil.title = ""
		route.call(1137,0,pupil)
		check(ui.task_level == 62 and ui.next_level == 80 and ui.guidance.contains("独自"), "own task with offline teacher")
		for i in 4: await process_frame
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png(OUT+"/pupil_%dx%d.png" % [dim.x,dim.y]) == OK,"pupil screenshot")
		var shop := data.duplicate(true)
		shop.points = 80
		route.call(1137,0,shop)
		ui.shop_tab.pressed.emit()
		check(ui._balance_preview(50) == "兑换后剩 30 点" and ui._balance_preview(80) == "兑换后剩 0 点" and ui._balance_preview(120) == "还差 40 点", "shop surplus, exact and short")
		ui.buy[2].pressed.emit()
		check(ui.selected == -1 and ui.buy[2].disabled, "cannot confirm unaffordable gem")
		ui.buy[1].pressed.emit()
		check(ui.buy[2].text == "不足", "unaffordable item stays marked during confirmation")
		check(ui.selected == 1 and ui.status.contains("灵魂宝石") and ui.status.contains("剩 0 点"), "exact balance confirmation")
		await process_frame
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png(OUT+"/shop_%dx%d.png" % [dim.x,dim.y]) == OK,"shop screenshot")
		route.call(1137,0,data)
		check(ui.selected == -1 and not ui.buy[2].disabled, "server refresh cancels confirmation")
		ui.shop_tab.pressed.emit()
		ui.remove[0].pressed.emit()
		check(ui.confirm=="苍月剑心","dissolve confirmation")
		var incoming := data.duplicate(true)
		incoming.rows=[]
		incoming.invite="无名"
		route.call(1137,0,incoming)
		check(ui.accept.visible and ui.decline.visible and not ui.invite.visible,"invite flow")
		ui.queue_free()
		await process_frame
	print("mentor_verify: ", "PASS" if not bad else "FAIL")
	quit(1 if bad else 0)
