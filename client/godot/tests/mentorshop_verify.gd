extends SceneTree

const OUT := "/home/hatch/workspace/mu-game-work/mentor2-g118/after"
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok: failures += 1

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app := root.get_node("GameApp")
	app.offline = true
	var hud = load("res://scripts/ui/mu_hud.gd").new()
	root.add_child(hud)
	await process_frame
	hud._ensure_hud_phase2()
	var handler = load("res://scripts/net/handlers/social.gd").new(app)
	var route = handler.routes()[1137]
	var data := {"points":105,"serial":1,"title":"一代名师","paid":0,"cooldown":0,"level":158,"invite":"","rows":[],
		"rules":{"hours":24,"gap":30,"min":100,"below":80,"bonus":20,"capacity":3,"points":5,
		"rewards":[{"level":50,"gold":50000,"gems":1},{"level":80,"gold":100000,"gems":2},{"level":100,"gold":200000,"gems":3}],
		"shop":{"bonuses":[50,100,150],"offers":[{"id":201,"name":"祝福宝石","cost":50},{"id":202,"name":"灵魂宝石","cost":80},{"id":204,"name":"生命宝石","cost":120}]}}}
	DirAccess.make_dir_recursive_absolute(OUT)
	for dim in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = dim
		await process_frame
		hud._mentor_button.pressed.emit()
		var ui = hud.get_node("MentorUI")
		route.call(1137,0,data)
		check(ui.shop_tab.visible and ui.invite.visible,"entry")
		ui.shop_tab.pressed.emit()
		await process_frame
		await RenderingServer.frame_post_draw
		check(Rect2(Vector2.ZERO,Vector2(dim)).encloses(ui.panel.get_global_rect()), "fits %s" % dim)
		check(ui.buy[0].visible and not ui.buy[1].disabled and ui.buy[2].disabled and not ui.invite.visible,"affordability")
		var img := root.get_texture().get_image()
		check(img.get_size()==dim and img.save_png(OUT+"/mentorshop_%dx%d.png" % [dim.x,dim.y])==OK,"screenshot")
		ui.buy[0].pressed.emit()
		check(ui.selected==0 and ui.buy[0].text=="确认","confirm")
		ui.buy[0].pressed.emit()
		check(ui.selected==-1 and ui.state.points==105,"no local debit")
		var updated := data.duplicate(true)
		updated.points=55
		updated.serial=2
		route.call(1137,1,updated)
		check(ui.buy[1].disabled and ui.shopping,"balance refresh")
		ui.shop_tab.pressed.emit()
		check(ui.invite.visible and not ui.buy[0].visible,"back")
		ui.queue_free()
		await process_frame
	print("mentorshop_verify: ", "PASS" if not failures else "FAIL")
	quit(1 if failures else 0)
