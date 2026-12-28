extends SceneTree
# xvfb-run -a godot --path client/godot --audio-driver Dummy --rendering-method gl_compatibility --script res://tests/medusa_petrify_verify.gd
var failures := 0

func check(ok: bool, message: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", message])
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	RenderingServer.render_loop_enabled = false
	root.disable_3d = true
	var app := root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_class = 1
	app.map_id = "lorencia"
	app.my_pos = Vector2i(50, 55)
	var world = load("res://scenes/map.tscn").instantiate()
	world.hide()
	root.add_child(world)
	for i in range(30):
		await process_frame
	var me = world._me
	var probe := MeshInstance3D.new()
	probe.mesh = BoxMesh.new()
	var original := StandardMaterial3D.new()
	original.albedo_color = Color(0.9, 0.3, 0.1)
	probe.material_override = original
	me.add_child(probe)
	var path := [{"x": 51, "y": 55}]
	world._follow_local_path(path)
	var handler = app._combat_handler
	handler.handle_attr_sync(1024, 0, {"buffs": [{"skillId": ServerRules.PETRIFY_SKILL_ID, "remainMs": 2000}]})
	check(app.is_petrified(), "fake AttrSync activates hard CC")
	check(me._petrified and probe.material_override != original, "stone tint applied")
	check(me._move_tween == null or not me._move_tween.is_running(), "current movement stopped")
	world._follow_local_path(path)
	world.request_basic_attack()
	check(not world.request_skill(1), "skill blocked")
	check(not world.request_dash(Vector2i(1, 0)), "dash blocked")
	check(not app.send_attack(2, 0), "attack request blocked")
	check(world._move_pending.is_empty(), "movement requests blocked")
	check(world._skill_cd.is_empty(), "rejected requests spend no cooldown")
	var bar = load("res://scripts/ui/buff_bar.gd").new()
	root.add_child(bar)
	bar.apply_server_buffs(app.latest_attrs.buffs)
	check(bar.has_buff(ServerRules.PETRIFY_SKILL_ID) and bar._abbrev(ServerRules.skill_name(ServerRules.PETRIFY_SKILL_ID)) == "石", "existing buff slot labels petrify")
	world._on_monster_gaze({"x": 50, "y": 55, "radius": 5})
	bar.queue_free()
	handler.handle_attr_sync(1024, 0, {"buffs": []})
	check(not app.is_petrified() and not me._petrified, "empty buffs unlock input")
	check(probe.material_override == original, "original material identity restored")
	world._follow_local_path(path)
	check(me._move_tween != null and me._move_tween.is_running(), "movement allowed after expiry")
	# A tint may coexist with normal incoming damage without losing originals.
	handler.handle_attr_sync(1024, 0, {"buffs": [{"skillId": ServerRules.PETRIFY_SKILL_ID, "remainMs": 1000}]})
	me.flash_hit()
	handler.handle_attr_sync(1024, 0, {"buffs": []})
	check(probe.material_override == original, "damage flash cannot corrupt stone restoration")
	world.queue_free()
	await process_frame
	if failures == 0:
		print("medusa_petrify_verify: PASS")
	quit(0 if failures == 0 else 1)
