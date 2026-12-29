extends SceneTree

const OUT := "/home/hatch/workspace/mu-game-work/mentor-g17/after"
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
	var hud = load("res://scripts/ui/mu_hud.gd").new()
	root.add_child(hud)
	await process_frame
	hud._ensure_hud_phase2()
	var handler = load("res://scripts/net/handlers/social.gd").new(app)
	var route = handler.routes()[1137]
	check(Proto.C2S_MENTOR == 1136 and route.is_valid(), "protocol")
	var data := {"points":785,"title":"一代名师","paid":0,"cooldown":0,"level":158,"invite":"","rules":{"hours":24,"gap":30,"min":100,"below":80,"bonus":20,"capacity":3,"points":5,"rewards":[{"level":50,"gold":50000,"gems":1},{"level":80,"gold":100000,"gems":2},{"level":100,"gold":200000,"gems":3}]},"rows":[{"role":"徒弟","name":"苍月剑心","online":true,"level":87},{"role":"徒弟","name":"风之旅人","online":false,"level":54},{"role":"徒弟","name":"霜羽","online":true,"level":28}]}
	DirAccess.make_dir_recursive_absolute(OUT)
	for dim in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = dim
		await process_frame
		hud._mentor_button.pressed.emit()
		var ui = hud.get_node("MentorUI")
		route.call(1137,0,data)
		await process_frame
		await RenderingServer.frame_post_draw
		check(Rect2(Vector2.ZERO,Vector2(dim)).encloses(ui.panel.get_global_rect()), "fits %s" % dim)
		check(ui.remove[2].visible and ui.invite.visible and not ui.accept.visible,"roster actions")
		var img := root.get_texture().get_image()
		check(img.get_size()==dim and img.save_png(OUT+"/mentor_%dx%d.png" % [dim.x,dim.y])==OK,"screenshot")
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
