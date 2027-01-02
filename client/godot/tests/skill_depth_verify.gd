extends SceneTree

var failures := 0

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)

func _initialize() -> void:
	call_deferred("run")

func capture(tag: String) -> void:
	for i in 5:
		await process_frame
	var out := OS.get_environment("G343_OUT")
	if out.is_empty():
		return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	check(image.get_size() == Vector2i(1280, 844) and image.save_png(out.path_join(tag + ".png")) == OK, tag)

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1280, 844)
	var app = root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_class = 2
	app.map_id = "devias"
	app.my_pos = Vector2i(37, 12)
	app.level = 50
	app.inventory.gold = 18500
	app.latest_attrs = {"matk": 180}
	app.hp = 520
	app.max_hp = 650
	app.mp = 320
	app.max_mp = 400
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await process_frame
	await process_frame
	var hud = world._hud
	hud._ensure_hud_phase2()
	app._dispatch_frame(1042, 0, {"bar":[250,202,201,203], "skills":[
		{"skillId":250,"level":1,"mastery":0,"nextPractice":10,"practice":6,"variant":2,"mp":40,"cdMs":60000,"cooldownMs":43000},
		{"skillId":202,"level":3,"mastery":4,"nextPractice":150,"practice":114,"variant":1,"mp":20,"cdMs":6000,"aoeRadius":4,"mult":1.344},
		{"skillId":201,"level":2,"mastery":2,"nextPractice":60,"practice":47,"variant":2,"mp":12,"cdMs":2080,"exp":17},
		{"skillId":203,"level":1,"mastery":0,"nextPractice":10,"mp":25,"cdMs":30000}]})
	check(ServerRules.aoe_radius(202) == 4 and is_equal_approx(ServerRules.skill_mult(202), 1.344), "effective stats")
	check(hud._skill_pad.skill_badge_text(0) == "奥" and hud._skill_pad.skill_badge_text(1) == "M4", "ultimate/mastery badges")
	check(world.skill_cooldown_remaining(1) == 43.0, "ultimate timer")
	app.damage_event.emit({"attackerId":1,"combo":{"hits":5,"best":12,"bonus":20,"windowMs":3000,"linkBonus":10,"nextHits":10,"nextBonus":20}})
	hud._combo.set_process(false)
	check(hud._combo.preview.contains("衔接 +10%"), "link bonus")
	await capture("skill-hud")
	hud.open_skills()
	await capture("skill-panel")
	var panel = hud.get_node("SkillsPanel")
	var active: Button = panel.find_child("Variant250_2", true, false)
	var other: Button = panel.find_child("Variant250_1", true, false)
	check(active.disabled and not other.disabled and active.size.y >= 44, "touch selection")
	other.pressed.emit()
	check(not panel.pending and int(ServerRules.cast_costs[250].variant) == 2, "no optimistic offline swap")
	app._clear_skill_levels()
	check(ServerRules.aoe_radius(202) == 3, "clear on logout")
	print("skill_depth_verify: %d failures" % failures)
	quit(1 if failures else 0)
