extends SceneTree

const OUT := "/home/hatch/workspace/mu-game-work/wardrobe-g47/after/"
var failures := 0

func check(ok: bool, label: String) -> void:
	print("PASS: " if ok else "FAIL: ", label)
	if not ok: failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1280,720)
	var app := root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 12
	app.my_class = 1
	var rows := [
		{"id":1,"name":"霜月骑士","tint":"65bbff","aura":"54ebff","frame":"95deff","owned":true,"ready":true,"source":"成就 · 初踏大陆","gold":0},
		{"id":2,"name":"曙光圣卫","tint":"ffbf58","aura":"ff9138","frame":"ffe393","owned":false,"ready":true,"source":"25000 金币","gold":25000},
		{"id":3,"name":"绯夜领主","tint":"ff4770","aura":"ff244b","frame":"ff9baf","owned":false,"ready":false,"source":"活动 · 通关血色城堡","gold":0},
		{"id":4,"name":"星界幻影","tint":"be73ff","aura":"a15bff","frame":"eac1ff","owned":true,"ready":true,"source":"75000 金币","gold":75000}]
	var state := {"rows":rows,"appearance":rows[0],"gold":42000,"defense":2,"cap":3}
	app._world_handler.handle_wardrobe(1179,0,state)
	var book = load("res://scripts/ui/achievement_ui.gd").new()
	root.add_child(book)
	book.panel.get_node("WardrobeButton").pressed.emit()
	var ui = book.get_node("Wardrobe")
	await process_frame
	check(ui.action.text == "卸下时装" and ui.rows.get_child_count()==4, "equipped state + catalogue")
	var hero = ui.preview._preview_entity
	var peer = load("res://scripts/game/entity_view.gd").new()
	root.add_child(peer)
	peer.setup(34,"peer",0,0,0,1)
	var part := MeshInstance3D.new()
	part.mesh = BoxMesh.new()
	var dye := StandardMaterial3D.new()
	dye.albedo_color = Color("83b8ee")
	part.set_surface_override_material(0, dye)
	peer._model.add_child(part)
	app._world_handler.handle_title(1125,0,{"id":34,"title":"远行者","appearance":rows[2]})
	check(part.get_active_material(0) != dye and part.get_active_material(0).albedo_color.is_equal_approx(Color("83b8ee") * Color(rows[2].tint)), "per-instance tint over dye")
	check(peer.appearance.id == 3 and peer._ring_mat.albedo_color.r > 0.95 and peer._title_label.modulate == Color("ff9baf"), "live peer tint/aura/frame")
	app._world_handler.handle_title(1125,0,{"id":34,"title":"远行者","appearance":null})
	check(peer.appearance.is_empty() and peer._ring_mat.albedo_color == peer._base_aura, "live clear")
	check(part.get_active_material(0) == dye and dye.albedo_color == Color("83b8ee"), "original dye restored")
	peer.queue_free()
	for screen in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = screen
		var index := 0 if screen.x == 1280 else 2
		ui.rows.get_child(index).pressed.emit()
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		check(Rect2(Vector2.ZERO,Vector2(screen)).encloses(ui.panel.get_global_rect()), "panel fits %s" % screen)
		check(hero.appearance == rows[index] and app.wardrobe.appearance.id == 1 and ui.action.disabled == (index==2), "isolated preview + gating")
		var image := root.get_texture().get_image()
		check(image.get_size()==screen and image.save_png(OUT+"wardrobe-%dx%d.png" % [screen.x,screen.y])==OK, "capture %s" % screen)
	ui.rows.get_child(1).pressed.emit()
	check(ui.action.text.contains("25000") and not ui.action.disabled,"gold cost")
	ui.rows.get_child(3).pressed.emit()
	check(ui.action.text == "穿戴时装", "owned action")
	ui.queue_free()
	await process_frame
	check(book.panel.visible, "close returns to achievements")
	print("wardrobe_verify: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(int(failures>0))
