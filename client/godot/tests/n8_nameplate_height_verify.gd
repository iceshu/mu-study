extends SceneTree

## N8: nameplate/HpBar Y follows model AABB/scale (tall Boss up, short mob not sky-high).
## Run: xvfb-run -a ~/workspace/tools/godot/godot --path client/godot --audio-driver Dummy --rendering-method gl_compatibility --script res://tests/n8_nameplate_height_verify.gd
const OUT := "/home/hatch/workspace/mu-game-work"
const BOSS_ID := 9360
const BOSS_NAME := "冰后"
const SHORT_ID := 9300
const SHORT_NAME := "雪虫"
const OLD_FIXED_Y := 2.45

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

func _dump_heights(tag: String, ev) -> Dictionary:
	var top_y: float = ev._visual_top_y()
	var label_y: float = ev._label.position.y if ev._label else -1.0
	var hp := ev.get_node_or_null("HpBar") as Label3D
	var hp_y: float = hp.position.y if hp else -1.0
	var scale_y: float = 0.0
	if is_instance_valid(ev._model):
		scale_y = float(ev._model.scale.y)
	print(
		"N8 heights[%s]: scale=%.3f top_y=%.3f label_y=%.3f hp_y=%.3f rule=max(top+%.2f, %.2f) hp=label-%.2f"
		% [tag, scale_y, top_y, label_y, hp_y, ev.NAMEPLATE_PAD, ev.NAMEPLATE_MIN_Y, ev.HP_BAR_GAP]
	)
	return {"top_y": top_y, "label_y": label_y, "hp_y": hp_y, "scale": scale_y}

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
		print("n8_nameplate_height_verify: FAIL (missing boss)")
		quit(1)
		return
	check(str(boss.display_name) == BOSS_NAME, "boss display_name is %s" % BOSS_NAME)

	await _flush_visuals(boss)
	check(boss.visuals_ready, "boss visuals_ready after flush")
	check(boss._label != null, "boss _label exists")
	check(boss.get_node_or_null("HpBar") != null, "boss HpBar exists")

	var boss_h := _dump_heights("ice_queen", boss)
	check(boss_h.label_y > OLD_FIXED_Y + 0.5, "boss label_y %.3f well above old fixed %.2f" % [boss_h.label_y, OLD_FIXED_Y])
	check(boss_h.label_y >= boss_h.top_y, "boss label_y >= mesh top_y")
	check(is_equal_approx(boss_h.label_y, maxf(boss_h.top_y + boss.NAMEPLATE_PAD, boss.NAMEPLATE_MIN_Y)), "boss label follows AABB rule")
	check(is_equal_approx(boss_h.hp_y, boss_h.label_y - boss.HP_BAR_GAP), "boss HpBar gap under label")
	check(boss._label.no_depth_test, "boss _label.no_depth_test unchanged true")
	check(boss.get_node_or_null("HpBar").no_depth_test, "boss HpBar.no_depth_test unchanged true")

	var short_m = world._entities.get(SHORT_ID)
	check(short_m != null, "offline snow_worm entity id=%d present" % SHORT_ID)
	if short_m != null:
		check(str(short_m.display_name) == SHORT_NAME, "short display_name is %s" % SHORT_NAME)
		await _flush_visuals(short_m)
		check(short_m.visuals_ready, "short visuals_ready after flush")
		var short_h := _dump_heights("snow_worm", short_m)
		check(short_h.label_y < boss_h.label_y, "short label_y %.3f < boss %.3f" % [short_h.label_y, boss_h.label_y])
		check(short_h.label_y < OLD_FIXED_Y + 1.2, "short label_y %.3f not sky-high" % short_h.label_y)
		check(is_equal_approx(short_h.label_y, maxf(short_h.top_y + short_m.NAMEPLATE_PAD, short_m.NAMEPLATE_MIN_Y)), "short label follows AABB rule")

	if world.camera_rig != null:
		world.camera_rig.target = boss
		await process_frame
		await process_frame

	for _i in range(8):
		await process_frame
	await RenderingServer.frame_post_draw
	var shot := "%s/n8-nameplate-ice-queen.png" % OUT
	var err := root.get_texture().get_image().save_png(shot)
	check(err == OK, "boss screenshot saved: %s" % shot)

	if short_m != null and world.camera_rig != null:
		world.camera_rig.target = short_m
		for _j in range(8):
			await process_frame
		await RenderingServer.frame_post_draw
		var shot2 := "%s/n8-nameplate-snow-worm.png" % OUT
		var err2 := root.get_texture().get_image().save_png(shot2)
		check(err2 == OK, "short screenshot saved: %s" % shot2)

	print("n8_nameplate_height_verify: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)
