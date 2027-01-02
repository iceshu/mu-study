extends SceneTree

var failures := 0
var out := OS.get_environment("MU_VERIFY_OUT")

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	print(("PASS " if ok else "FAIL ") + message)
	if not ok:
		failures += 1

func shots(label: String, world = null, mob = null) -> void:
	for size in [Vector2i(1280, 720), Vector2i(844, 390)]:
		root.size = size
		for i in range(4):
			await process_frame
		if mob != null:
			world._perform_mu_attack(world._me, mob, 0)
			await process_frame
		if not out.is_empty() and DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			var file := "%s/%s_%dx%d.png" % [out, label, size.x, size.y]
			var image := root.get_texture().get_image()
			check(image.get_size() == size and image.save_png(file) == OK, file)

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1280, 720)
	var app = root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_name = "逐火"
	app.level = 160
	var scene = load("res://scenes/map.tscn")
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/map_data.json")).maps.kanturu_ruins
	check(data.minLevel == 160 and data.fee == 10000, "entry gate")
	app.map_id = "lorencia"
	var town = scene.instantiate()
	root.add_child(town)
	town._me.set_tile_instant(53, 62)
	town._hud.show_npc_dialog(4, "传送使者")
	town._hud._dialog_payload = {"teleports": [{"mapId": data.id, "name": data.name, "minLevel": data.minLevel, "fee": data.fee}]}
	town._hud._rebuild_dialog_actions()
	await shots("entry")
	town.queue_free()
	await process_frame
	app.map_id = data.id
	var world = scene.instantiate()
	root.add_child(world)
	var hud = world._hud
	await process_frame
	check(world._me.tile == Vector2i(32, 73) and world._in_pvp_safe(world._me.tile), "safe arrival")
	check(world.is_blocked(32, 40) and not world.is_blocked(14, 40) and not world.is_blocked(50, 40), "split furnace lanes")
	check(hud._map_title.text == data.name and world._props_root.has_node("pillar_decorated") and world._props_root.has_node("CoreLight"), "title, ruins and lighting")
	check(world._entities[9601].kind == 2 and world._entities[9601].tile == Vector2i(35, 73), "return guide")
	var groups := 0
	for spec in world.Ruins.MONSTERS:
		check(ResourceLoader.exists(spec.model), spec.name)
		for tile in world.Ruins.PACKS[spec.tplId]:
			check(not world.is_blocked(tile[0], tile[1]), "walkable pack %s" % str(tile))
			groups += 1
	check(groups == 9 and world._entities[9707].monster_spec().rank == "elite", "nine groups and elite gate")
	world.camera_rig.set_process(false)
	hud.hide()
	var cam := root.get_camera_3d()
	cam.global_position = Vector3(21, 39, 73)
	cam.look_at(Vector3(32, 0, 40))
	await shots("overview")
	hud.show()
	world._me.set_tile_instant(31, 10)
	app.my_pos = Vector2i(31, 10)
	cam.global_position = Vector3(26, 6, 17)
	cam.look_at(Vector3(32, 1.3, 9))
	var mob = world.cycle_target(5)
	for i in range(120):
		if mob != null and mob.visuals_ready and world._me.visuals_ready:
			break
		await process_frame
	check(mob != null and mob.monster_spec().get("boss", false) and mob.hp == 180000 and mob.visuals_ready and world._me.visuals_ready, "target live core boss")
	await shots("combat", world, mob)
	check(hud._map_size == Vector2(65, 81) and world._map_zone_labels(data.id).size() == 5, "minimap bounds and zones")
	hud.open_map()
	await shots("minimap")
	world.queue_free()
	await process_frame
	print("kanturu_ruins_verify: ", "PASS" if not failures else "FAIL")
	quit(1 if failures else 0)
