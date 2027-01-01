extends SceneTree
## Offline portraits on the real maps. Run with MU_VERIFY_OUT set to a directory.
var out := OS.get_environment("MU_VERIFY_OUT")

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	if out.is_empty() or DisplayServer.get_name() == "headless":
		quit(1)
		return
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app = root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.level = 150
	await portrait("lorencia", Vector3(75, 0, 74), ["幼龙兽", "牛怪", "猎犬怪"])
	await portrait("atlans", Vector3(32, 0, 25), ["暗影骑士", "幽灵巨人", "暗影武士"])
	await portrait("tarkan", Vector3(26, 0, 32), ["污染蝴蝶", "狼人", "丛林暗杀者"])
	await portrait("dungeon", Vector3(10, 0, 10), ["骷髅弓手", "骷髅王", "地下城守卫"])
	await portrait("devilsquare", Vector3(20, 0, 15), ["恶魔之王"])
	quit()

func portrait(mid: String, center: Vector3, names: Array) -> void:
	root.get_node("GameApp").map_id = mid
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	world.process_mode = Node.PROCESS_MODE_DISABLED
	world.get_node("UI").hide()
	world._me.hide()
	for other in world._entities.values():
		other.hide()
	var solo := names.size() == 1
	var cam := root.get_camera_3d()
	cam.fov = 38
	cam.global_position = center + (Vector3(0, 3, 6) if solo else Vector3(0, 5, 8))
	cam.look_at(center + Vector3.UP * (1.55 if solo else 1.0))
	if solo or mid == "lorencia":
		var key := DirectionalLight3D.new()
		key.rotation_degrees = Vector3(-35, -25, 0)
		key.light_energy = 2.4 if solo else 1.2
		world.add_child(key)
	var models := []
	for i in names.size():
		var mob = load("res://scripts/game/entity_view.gd").new()
		world.add_child(mob)
		mob.setup_logical(700+i, names[i], int(center.x), int(center.z), 1, 1)
		var resource := load(mob._glb_path(1))
		assert(resource is PackedScene)
		for step in 600:
			if mob.build_visual_step():
				break
		assert(mob.visuals_ready and mob._anim)
		models.append(mob._model)
		var side := 0 if solo else i-1
		mob.position = center + Vector3(side * 3, 0, -abs(side) * 0.75)
		mob.rotation.y = -1.05 * side if mid == "atlans" else (-0.6 * side if not solo else 0.3)
		mob._anim.advance(0.3)
		for label in mob.find_children("*", "Label3D", true, false):
			label.hide()
	for size in [Vector2i(1280, 720), Vector2i(844, 390)]:
		root.size = size
		for frame in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		var file := "%s/%s_%dx%d.png" % [out, "boss" if solo else mid, size.x, size.y]
		var image := root.get_texture().get_image()
		if image.get_size() != size or image.save_png(file) != OK:
			push_error(file)
			quit(1)
			return
		# Compare against the same frame without the models, not just a blank screen.
		for model in models:
			model.hide()
		await RenderingServer.frame_post_draw
		var background := root.get_texture().get_image()
		var counts := [0] if solo else [0, 0, 0]
		for y in range(0, size.y, 4):
			for x in range(0, size.x, 4):
				var d := image.get_pixel(x, y) - background.get_pixel(x, y)
				if absf(d.r) + absf(d.g) + absf(d.b) > 0.2:
					counts[int(float(x) / size.x * counts.size())] += 1
		print(file, " model samples: ", counts)
		for model in models:
			model.show()
	world.queue_free()
	await process_frame
