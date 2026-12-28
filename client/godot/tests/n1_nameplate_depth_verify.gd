extends SceneTree

## N1: nameplate/HpBar no_depth_test so tall Boss models do not occlude them.
## Run: xvfb-run -a ~/workspace/tools/godot/godot --path client/godot --audio-driver Dummy --rendering-method gl_compatibility --script res://tests/n1_nameplate_depth_verify.gd
const OUT := "/home/hatch/workspace/mu-game-work"
const BOSS_ID := 9360
const BOSS_NAME := "冰后"

var failures := 0

func check(ok: bool, text: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", text])
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("_run")

func _flush_visuals(ev) -> void:
	var steps := 0
	while not ev.visuals_ready and steps < 8000:
		var stage: int = ev._visual_stage
		var attach: int = ev._attach_phase
		ev.build_visual_step()
		steps += 1
		if not ev.visuals_ready and ev._visual_stage == stage and ev._attach_phase == attach:
			await process_frame

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	var app := root.get_node("GameApp")
	app.offline = true
	app.map_id = "devias"
	app.my_entity_id = 1
	app.my_pos = Vector2i(40, 70)
	app.hp = 100
	app.max_hp = 100

	var world = load("res://scenes/map.tscn").instantiate()
	world.name = "MapWorld"
	root.add_child(world)
	await process_frame
	await process_frame

	var boss = world._entities.get(BOSS_ID)
	check(boss != null, "offline ice_queen entity id=%d present" % BOSS_ID)
	if boss == null:
		print("n1_nameplate_depth_verify: FAIL (missing boss)")
		quit(1)
		return
	check(str(boss.display_name) == BOSS_NAME, "boss display_name is %s" % BOSS_NAME)

	await _flush_visuals(boss)
	check(boss.visuals_ready, "boss visuals_ready after flush")

	var label: Label3D = boss._label
	check(label != null, "_label exists")
	if label != null:
		check(label.no_depth_test, "_label.no_depth_test == true")

	var hp_bar := boss.get_node_or_null("HpBar") as Label3D
	check(hp_bar != null, "HpBar exists")
	if hp_bar != null:
		check(hp_bar.no_depth_test, "HpBar.no_depth_test == true")

	# Focus camera on the tall boss so the screenshot shows nameplate vs mesh.
	if world.camera_rig != null:
		world.camera_rig.target = boss
		await process_frame
		await process_frame

	for _i in range(8):
		await process_frame
	await RenderingServer.frame_post_draw
	var shot := "%s/n1-nameplate-ice-queen.png" % OUT
	var err := root.get_texture().get_image().save_png(shot)
	check(err == OK, "screenshot saved: %s" % shot)

	print("n1_nameplate_depth_verify: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)
