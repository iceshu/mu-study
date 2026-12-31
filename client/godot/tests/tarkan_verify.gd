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
	app.my_name = "流沙"
	app.level = 120
	var scene = load("res://scenes/map.tscn")
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/map_data.json")).maps.tarkan
	check(data.minLevel == 120 and data.fee == 7000, "entry gate")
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
	app.map_id = "tarkan"
	var world = scene.instantiate()
	root.add_child(world)
	var hud = world._hud
	await process_frame
	check(world._me.tile == Vector2i(12, 32) and world._in_pvp_safe(world._me.tile), "safe arrival")
	check(world.is_blocked(18, 27) and not world.is_blocked(25, 32), "gate and road")
	check(hud._map_title.text == "死亡沙漠" and world._props_root.has_node("mu_pillar"), "title and ruins")
	check(world._entities[9401].kind == 2 and world._entities[9401].tile == Vector2i(12, 35), "return guide")
	check(world.Tarkan.monsters().size() == 3, "three reusable monster rows")
	world.camera_rig.set_process(false)
	var cam := root.get_camera_3d()
	cam.global_position = Vector3(11, 30, 47)
	cam.look_at(Vector3(28, 0, 32))
	await shots("overview")
	world._me.set_tile_instant(24, 32)
	app.my_pos = Vector2i(24, 32)
	cam.global_position = Vector3(21, 6, 39)
	cam.look_at(Vector3(25, 1, 32))
	for i in range(12):
		await process_frame
	var mob = world.cycle_target(5)
	check(mob != null and mob.monster_spec().get("tplId") == 53 and mob.hp > 0, "target local butterfly")
	await shots("combat", world, mob)
	check(hud._map_size == Vector2(72, 64) and world._map_zone_labels("tarkan").size() == 3, "minimap bounds and zones")
	hud.open_map()
	await shots("minimap")
	world.queue_free()
	await process_frame
	print("tarkan_verify: ", "PASS" if not failures else "FAIL")
	quit(1 if failures else 0)
