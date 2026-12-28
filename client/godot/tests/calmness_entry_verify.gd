extends SceneTree

# Offline UI/arrival rendering, NOT a simulated successful server teleport.
# Destination metadata is read from the real repository server config.
var failed := false
var output := "/home/hatch/workspace/verification/calmness-entry"

func check(ok: bool, message: String) -> void:
	print(("PASS " if ok else "FAIL ") + message)
	failed = failed or not ok

func _initialize() -> void:
	call_deferred("run")

func capture(name_: String) -> void:
	await process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png(output + "/" + name_ + ".png") == OK, name_)

func run() -> void:
	DirAccess.make_dir_recursive_absolute(output)
	var config := FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://../../server/configs/server.yaml"))
	var destinations: Array = []
	var safe: Array = []
	for line in config.split("\n"):
		if not line.strip_edges().begins_with("- {id:") or "instance: true" in line or "directEntryOnly: true" in line:
			continue
		var rx := RegEx.new()
		rx.compile("id: (\\w+).*name: ([^,}]+)(?:, minLevel: (\\d+))?(?:, fee: (\\d+))?")
		var m := rx.search(line)
		if m == null or m.get_string(1) == "devias":
			continue
		var target := {"mapId":m.get_string(1), "name":m.get_string(2), "minLevel":int(m.get_string(3)), "fee":int(m.get_string(4))}
		destinations.append(target)
		if target.mapId == "calmness":
			check(target.minLevel == 150 and target.fee == 10000, "real config teleport target Lv150 / 10000")
			var rect := RegEx.new()
			rect.compile("safe: \\[\\[(\\d+), (\\d+), (\\d+), (\\d+)\\]\\]")
			var sm := rect.search(line)
			if sm:
				for i in range(1, 5): safe.append(int(sm.get_string(i)))
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/calmness_region.json"))
	check(Vector2i(int(data.spawn[0]), int(data.spawn[1])) == Vector2i(40, 12), "JSON real spawn (40,12)")
	check(safe.size() == 4 and safe[0] <= 40 and safe[2] >= 40 and safe[1] <= 12 and safe[3] >= 12, "server safe zone contains arrival")
	var app := root.get_node("GameApp")
	app.offline = true
	app.map_id = "devias"
	app.my_entity_id = 1
	app.my_pos = Vector2i(37, 13)
	app.level = 150
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	await process_frame
	var hud = world._hud
	hud.show_npc_dialog(9203, "魔导士露茜")
	hud._dialog_payload = {"kind":"teleport", "teleports":destinations, "questIds":[]}
	hud._rebuild_dialog_actions()
	var found := false
	var calmness_button: Button
	for button in hud.dialog_actions.get_children():
		if "安宁池" in button.text:
			found = "Lv150" in button.text and "10000" in button.text
			calmness_button = button
	check(found, "existing NPC dialog renders destination, level and fee")
	for size in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = size
		await process_frame
		await capture("teleport-%dx%d" % [size.x,size.y])
	# Use the actual server arrival coordinates; keep previews available without a server.
	check(calmness_button != null, "Calmness destination button exists")
	if calmness_button == null:
		quit(1)
		return
	calmness_button.pressed.emit()
	while app.transitioning: await process_frame
	world = current_scene
	check(app.my_pos == Vector2i(40,12) and world._me.tile == Vector2i(40,12), "arrival remains (40,12)")
	check(world._region_data.id == "calmness" and world.ground.material_override is ShaderMaterial, "swamp region terrain loaded")
	for size in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = size
		for i in range(5): await process_frame
		await capture("arrival-%dx%d" % [size.x,size.y])
	# Online branch must load the same swamp, not Lorencia fallback or preview monsters.
	world.queue_free()
	await process_frame
	app.offline = false
	world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await process_frame
	check(world._region_data.id == "calmness" and world.ground.material_override is ShaderMaterial and world._entities.size() == 1, "online swamp terrain; no fabricated AOI monsters")
	world.queue_free()
	await process_frame
	print("CALMNESS_ENTRY_VERIFY ", "FAIL" if failed else "PASS")
	quit(1 if failed else 0)
