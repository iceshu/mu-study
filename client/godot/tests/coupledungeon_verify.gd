extends SceneTree

const OUT := "/home/hatch/workspace/mu-game-work/wedding2-g119/after"
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok: failures += 1

func capture(ui, dim: Vector2i, tag: String) -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var rect: Rect2 = ui.panel.get_global_rect()
	check(ui.is_visible_in_tree() and Rect2(Vector2.ZERO,Vector2(dim)).encloses(rect), "fits %s" % dim)
	for child in ui.panel.get_children():
		if child is Button and child.visible:
			check(rect.encloses(child.get_global_rect()), child.text)
	var img := root.get_texture().get_image()
	check(img.get_size()==dim and img.save_png(OUT+"/%s_%dx%d.png" % [tag,dim.x,dim.y])==OK,tag)

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app := root.get_node("GameApp")
	app.offline = true
	var hud = load("res://scripts/ui/mu_hud.gd").new()
	root.add_child(hud)
	await process_frame
	hud._ensure_hud_phase2()
	var handler = load("res://scripts/net/handlers/world.gd").new(app)
	var route = handler.routes()[1122]
	check(Proto.C2S_PARTY_DUNGEON == 1121 and route.is_valid(), "protocol")
	DirAccess.make_dir_recursive_absolute(OUT)
	var ui = app.dungeon_ui
	for dim in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = dim
		await process_frame
		var friends = hud.open_friends()
		friends.marriage.pressed.emit()
		var marriage = friends.get_node("MarriageUI")
		app.marriage_changed.emit({"now":1800000000,"since":1790000000,"reward":500000,"bonus":10,"points":378,"spouse":"苍月剑心","online":true,"level":92})
		check(marriage.trial.visible, "married entry")
		await capture(marriage,dim,"entry")
		marriage.trial.pressed.emit()
		await process_frame
		check(not is_instance_valid(friends), "return to dungeon overlay")
		var data := {"phase":"lobby","couple":true,"boss":"哥布林王","waves":2,"seconds":240,"loot":"亲密度 +50","leader":true,"members":[{"name":"暮雪","leader":true,"level":87},{"name":"苍月剑心","level":92}]}
		route.call(1122,0,data)
		check(ui.action=="open" and not ui.primary.disabled and not ui.mode.visible,"couple lobby")
		data.merge({"phase":"check","check":22},true)
		route.call(1122,0,data)
		check(ui.primary.disabled,"wait for spouse")
		data.members[1].ready = true
		route.call(1122,0,data)
		check(ui.action=="start" and not ui.primary.disabled,"both ready")
		await capture(ui,dim,"coupledungeon")
		data.merge({"phase":"lobby","locked":true,"msg":"一方本周已通关，周一重置"},true)
		route.call(1122,0,data)
		check(ui.primary.disabled,"weekly lock")
		await capture(ui,dim,"weekly")
		route.call(1122,0,{"phase":"run","couple":true,"seconds":135,"wave":2,"waves":2,"remaining":1,"dead":false})
		await process_frame
		check(ui.action=="leave" and not ui.shade.visible,"in instance")
		route.call(1122,0,{"phase":"result","couple":true,"msg":"同心试炼通关 · 亲密度 +50"})
		check(ui.visible and not ui.primary.visible,"settled")
		ui._dismiss()
	print("coupledungeon_verify: ","PASS" if not failures else "FAIL")
	quit(1 if failures else 0)
