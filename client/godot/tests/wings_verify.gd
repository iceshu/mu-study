extends SceneTree

var failures := 0
const OUT := "/home/hatch/workspace/verification/roadmap-item10/"

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + message)

func _initialize() -> void:
	call_deferred("run")

func aabb_of(node: Node, skip_name: String) -> AABB:
	var aabb := AABB()
	var first := true
	var stack: Array = [node]
	while not stack.is_empty():
		var n = stack.pop_back()
		if n.name == skip_name:
			continue
		if n is MeshInstance3D and (n as MeshInstance3D).mesh:
			var mi := n as MeshInstance3D
			var b := mi.get_aabb()
			var xform := mi.get_global_transform()
			for cx in [b.position.x, b.end.x]:
				for cy in [b.position.y, b.end.y]:
					for cz in [b.position.z, b.end.z]:
						var c = xform * Vector3(cx, cy, cz)
						if first:
							aabb = AABB(c, Vector3.ZERO)
							first = false
						else:
							aabb = aabb.expand(c)
		for ch in n.get_children():
			stack.append(ch)
	return aabb

func check_placement(ev) -> void:
	var body := aabb_of(ev._model, "MuWings")
	var wings = ev._model.get_node_or_null("MuWings")
	check(wings != null, "placement needs wings node")
	if wings == null:
		return
	var w := aabb_of(wings, "")
	print("WINGS_PLACE body_y=[", body.position.y, ",", body.end.y, "] wings_y=[", w.position.y, ",", w.end.y, "] wings_x=[", w.position.x, ",", w.end.x, "]")
	check(w.position.y < body.end.y, "wings reach down onto the body, not floating above the head")
	# Shoulder line, not head top: the mage model is taller (2.83) than the
	# warrior the world-space wing size was tuned for, so wings may end just
	# under a tall model's head while still clearing its shoulders.
	check(w.end.y > body.end.y * 0.82, "wings rise above the shoulders")
	check(absf(w.get_center().x) < 0.2, "wings centered on the back")
	check(w.size.x > body.size.x and w.size.x < body.size.x * 5.0, "wingspan sane vs body width")

func verify_materials(node: Node) -> void:
	if node is MeshInstance3D:
		for i in range(node.mesh.get_surface_count()):
			var mat = node.get_active_material(i)
			check(mat is StandardMaterial3D, "ordinary wing material")
			if mat is StandardMaterial3D:
				check(mat.next_pass == null and mat.blend_mode == BaseMaterial3D.BLEND_MODE_MIX, "no additive overlay")
				check(mat.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED, "opaque membrane avoids blend artifacts")
				check(mat.albedo_color.r < 1.0, "preserve GLB base color (asset has no textures)")
	for child in node.get_children():
		verify_materials(child)

func measure_sync(ev: Node, label_: String) -> void:
	var start := Time.get_ticks_usec()
	for i in range(10000):
		ev._sync_wings()
	print("WINGS_SYNC ", label_, " us/call=", float(Time.get_ticks_usec() - start) / 10000.0)
	start = Time.get_ticks_usec()
	for i in range(10000):
		ev._process(1.0 / 60.0)
	print("WINGS_PROCESS ", label_, " us/frame=", float(Time.get_ticks_usec() - start) / 10000.0)

func measure_frames(label_: String) -> void:
	for i in range(10):
		await process_frame
	var start := Time.get_ticks_usec()
	for i in range(60):
		await process_frame
	var elapsed := float(Time.get_ticks_usec() - start) / 1000000.0
	print("WINGS_FRAMES ", label_, " frames=60 seconds=", elapsed, " fps=", 60.0 / elapsed)

func capture(name_: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OUT + name_ + ".png")

func run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	var world := Node3D.new()
	root.add_child(world)
	var camera := Camera3D.new()
	world.add_child(camera)
	camera.position = Vector3(4, 2.8, -6)
	camera.look_at(Vector3(0, 1.4, 0))
	var light := DirectionalLight3D.new()
	world.add_child(light)
	light.rotation_degrees = Vector3(-40, -30, 0)
	light.light_energy = 2.0
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.15, 0.18, 0.23)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 0.7
	world.add_child(env)
	var app = root.get_node("GameApp")
	app.my_entity_id = 710
	app.inventory.apply_sync({"equip": [{"slot": "wings", "tplId": 403, "count": 1}]})
	var ev = load("res://scripts/game/entity_view.gd").new()
	world.add_child(ev)
	ev.setup(710, "Wings test", 0, 0, 0, 1)
	var wings = ev._model.get_node_or_null("MuWings")
	check(wings != null, "equipped player must display wings")
	if wings:
		check(wings.get_child_count() == 1, "existing GLB instantiated")
		verify_materials(wings)
		check_placement(ev)
		measure_sync(ev, "on")
		var same = wings
		app.inventory.changed.emit()
		check(ev._model.get_node_or_null("MuWings") == same, "unchanged inventory does not rebuild wings")
	await capture("equipped")
	await measure_frames("on")
	app.inventory.apply_sync({"equip": []})
	await process_frame
	check(ev._model.get_node_or_null("MuWings") == null, "unequip removes wings via inventory.changed")
	measure_sync(ev, "off")
	await capture("unequipped")
	await measure_frames("off")
	for tpl_id in [401, 402, 403, 411, 412, 413]:
		app.inventory.apply_sync({"equip": [{"slot": "wings", "tplId": tpl_id}]})
		check(ev._model.get_node_or_null("MuWings") != null, "wing tplId %d supported" % tpl_id)
	app.inventory.apply_sync({"equip": []})
	check(ev._model.get_node_or_null("MuWings") == null, "gen2 unequip removes wings")
	app.inventory.apply_sync({"equip": [{"slot": "wings", "tplId": 1}]})
	check(ev._model.get_node_or_null("MuWings") == null, "non-wing item rejected")
	var remote = load("res://scripts/game/entity_view.gd").new()
	world.add_child(remote)
	remote.setup(711, "Remote", 0, 0, 0, 2)
	check(remote._model.get_node_or_null("MuWings") == null, "remote does not inherit local equipment")
	remote.set_wings_item(402)
	check(remote._model.get_node_or_null("MuWings") != null, "AOI wings appear")
	check_placement(remote)
	remote.set_wings_item(0)
	check(remote._model.get_node_or_null("MuWings") == null, "AOI unequip removes wings")
	for tpl_id in [411, 412, 413]:
		remote.set_wings_item(tpl_id)
		check(remote._model.get_node_or_null("MuWings") != null, "AOI gen2 wing tplId %d appear" % tpl_id)
	remote.set_wings_item(0)
	check(remote._model.get_node_or_null("MuWings") == null, "AOI gen2 unequip removes wings")
	remote.kind = 1
	remote.set_wings_item(403)
	check(remote._model.get_node_or_null("MuWings") == null, "non-player never wears wings")
	remote.set_wings_item(411)
	check(remote._model.get_node_or_null("MuWings") == null, "non-player never wears gen2 wings")
	world.free()
	await process_frame
	print("WINGS_VERIFY failures=", failures)
	quit(1 if failures else 0)
